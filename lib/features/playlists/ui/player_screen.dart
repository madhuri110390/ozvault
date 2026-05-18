import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:just_audio/just_audio.dart';
import 'package:video_player/video_player.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:path_provider/path_provider.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/models/playlist_model.dart';
import '../../downloads/data/database/database.dart';
import '../../downloads/data/database/items_dao.dart';
import '../../downloads/data/models/local_item.dart';
import '../../manifest/data/models/download_item.dart' as manifest_models;
import '../../manifest/domain/manifest_notifier.dart' show appDatabaseProvider;
import '../../downloads/domain/downloads_notifier.dart';
import '../../../core/crypto/crypto_service.dart';
import '../../../core/storage/secure_storage_service.dart';

Uint8List? _sessionKeyCache;

// ─────────────────────────────────────────────────────────────────────────────
// Isolates
// ─────────────────────────────────────────────────────────────────────────────

Future<String?> _decryptIsolate(Map<String, dynamic> args) async {
  final encPath    = args['encPath']  as String;
  final nonceBytes = args['nonce']    as Uint8List;
  final keyBytes   = args['keyBytes'] as Uint8List;
  final tmpPath    = args['tmpPath']  as String;

  try {
    final encFile = File(encPath);
    if (!await encFile.exists()) return null;

    final encBytes = await encFile.readAsBytes();
    const macLen   = 16;
    if (encBytes.length <= macLen) return null;

    final cipherText = Uint8List.sublistView(encBytes, 0, encBytes.length - macLen);
    final macBytes   = Uint8List.sublistView(encBytes, encBytes.length - macLen);

    final algorithm = AesGcm.with256bits();
    final secretBox = SecretBox(cipherText, nonce: nonceBytes, mac: Mac(macBytes));
    final secretKey = SecretKey(keyBytes);

    final plain = await algorithm.decrypt(secretBox, secretKey: secretKey);
    if (plain.isEmpty) return null;

    final sink = File(tmpPath).openWrite();
    sink.add(plain);
    await sink.flush();
    await sink.close();

    return tmpPath;
  } catch (e, st) {
    debugPrint('[DecryptIsolate] $e\n$st');
    return null;
  }
}

Future<Map<String, dynamic>?> _encryptIsolate(Map<String, dynamic> args) async {
  final rawBytes = args['rawBytes'] as Uint8List;
  final keyBytes = args['keyBytes'] as Uint8List;
  final encPath  = args['encPath']  as String;

  try {
    final algorithm = AesGcm.with256bits();
    final secretKey = SecretKey(keyBytes);
    final secretBox = await algorithm.encrypt(rawBytes, secretKey: secretKey);

    final macBytes = secretBox.mac.bytes;
    final sink = File(encPath).openWrite();
    sink.add(secretBox.cipherText);
    sink.add(macBytes);
    await sink.flush();
    await sink.close();

    final written = await File(encPath).length();
    if (written == 0) return null;

    return {'nonce': Uint8List.fromList(secretBox.nonce), 'encPath': encPath};
  } catch (e, st) {
    debugPrint('[EncryptIsolate] $e\n$st');
    return null;
  }
}

Future<Map<String, dynamic>?> _encryptFilePath(Map<String, dynamic> args) async {
  final rawPath  = args['rawPath']  as String;
  final keyBytes = args['keyBytes'] as Uint8List;
  final encPath  = args['encPath']  as String;

  try {
    final rawFile = File(rawPath);
    if (!await rawFile.exists()) return null;

    final builder = BytesBuilder(copy: false);
    await for (final chunk in rawFile.openRead()) {
      builder.add(chunk);
    }
    final rawBytes = builder.toBytes();

    final algorithm = AesGcm.with256bits();
    final secretKey = SecretKey(keyBytes);
    final secretBox = await algorithm.encrypt(rawBytes, secretKey: secretKey);

    final sink = File(encPath).openWrite();
    sink.add(secretBox.cipherText);
    sink.add(secretBox.mac.bytes);
    await sink.flush();
    await sink.close();

    final written = await File(encPath).length();
    if (written == 0) return null;

    return {'nonce': Uint8List.fromList(secretBox.nonce), 'encPath': encPath};
  } catch (e, st) {
    debugPrint('[EncryptFile] $e\n$st');
    return null;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Download state
// ─────────────────────────────────────────────────────────────────────────────

enum DownloadStatus { none, downloading, done, error }

class TrackDownloadState {
  final DownloadStatus status;
  final double progress;
  final String? localPath;
  final String? errorMsg;

  const TrackDownloadState({
    this.status = DownloadStatus.none,
    this.progress = 0,
    this.localPath,
    this.errorMsg,
  });

  TrackDownloadState copyWith({
    DownloadStatus? status,
    double? progress,
    String? localPath,
    String? errorMsg,
  }) => TrackDownloadState(
    status:    status    ?? this.status,
    progress:  progress  ?? this.progress,
    localPath: localPath ?? this.localPath,
    errorMsg:  errorMsg  ?? this.errorMsg,
  );
}

class _DownloadPrefs {
  static const _prefix = 'dl_path_';

  static Future<void> savePath(int trackId, String path) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_prefix$trackId', path);
  }

  static Future<void> removePath(int trackId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_prefix$trackId');
  }

  static Future<Map<int, String>> loadPaths(List<int> trackIds) async {
    final prefs  = await SharedPreferences.getInstance();
    final result = <int, String>{};
    for (final id in trackIds) {
      final path = prefs.getString('$_prefix$id');
      if (path != null && File(path).existsSync()) {
        result[id] = path;
      } else if (path != null) {
        await prefs.remove('$_prefix$id');
      }
    }
    return result;
  }
}

bool _isVideo(TrackModel t) => t.postType.trim().toLowerCase() == 'video';

/// True if error from just_audio is an "interrupted load" — expected during
/// rapid switching, must not surface as user error.
bool _isInterruptedError(Object e) {
  final s = e.toString().toLowerCase();
  return s.contains('interrupted') ||
      s.contains('abort') ||
      s.contains('cancel') ||
      s.contains('superseded');
}

Future<Uint8List?> _loadKeyBytes() async {
  if (_sessionKeyCache != null) return _sessionKeyCache;

  try {
    final storedKey = await SecureStorageService.getUserKey();
    if (storedKey != null && storedKey.isNotEmpty) {
      _sessionKeyCache = Uint8List.fromList(storedKey);
      return _sessionKeyCache;
    }

    final authToken = await SecureStorageService.getAuthToken();
    if (authToken == null || authToken.isEmpty) {
      debugPrint('[Player] No auth token — user not signed in');
      return null;
    }

    final userKey  = await CryptoService.getUserKey(authToken);
    final keyBytes = await userKey.extractBytes();
    final keyUint8 = Uint8List.fromList(keyBytes);

    await SecureStorageService.saveUserKey(keyUint8);

    _sessionKeyCache = keyUint8;
    return _sessionKeyCache;
  } catch (e) {
    debugPrint('[Player] Failed to load/derive key: $e');
    return null;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PlayerScreen
// ─────────────────────────────────────────────────────────────────────────────

class PlayerScreen extends ConsumerStatefulWidget {
  final PlaylistModel playlist;
  const PlayerScreen({super.key, required this.playlist});

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  final _audio = AudioPlayer();
  VideoPlayerController? _video;

  int      _idx              = 0;
  bool     _playing          = false;
  Duration _pos              = Duration.zero;
  Duration _dur              = Duration.zero;
  String?  _loadError;
  bool     _isLoading        = false;
  bool     _isDownloadingAll = false;
  bool     _loadingPrefs     = true;
  bool     _forceStream      = false;
  bool     _online           = true;
  bool     _isBuffering      = false;

  Future<void>? _switchLock;
  int?          _pendingIdx;
  bool          _pendingForceStream = false;

  final Map<int, TrackDownloadState> _downloads = {};
  final _dio = Dio();

  final Map<int, String> _tempCache = {};

  int  _loadToken = 0;
  StreamSubscription<List<ConnectivityResult>>? _connSub;

  bool _videoEndFired = false;

  Future<void>? _prefetchFuture;

  List<TrackModel> get _tracks => widget.playlist.allTracks;
  TrackModel?      get _current => _tracks.isEmpty ? null : _tracks[_idx];

  int  get _downloadedCount => _downloads.values.where((d) => d.status == DownloadStatus.done).length;
  bool get _allDownloaded => _tracks.isNotEmpty && _downloadedCount == _tracks.length;

  @override
  void initState() {
    super.initState();
    _audio.positionStream.listen((p) => _safe(() => _pos = p));
    _audio.durationStream.listen((d) => _safe(() => _dur = d ?? Duration.zero));
    _audio.playingStream.listen((p) => _safe(() => _playing = p));
    _audio.playerStateStream.listen((s) {
      if (s.processingState == ProcessingState.completed &&
          _switchLock == null &&
          _pendingIdx == null) {
        _requestSwitch(_idx + 1);
      }
      _safe(() => _isBuffering =
          s.processingState == ProcessingState.buffering ||
              s.processingState == ProcessingState.loading);
    });
    _initConnectivity();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _restoreDownloads();
      if (mounted && _tracks.isNotEmpty) {
        _requestSwitch(0);
      }
    });
  }

  Future<void> _initConnectivity() async {
    try {
      final result = await Connectivity().checkConnectivity();
      _safe(() => _online = result != ConnectivityResult.none);
      _connSub = Connectivity().onConnectivityChanged.listen(
            (List<ConnectivityResult> results) {

          final r = results.isNotEmpty
              ? results.first
              : ConnectivityResult.none;

          final connected = r != ConnectivityResult.none;

          if (mounted) {
            setState(() {
              _online = connected;
            });
          }

          // auto retry when internet returns
          if (connected && _loadError != null) {
            _safe(() => _loadError = null);
            _requestSwitch(_idx);
          }
        },
      );
    } catch (e) {
      debugPrint('[Player] Connectivity init: $e');
    }
  }

  void _safe(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  @override
  void dispose() {
    _connSub?.cancel();
    _audio.dispose();
    _video?.dispose();
    _clearAllTempFiles();
    super.dispose();
  }

  // ── Switch queue ────────────────────────────────────────────────────────

  void _requestSwitch(int idx, {bool forceStream = false}) {
    if (idx < 0 || idx >= _tracks.length) return;

    _pendingIdx = idx;
    _pendingForceStream = forceStream;
    ++_loadToken;

    if (_switchLock != null) return;

    _switchLock = _drainSwitches();
  }

  Future<void> _drainSwitches() async {
    try {
      while (mounted && _pendingIdx != null) {
        final next  = _pendingIdx!;
        final force = _pendingForceStream;
        _pendingIdx = null;
        _pendingForceStream = false;
        await _load(next, forceStream: force);
      }
    } finally {
      _switchLock = null;
    }
  }

  Future<void> _restoreDownloads() async {
    final itemsDao = ref.read(itemsDaoProvider);
    final ids      = _tracks.map((t) => t.id).toList();
    final saved    = await _DownloadPrefs.loadPaths(ids);

    for (final track in _tracks) {
      final dbItem = await itemsDao.getItemById(track.id.toString());
      if (dbItem != null) {
        if (dbItem.status == ItemStatus.downloading.name) {
          await itemsDao.updateItemStatus(track.id.toString(), ItemStatus.failed);
        } else if (dbItem.status == ItemStatus.downloaded.name &&
            dbItem.localPath != null) {
          final f = File(dbItem.localPath!);
          if (await f.exists() && await f.length() > 16) {
            saved[track.id] = dbItem.localPath!;
            await _DownloadPrefs.savePath(track.id, dbItem.localPath!);
          } else {
            await itemsDao.updateItemStatus(track.id.toString(), ItemStatus.failed);
            await _DownloadPrefs.removePath(track.id);
            saved.remove(track.id);
          }
        }
      }
    }

    if (!mounted) return;
    setState(() {
      for (final entry in saved.entries) {
        _downloads[entry.key] = TrackDownloadState(
          status:    DownloadStatus.done,
          progress:  1.0,
          localPath: entry.value,
        );
      }
      _loadingPrefs = false;
    });
  }

  void _handleBack() {
    _video?.pause();
    unawaited(_audio.stop().catchError((_) {}));
    context.pop();
  }

  void _clearAllTempFiles() {
    for (final path in _tempCache.values) {
      try { File(path).deleteSync(); } catch (_) {}
    }
    _tempCache.clear();
  }

  Future<void> _evictTempEntry(int trackId) async {
    final path = _tempCache.remove(trackId);
    if (path != null) {
      try { await File(path).delete(); } catch (_) {}
    }
  }

  // ── Decrypt ─────────────────────────────────────────────────────────────

  Future<String?> _decryptToTemp(int trackId, String encPath, String postType) async {
    final cached = _tempCache[trackId];
    if (cached != null) {
      final cf = File(cached);
      if (await cf.exists() && await cf.length() > 0) {
        return cached;
      }
      _tempCache.remove(trackId);
    }

    try {
      final keyBytes = await _loadKeyBytes();
      if (keyBytes == null) return null;

      final itemsDao = ref.read(itemsDaoProvider);
      final dbItem   = await itemsDao.getItemById(trackId.toString());
      if (dbItem == null) return null;

      final nonceBytes = dbItem.cipherNonce;
      if (nonceBytes == null || nonceBytes.length != 12) return null;

      final encFile = File(encPath);
      if (!await encFile.exists()) return null;
      if (await encFile.length() <= 16) return null;

      final isVideo = postType.trim().toLowerCase() == 'video';
      final ext     = isVideo ? 'mp4' : 'mp3';
      final tmpDir  = await getTemporaryDirectory();
      final stamp   = DateTime.now().millisecondsSinceEpoch;
      final tmpPath = '${tmpDir.path}/tmp_track_${trackId}_$stamp.$ext';

      final result = await compute<Map<String, dynamic>, String?>(
        _decryptIsolate,
        {'encPath': encPath, 'nonce': nonceBytes, 'keyBytes': keyBytes, 'tmpPath': tmpPath},
      );

      if (result == null) return null;
      final tmp = File(result);
      if (!await tmp.exists() || await tmp.length() == 0) return null;

      _tempCache[trackId] = result;
      return result;
    } catch (e, st) {
      debugPrint('[Decrypt] Error track $trackId: $e\n$st');
      return null;
    }
  }

  void _prefetchNext() {
    final ni = _idx + 1;
    if (ni >= _tracks.length) return;

    final next = _tracks[ni];
    final dl   = _downloads[next.id];
    if (dl?.status != DownloadStatus.done || dl?.localPath == null) return;
    if (_tempCache.containsKey(next.id)) return;

    _prefetchFuture = _decryptToTemp(next.id, dl!.localPath!, next.postType)
        .then((p) => debugPrint('[Prefetch] Track ${next.id}: ${p != null ? "ok" : "skipped"}'))
        .catchError((e) => debugPrint('[Prefetch] Error: $e'));
  }

  // ── Core load / play ────────────────────────────────────────────────────

  Future<void> _load(int idx, {bool forceStream = false}) async {
    if (idx < 0 || idx >= _tracks.length) return;

    final myToken = ++_loadToken;
    final t = _tracks[idx];

    if (t.image != null && mounted) {
      precacheImage(CachedNetworkImageProvider(t.image!), context);
    }

    debugPrint('[Player] Loading "${t.title}" token=$myToken');

    _safe(() {
      _isLoading        = true;
      _idx              = idx;
      _forceStream      = forceStream;
      _pos              = Duration.zero;
      _dur              = Duration.zero;
      _loadError        = null;
      _videoEndFired    = false;
    });

    // Tear down old VIDEO controller in background (never blocks).
    final oldVideo = _video;
    if (mounted) setState(() => _video = null);
    unawaited(() async {
      try {
        if (oldVideo != null) {
          await oldVideo.pause();
          await oldVideo.dispose();
        }
      } catch (_) {}
    }());

    // For audio, just_audio handles transitions: a new setAudioSource()
    // implicitly aborts the previous one. We do NOT call stop() — that's
    // what was creating the deadlock.

    if (myToken != _loadToken) { _safe(() => _isLoading = false); return; }

    final dl       = _downloads[t.id];
    final encPath  = dl?.localPath;
    final hasLocal = !forceStream && encPath != null && File(encPath).existsSync();

    if (!forceStream && encPath != null && !hasLocal) {
      await _DownloadPrefs.removePath(t.id);
      final itemsDao = ref.read(itemsDaoProvider);
      await itemsDao.updateItemStatus(t.id.toString(), ItemStatus.failed);
      _safe(() => _downloads[t.id] = const TrackDownloadState(status: DownloadStatus.none));
      await _evictTempEntry(t.id);
    }

    if (myToken != _loadToken) { _safe(() => _isLoading = false); return; }

    final effectiveHasLocal = !forceStream &&
        (_downloads[t.id]?.localPath != null) &&
        File(_downloads[t.id]!.localPath!).existsSync();

    String? playPath;
    String? playUrl;

    if (effectiveHasLocal) {
      playPath = await _decryptToTemp(t.id, _downloads[t.id]!.localPath!, t.postType);
      if (myToken != _loadToken) { _safe(() => _isLoading = false); return; }

      if (playPath == null) {
        final isOnline = _online;
        _safe(() {
          _loadError = 'Could not decrypt the offline copy of "${t.title}".\n'
              '${isOnline ? 'Re-download or stream online to fix it.' : 'Re-download when back online.'}';
          _isLoading = false;
          _downloads[t.id] = const TrackDownloadState(status: DownloadStatus.none);
        });
        await _DownloadPrefs.removePath(t.id);
        final itemsDao = ref.read(itemsDaoProvider);
        await itemsDao.updateItemStatus(t.id.toString(), ItemStatus.failed);
        return;
      }
    } else {
      if (!_online) {
        _safe(() {
          _loadError =
          '"${t.title}" is not available offline.\nPlease connect to the internet.';
          _isLoading = false;
        });
        return;
      }

      final url = t.playbackUrl?.trim();
      if (url == null || url.isEmpty) {
        _safe(() {
          _loadError = 'No playback URL for "${t.title}".';
          _isLoading = false;
        });
        return;
      }
      playUrl = url;
    }

    // ── Playback init ─────────────────────────────────────────────────────
    try {
      if (_isVideo(t)) {
        late VideoPlayerController vc;
        if (playPath != null) {
          final f = File(playPath);
          if (!await f.exists() || await f.length() == 0) {
            throw Exception('Decrypted temp file invalid');
          }
          vc = VideoPlayerController.file(f);
        } else {
          vc = VideoPlayerController.networkUrl(Uri.parse(playUrl!));
        }

        await vc.initialize();
        if (myToken != _loadToken) {
          unawaited(vc.dispose());
          _safe(() => _isLoading = false);
          return;
        }

        if (mounted) setState(() => _dur = vc.value.duration);

        final listenerToken = myToken;
        vc.addListener(() {
          if (!mounted || listenerToken != _loadToken) return;
          setState(() {
            _pos         = vc.value.position;
            _dur         = vc.value.duration;
            _playing     = vc.value.isPlaying;
            _isBuffering = vc.value.isBuffering;
          });

          if (!_videoEndFired &&
              _switchLock == null &&
              _pendingIdx == null &&
              vc.value.duration > Duration.zero &&
              vc.value.position > Duration.zero &&
              vc.value.position >= vc.value.duration - const Duration(milliseconds: 200) &&
              !vc.value.isPlaying) {
            _videoEndFired = true;
            _requestSwitch(_idx + 1);
          }

          if (vc.value.hasError) {
            _safe(() => _loadError = 'Video error: ${vc.value.errorDescription ?? "unknown"}');
          }
        });

        if (!mounted) {
          unawaited(vc.dispose());
          return;
        }
        setState(() {
          _video = vc;
          _isLoading = false;
        });
        unawaited(vc.play());
      } else {
        // ── KEY FIX ──────────────────────────────────────────────────────
        // Call setAudioSource directly. just_audio handles superseded loads
        // internally — the previous one throws "interrupted" which we catch
        // here. No external chain, no stop(), no deadlock.
        try {
          if (playPath != null) {
            await _audio.setAudioSource(AudioSource.file(playPath));
          } else {
            await _audio.setAudioSource(AudioSource.uri(Uri.parse(playUrl!)));
          }
        } catch (e) {
          if (_isInterruptedError(e)) {
            // Superseded by a newer setAudioSource — nothing to do, the new
            // load is already running. Just bail quietly.
            debugPrint('[Player] setAudioSource superseded: $e');
            return;
          }
          rethrow;
        }

        if (myToken != _loadToken) {
          _safe(() => _isLoading = false);
          return;
        }

        _safe(() => _isLoading = false);
        unawaited(_audio.play().catchError((e) {
          if (!_isInterruptedError(e)) {
            debugPrint('[Player] audio.play error: $e');
          }
        }));
      }

      _prefetchNext();
    } catch (e, st) {
      if (_isInterruptedError(e)) {
        debugPrint('[Player] Load interrupted (expected): $e');
        return;
      }
      debugPrint('[Player] Playback error: $e\n$st');
      if (myToken == _loadToken) {
        _safe(() {
          if (!_online) {
            _loadError =
            'Connection lost while playing.\nPlease check your internet.';
          } else {
            _loadError =
            'Unable to play this media.\nPlease try again.';
          }
        });
      }
    } finally {
      if (myToken == _loadToken) {
        _safe(() => _isLoading = false);
      }
    }
  }

  // ── Playback controls ───────────────────────────────────────────────────

  void _togglePlay() {
    if (_video != null) {
      _video!.value.isPlaying ? _video!.pause() : _video!.play();
    } else {
      if (_playing) {
        unawaited(_audio.pause().catchError((_) {}));
      } else {
        unawaited(_audio.play().catchError((_) {}));
      }
    }
  }

  void _seek(double v) {
    if (_dur == Duration.zero) return;
    final pos = Duration(milliseconds: (v * _dur.inMilliseconds).round());
    if (_video != null) {
      _video!.seekTo(pos);
    } else {
      unawaited(_audio.seek(pos).catchError((_) {}));
    }
  }

  void _playNext() => _requestSwitch(_idx + 1);
  void _playPrev() => _requestSwitch(_idx - 1);

  // ── Download ────────────────────────────────────────────────────────────

  manifest_models.DownloadType _mapPostType(String postType) {
    switch (postType.trim().toLowerCase()) {
      case 'video': return manifest_models.DownloadType.video;
      default:      return manifest_models.DownloadType.song;
    }
  }

  Future<void> _download(TrackModel track) async {
    var url = track.playbackUrl?.trim();
    if (url == null || url.isEmpty) {
      _safe(() => _downloads[track.id] = const TrackDownloadState(status: DownloadStatus.error, errorMsg: 'no url'));
      return;
    }

    // Resolve relative URLs to absolute
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      const base = 'https://openzippers.com';
      url = url.startsWith('/') ? '$base$url' : '$base/$url';
    }

    if (!_online) {
      _safe(() => _downloads[track.id] = const TrackDownloadState(status: DownloadStatus.error, errorMsg: 'No internet connection'));
      return;
    }

    final existing = _downloads[track.id];
    if (existing?.status == DownloadStatus.done || existing?.status == DownloadStatus.downloading) return;

    _safe(() => _downloads[track.id] = const TrackDownloadState(status: DownloadStatus.downloading, progress: 0));

    final itemsDao = ref.read(itemsDaoProvider);
    final itemId   = track.id.toString();

    final dbItem = await itemsDao.getItemById(itemId);
    if (dbItem == null) {
      await itemsDao.upsertItem(LocalItem(
        id:             itemId,
        type:           _mapPostType(track.postType),
        title:          track.title,
        artist:         track.artist,
        coverUrl:       track.image,
        version:        1,
        bytes:          0,
        checksumSha256: '',
        purchasedAt:    null,
        status:         ItemStatus.downloading,
        localPath:      null,
        cipherNonce:    null,
        lastUpdated:    DateTime.now().toIso8601String(),
      ));
    } else {
      await itemsDao.updateItemStatus(itemId, ItemStatus.downloading);
    }

    final tmpDir  = await getTemporaryDirectory();
    final isVideo = _isVideo(track);
    final ext     = isVideo ? 'mp4' : 'mp3';
    final tmpFile = File('${tmpDir.path}/raw_$itemId.$ext');

    try {
      final keyBytes = await _loadKeyBytes();
      if (keyBytes == null) throw Exception('Missing encryption key — please sign in again');

      final authToken = await SecureStorageService.getAuthToken();
      if (authToken == null) throw Exception('Session expired — please sign in again');

      final isS3Url = url.contains('amazonaws.com') || url.contains('X-Amz-');
      await _dio.download(
        url,
        tmpFile.path,
        deleteOnError: true,
        onReceiveProgress: (received, total) {
          if (total <= 0) return;
          _safe(() => _downloads[track.id] = _downloads[track.id]!.copyWith(
            progress: (received / total * 0.88).clamp(0.0, 0.88),
          ));
        },
        options: Options(
          receiveTimeout: const Duration(minutes: 30),
          sendTimeout:    const Duration(minutes: 2),
          headers: {
            if (!isS3Url) 'Authorization': 'Bearer $authToken',
          },
        ),
      );

      final dlSize = await tmpFile.exists() ? await tmpFile.length() : 0;
      if (dlSize == 0) throw Exception('Downloaded file is empty');

      _safe(() => _downloads[track.id] = _downloads[track.id]!.copyWith(progress: 0.90));

      final docs   = await getApplicationDocumentsDirectory();
      final encDir = Directory('${docs.path}/encrypted');
      if (!await encDir.exists()) await encDir.create(recursive: true);
      final encFilePath = '${encDir.path}/$itemId.enc';

      Map<String, dynamic>? encResult;
      if (dlSize > 50 * 1024 * 1024) {
        encResult = await compute<Map<String, dynamic>, Map<String, dynamic>?>(
          _encryptFilePath,
          {'rawPath': tmpFile.path, 'keyBytes': keyBytes, 'encPath': encFilePath},
        );
      } else {
        final rawBytes = await tmpFile.readAsBytes();
        encResult = await compute<Map<String, dynamic>, Map<String, dynamic>?>(
          _encryptIsolate,
          {'rawBytes': rawBytes, 'keyBytes': keyBytes, 'encPath': encFilePath},
        );
      }

      if (encResult == null) throw Exception('Encrypt failed');
      final nonce = encResult['nonce'] as Uint8List;
      if (nonce.length != 12) throw Exception('Bad nonce length');

      _safe(() => _downloads[track.id] = _downloads[track.id]!.copyWith(progress: 0.96));

      await itemsDao.updateItemLocalData(itemId, encFilePath, nonce);
      await itemsDao.updateItemStatus(itemId, ItemStatus.downloaded);
      await _DownloadPrefs.savePath(track.id, encFilePath);

      _safe(() => _downloads[track.id] = TrackDownloadState(
        status:    DownloadStatus.done,
        progress:  1.0,
        localPath: encFilePath,
      ));

      if (_idx == _tracks.indexOf(track) && (_loadError != null || _dur == Duration.zero)) {
        _safe(() => _loadError = null);
        _requestSwitch(_idx);
      }
    } catch (e, st) {
      debugPrint('[Download] Error "${track.title}": $e\n$st');
      await itemsDao.updateItemStatus(itemId, ItemStatus.failed);
      _safe(() => _downloads[track.id] = TrackDownloadState(
        status:   DownloadStatus.error,
        errorMsg: e.toString(),
      ));
    } finally {
      if (await tmpFile.exists()) {
        try { await tmpFile.delete(); } catch (_) {}
      }
    }
  }

  Future<void> _downloadAll() async {
    if (_isDownloadingAll || _allDownloaded) return;
    if (!_online) {
      _safe(() => _loadError = 'You are offline. Connect to download tracks.');
      return;
    }
    setState(() => _isDownloadingAll = true);
    for (final track in _tracks) {
      if (!mounted) break;
      if (_downloads[track.id]?.status == DownloadStatus.done) continue;
      await _download(track);
    }
    _safe(() => _isDownloadingAll = false);
  }

  String _fmt(Duration d) {
    final m = d.inMinutes;
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  double get _progress => _dur.inMilliseconds > 0
      ? (_pos.inMilliseconds / _dur.inMilliseconds).clamp(0.0, 1.0)
      : 0.0;

  // ── UI ──────────────────────────────────────────────────────────────────

  Widget _buildMediaArea() {
    final t = _current;

    // if (_loadError != null) {
    //   return LayoutBuilder(builder: (context, constraints) {
    //     return Container(
    //       color: Colors.black,
    //       width: constraints.maxWidth,
    //       height: constraints.maxHeight,
    //       padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
    //       child: Column(
    //         mainAxisAlignment: MainAxisAlignment.center,
    //         mainAxisSize: MainAxisSize.min,
    //         children: [
    //           const Icon(Icons.error_outline, color: Colors.redAccent, size: 32),
    //           const SizedBox(height: 6),
    //           Text(_loadError!,
    //               style: const TextStyle(color: Colors.white70, fontSize: 11),
    //               textAlign: TextAlign.center,
    //               maxLines: 6,
    //               overflow: TextOverflow.ellipsis),
    //           const SizedBox(height: 10),
    //           Wrap(
    //             alignment: WrapAlignment.center,
    //             spacing: 8,
    //             runSpacing: 6,
    //             children: [
    //               if (t != null)
    //                 _errorBtn(
    //                   icon: Icons.refresh,
    //                   label: 'Retry',
    //                   color: const Color(0xFFe91e8c),
    //                   onTap: () {
    //                     _safe(() => _loadError = null);
    //                     _requestSwitch(_idx);
    //                   },
    //                 ),
    //               if (t != null && _online)
    //                 _errorBtn(
    //                   icon: Icons.download_outlined,
    //                   label: 'Re-download',
    //                   color: Colors.white54,
    //                   onTap: () async {
    //                     _safe(() {
    //                       _downloads[t.id] = const TrackDownloadState(status: DownloadStatus.none);
    //                       _loadError = null;
    //                     });
    //                     await _DownloadPrefs.removePath(t.id);
    //                     await _evictTempEntry(t.id);
    //                     await _download(t);
    //                   },
    //                 ),
    //               if (t != null && (t.hasPlaybackUrl) && _online)
    //                 _errorBtn(
    //                   icon: Icons.wifi,
    //                   label: 'Stream online',
    //                   color: Colors.white54,
    //                   onTap: () => _requestSwitch(_idx, forceStream: true),
    //                 ),
    //               if (!_online)
    //                 _errorBtn(
    //                   icon: Icons.wifi_off,
    //                   label: 'Check connection',
    //                   color: Colors.white38,
    //                   onTap: _initConnectivity,
    //                 ),
    //             ],
    //           ),
    //         ],
    //       ),
    //     );
    //   });
    // }
    if (_loadError != null) {
      return Container(
        color: const Color(0xFF111827),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [

                Icon(
                  _online ? Icons.error_outline : Icons.wifi_off,
                  color: Colors.white70,
                  size: 60,
                ),

                const SizedBox(height: 18),

                Text(
                  _online
                      ? 'Something went wrong'
                      : 'No Internet Connection',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),

                const SizedBox(height: 10),

                Text(
                  _loadError!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white60,
                    fontSize: 14,
                  ),
                ),

                const SizedBox(height: 28),

                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [

                    ElevatedButton.icon(
                      onPressed: () {
                        _safe(() => _loadError = null);
                        _requestSwitch(_idx);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFe91e8c),
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
                    ),

                    if (_online) ...[
                      const SizedBox(width: 12),

                      OutlinedButton.icon(
                        onPressed: _initConnectivity,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white24),
                        ),
                        icon: const Icon(Icons.wifi),
                        label: const Text('Refresh Network'),
                      ),
                    ]
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (_isLoading && _video == null && !_playing) {
      return Container(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Background cover image
            if (_current?.image != null)
              CachedNetworkImage(
                imageUrl: _current!.image!,
                fit: BoxFit.cover,
                fadeInDuration: const Duration(milliseconds: 200),
                placeholder: (_, __) => Container(
                  color: const Color(0xFF161c27),
                ),
                errorWidget: (_, __, ___) => Container(
                  color: const Color(0xFF161c27),
                  child: const Icon(
                    Icons.music_note,
                    color: Colors.white24,
                    size: 80,
                  ),
                ),
              )
            else
              Container(
                color: const Color(0xFF161c27),
                child: const Icon(
                  Icons.music_note,
                  color: Colors.white24,
                  size: 80,
                ),
              ),

            // Blur/Dark overlay
            Positioned.fill(
              child: Container(
                color: Colors.black.withOpacity(0.72),
              ),
            ),

            // Center content
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [

                const CircularProgressIndicator(
                  color: Color(0xFFe91e8c),
                ),

                const SizedBox(height: 18),

                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    _current?.title ?? 'Loading...',
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),

                const SizedBox(height: 8),

                Text(
                  _current?.artist ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Container(
      color: Colors.black,
      child: Stack(
        children: [
          if (_video != null && _video!.value.isInitialized)
            SizedBox.expand(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: _video!.value.size.width,
                  height: _video!.value.size.height,
                  child: VideoPlayer(_video!),
                ),
              ),
            )
          else if (t?.image != null) ...[
            SizedBox.expand(
              child: CachedNetworkImage(
                imageUrl: t!.image!,
                fit: BoxFit.cover,
                fadeInDuration: Duration.zero,
                errorWidget: (_, __, ___) => const Center(
                  child: Icon(
                    Icons.music_note,
                    color: Colors.white24,
                    size: 80,
                  ),
                ),
              ),
            ),

            Positioned.fill(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black54,
                      Colors.black87,
                    ],
                  ),
                ),
              ),
            ),
          ]
          else
            const Center(child: Icon(Icons.music_note, color: Colors.white24, size: 80)),
          if (_isBuffering)
            Positioned(
              top: 0, left: 0, right: 0,
              child: LinearProgressIndicator(
                value: null,
                color: const Color(0xFFe91e8c),
                backgroundColor: Colors.transparent,
                minHeight: 2,
              ),
            ),
        ],
      ),
    );
  }

  Widget _errorBtn({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        border: Border.all(color: color, width: 1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 12),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
        ],
      ),
    ),
  );

  Widget _buildControls() {
    final t = _current;
    final hasMedia = _dur > Duration.zero || _video != null || _playing;

    return Container(
      color: const Color(0xFF161c27),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(children: [
                      if (!_online) ...[
                        const Icon(Icons.wifi_off, color: Colors.amber, size: 12),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: Text(t?.title ?? '—',
                            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ]),
                    const SizedBox(height: 2),
                    Text(
                      t?.artist ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _buildDownloadAllButton(),
            ],
          ),
          const SizedBox(height: 4),
          Row(children: [
            Text(_fmt(_pos), style: const TextStyle(color: Colors.white54, fontSize: 11)),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 2,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
                ),
                child: Slider(
                  value: _progress,
                  onChanged: hasMedia ? _seek : null,
                  activeColor: const Color(0xFFe91e8c),
                  inactiveColor: Colors.white12,
                ),
              ),
            ),
            Text(_fmt(_dur), style: const TextStyle(color: Colors.white54, fontSize: 11)),
          ]),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                icon: const Icon(Icons.skip_previous, color: Colors.white70, size: 28),
                onPressed: _idx > 0 ? _playPrev : null,
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: hasMedia ? _togglePlay : null,
                child: Container(
                  width: 42, height: 42,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: hasMedia ? const Color(0xFFe91e8c) : Colors.white24,
                  ),
                  child: Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 22),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.skip_next, color: Colors.white70, size: 28),
                onPressed: _idx < _tracks.length - 1 ? _playNext : null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDownloadAllButton() {
    if (_loadingPrefs) {
      return const SizedBox(
        width: 16, height: 16,
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white38),
      );
    }
    if (_allDownloaded) {
      return Row(mainAxisSize: MainAxisSize.min, children: const [
        Icon(Icons.download_done, color: Color(0xFF1db954), size: 16),
        SizedBox(width: 4),
        Text('Downloaded', style: TextStyle(color: Color(0xFF1db954), fontSize: 11)),
      ]);
    }
    if (_isDownloadingAll) {
      final done  = _downloadedCount;
      final total = _tracks.length;
      return Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          width: 90,
          child: LinearProgressIndicator(
            value: total > 0 ? done / total : 0,
            color: const Color(0xFFe91e8c),
            backgroundColor: Colors.white12,
            minHeight: 4,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(height: 3),
        Text('$done / $total', style: const TextStyle(color: Colors.white54, fontSize: 10)),
      ]);
    }
    return GestureDetector(
      onTap: _online ? _downloadAll : null,
      child: Opacity(
        opacity: _online ? 1.0 : 0.4,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFe91e8c), width: 1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: const [
            Icon(Icons.download_outlined, color: Color(0xFFe91e8c), size: 14),
            SizedBox(width: 4),
            Text('Download All', style: TextStyle(color: Color(0xFFe91e8c), fontSize: 11, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }

  Widget _buildQueueHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        color: Color(0xFF161c27),
        border: Border(
          top: BorderSide(color: Colors.white10),
          bottom: BorderSide(color: Colors.white10),
        ),
      ),
      child: Row(children: [
        const Icon(Icons.queue_music, color: Color(0xFFe91e8c), size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(widget.playlist.name,
              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
              maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        Text('${widget.playlist.actualTrackCount} tracks',
            style: const TextStyle(color: Colors.white38, fontSize: 11)),
      ]),
    );
  }

  Widget _buildDownloadButton(TrackModel track) {
    final dl = _downloads[track.id] ?? const TrackDownloadState();
    switch (dl.status) {
      case DownloadStatus.none:
        return IconButton(
          icon: Icon(Icons.download_outlined,
              color: _online ? Colors.white54 : Colors.white24, size: 20),
          onPressed: _online ? () => _download(track) : null,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          tooltip: _online ? 'Download' : 'Offline',
        );
      case DownloadStatus.downloading:
        return SizedBox(
          width: 28, height: 28,
          child: Stack(
            clipBehavior: Clip.hardEdge,
            alignment: Alignment.center,
            children: [
              CircularProgressIndicator(
                value: dl.progress > 0 ? dl.progress : null,
                strokeWidth: 2.5,
                color: const Color(0xFFe91e8c),
                backgroundColor: Colors.white12,
              ),
              Text('${(dl.progress * 100).round()}%',
                  style: const TextStyle(color: Colors.white, fontSize: 7)),
            ],
          ),
        );
      case DownloadStatus.done:
        return const Icon(Icons.download_done, color: Color(0xFF1db954), size: 20);
      case DownloadStatus.error:
        return IconButton(
          icon: const Icon(Icons.error_outline, color: Colors.redAccent, size: 20),
          onPressed: () => _download(track),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          tooltip: dl.errorMsg ?? 'Retry',
        );
    }
  }

  Widget _buildQueueList() {
    return ListView.builder(
      itemCount: _tracks.length,
      itemBuilder: (_, i) {
        final tr        = _tracks[i];
        final isVid     = _isVideo(tr);
        final active    = i == _idx;
        final dl        = _downloads[tr.id] ?? const TrackDownloadState();
        final isOffline = dl.status == DownloadStatus.done;

        return GestureDetector(
          onTap: () {
            if (i == _idx && !_isLoading && _loadError == null) {
              _togglePlay();
            } else {
              _requestSwitch(i);
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: active ? const Color(0xFFe91e8c).withOpacity(0.10) : Colors.transparent,
              border: Border(
                left: BorderSide(
                    color: active ? const Color(0xFFe91e8c) : Colors.transparent, width: 3),
                bottom: const BorderSide(color: Colors.white10),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: tr.image != null
                      ? CachedNetworkImage(
                    imageUrl: tr.image!,
                    width: 50, height: 50,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => _thumb(isVid),
                  )
                      : _thumb(isVid),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(children: [
                        if (isOffline) ...[
                          const Icon(Icons.offline_pin, size: 11, color: Color(0xFF1db954)),
                          const SizedBox(width: 3),
                        ],
                        Expanded(
                          child: Text(tr.title,
                              style: TextStyle(
                                color: active ? const Color(0xFFe91e8c) : Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                      ]),
                      const SizedBox(height: 3),
                      Text(tr.artist,
                          style: const TextStyle(color: Colors.white54, fontSize: 12)),
                      const SizedBox(height: 2),
                      Text(
                        active && _dur > Duration.zero ? _fmt(_dur) : tr.duration,
                        style: const TextStyle(color: Colors.white38, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 22, height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isVid ? const Color(0xFFe040a0) : const Color(0xFF1db954),
                      ),
                      child: Icon(isVid ? Icons.videocam : Icons.music_note,
                          size: 12, color: Colors.white),
                    ),
                    const SizedBox(height: 6),
                    _buildDownloadButton(tr),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _thumb(bool isVideo) => Container(
    width: 50, height: 50,
    color: Colors.white10,
    child: Icon(isVideo ? Icons.videocam : Icons.music_note,
        color: Colors.white38, size: 20),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0f1623),
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: _handleBack,
        ),
        title: Row(children: [
          if (!_online) ...[
            const Icon(Icons.wifi_off, size: 14, color: Colors.amber),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Text('${widget.playlist.name} — Collection',
                style: const TextStyle(fontSize: 14),
                maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ]),
        backgroundColor: const Color(0xFF161c27),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: OrientationBuilder(
        builder: (context, orientation) {
          if (orientation == Orientation.portrait) {
            return SafeArea(
              child: Column(
              children: [
                SizedBox(
                  height: MediaQuery.of(context).size.height * 0.32,
                  child: _buildMediaArea(),
                ),
                _buildControls(),
                _buildQueueHeader(),
                Expanded(child: _buildQueueList()),
              ],
            ),);
          }
          return SafeArea(
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: Column(children: [
                      Expanded(child: _buildMediaArea()),
                      SingleChildScrollView(child: _buildControls()),  // ← Change 2
                    ]),
                  ),
                  SizedBox(
                    width: 280,
                    child: Column(children: [
                      _buildQueueHeader(),
                      Expanded(child: _buildQueueList()),
                    ]),
                  ),
                ],
              ),        // ← closing of Row
          );          // ←
        },
      ),
    );
  }
}