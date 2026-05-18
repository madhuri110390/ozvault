import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';
import '../../downloads/domain/downloads_notifier.dart';
import '../../downloads/data/database/database.dart';
import '../../downloads/data/models/local_item.dart';
import '../../manifest/domain/manifest_notifier.dart';
import '../../../core/crypto/crypto_service.dart';
import '../../../core/storage/secure_storage_service.dart';

class _VideoDecryptResult {
  final String? path;
  final String? error;
  const _VideoDecryptResult({this.path, this.error});
}

Future<_VideoDecryptResult> _videoDecryptIsolate(
    Map<String, dynamic> args) async {
  final encPath = args['encPath'] as String;
  final nonceBytes = args['nonce'] as Uint8List;
  final keyBytes = args['keyBytes'] as Uint8List;
  final tmpPath = args['tmpPath'] as String;

  try {
    final encFile = File(encPath);
    if (!await encFile.exists()) {
      return const _VideoDecryptResult(error: 'Encrypted file is missing');
    }

    final encBytes = await encFile.readAsBytes();
    const macLen = 16;
    if (encBytes.length <= macLen) {
      return const _VideoDecryptResult(error: 'Encrypted file is corrupted');
    }

    final cipherText =
    Uint8List.sublistView(encBytes, 0, encBytes.length - macLen);
    final macBytes = Uint8List.sublistView(encBytes, encBytes.length - macLen);

    final algorithm = AesGcm.with256bits();
    final secretBox =
    SecretBox(cipherText, nonce: nonceBytes, mac: Mac(macBytes));
    final secretKey = SecretKey(keyBytes);

    final plain = await algorithm.decrypt(secretBox, secretKey: secretKey);
    if (plain.isEmpty) {
      return const _VideoDecryptResult(error: 'Decrypted file is empty');
    }

    final sink = File(tmpPath).openWrite();
    sink.add(plain);
    await sink.flush();
    await sink.close();

    return _VideoDecryptResult(path: tmpPath);
  } on SecretBoxAuthenticationError {
    return const _VideoDecryptResult(
        error: 'Decryption failed: wrong key or corrupted file');
  } catch (e, st) {
    debugPrint('[VideoDecryptIsolate] $e\n$st');
    return _VideoDecryptResult(error: e.toString());
  }
}

class VideoPlayerScreen extends ConsumerStatefulWidget {
  final String itemId;

  const VideoPlayerScreen({super.key, required this.itemId});

  @override
  ConsumerState<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends ConsumerState<VideoPlayerScreen> {
  VideoPlayerController? _controller;
  Item? _item;
  bool _showControls = true;
  bool _isLoading = true;
  // Shown to the user while _isLoading is true so they see progress.
  String _loadingStatus = 'Opening…';
  String? _error;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _playing = false;
  bool _buffering = false;
  Timer? _hideControlsTimer;
  // Guard: set to true in dispose() so any in-flight _initializePlayer
  // continuation knows to abandon work instead of touching the widget tree
  // or calling VideoPlayerController.initialize() after the screen is gone.
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _initializePlayer();
  }


  void _setStatus(String msg) {
    if (mounted && !_disposed) setState(() => _loadingStatus = msg);
  }

  Future<void> _initializePlayer() async {
    try {
      // ── Step 1: DB + file existence check ──────────────────────────────
      _setStatus('Loading...');
      final itemsDao = ref.read(itemsDaoProvider);
      final item = await itemsDao.getItemById(widget.itemId);

      if (item == null) throw Exception('Item not found in library');
      if (item.localPath == null || item.cipherNonce == null) {
        throw Exception('Video has not been downloaded yet');
      }

      final encFile = File(item.localPath!);
      if (!await encFile.exists()) {
        throw Exception('Encrypted video file is missing');
      }

      if (mounted && !_disposed) setState(() => _item = item);

      // ── Step 2: Cache-first fast path ──────────────────────────────────
      // Check for an already-decrypted cache BEFORE touching the keychain.
      // On a re-open this skips both keychain reads AND the decrypt entirely,
      // cutting startup from ~2-5 s down to ~200-400 ms (just initialize()).
      final tmpDir = await getTemporaryDirectory();
      final encStat = await encFile.stat();
      final cacheKey =
          '${item.id}_${encStat.size}_${encStat.modified.millisecondsSinceEpoch}';
      final cachedPath = '${tmpDir.path}/oz_vault_video_$cacheKey.mp4';
      final cachedFile = File(cachedPath);

      String resolvedPath;

      if (await cachedFile.exists() && await cachedFile.length() > 0) {
        // Cache hit — skip keychain + decrypt entirely.
        resolvedPath = cachedPath;
        _setStatus('Starting player…');
      } else {
        // ── Step 3: Keychain reads — run in parallel ────────────────────
        // getAuthToken and getUserKey are independent; running them
        // sequentially used to waste 40-160 ms. Future.wait runs both at
        // the same time.
        _setStatus('Loading encryption key…');
        final List<dynamic> secrets = await Future.wait([
          SecureStorageService.getAuthToken(),
          SecureStorageService.getUserKey(),
        ]);
        if (_disposed) return;

        final authToken = secrets[0] as String?;
        final storedKeyRaw = secrets[1] as List<int>?;

        if (authToken == null) throw Exception('Not signed in');

        Uint8List keyBytes;
        if (storedKeyRaw != null && storedKeyRaw.isNotEmpty) {
          keyBytes = Uint8List.fromList(storedKeyRaw);
        } else {
          // Key not cached locally — fetch from server (rare after first open).
          _setStatus('Fetching encryption key…');
          final userKey = await CryptoService.getUserKey(authToken);
          if (_disposed) return;
          final extracted = await userKey.extractBytes();
          keyBytes = Uint8List.fromList(extracted);
          // Save in background — don't await; it's a best-effort cache.
          unawaited(SecureStorageService.saveUserKey(keyBytes));
        }

        // ── Step 4: Decrypt in isolate ─────────────────────────────────
        // This is the dominant cost for first-open (AES-GCM over full file).
        // We run it in a separate isolate so the UI stays responsive.
        _setStatus('Decrypting video…');
        unawaited(_cleanStaleCaches(tmpDir.path, item.id, cacheKey));

        final result = await compute<Map<String, dynamic>, _VideoDecryptResult>(
          _videoDecryptIsolate,
          {
            'encPath': item.localPath!,
            'nonce': item.cipherNonce!,
            'keyBytes': keyBytes,
            'tmpPath': cachedPath,
          },
        );

        if (!mounted || _disposed) return;
        if (result.path == null) {
          throw Exception(result.error ?? 'Failed to decrypt video');
        }
        resolvedPath = result.path!;
        _setStatus('Starting player…');
      }

      // ── Step 5: Initialize the native player ───────────────────────────
      // CRITICAL: bail out before VideoPlayerController.initialize() if the
      // user navigated away. initialize() acquires native platform-channel
      // locks. If the widget is mid-dispose at the same time, those locks
      // deadlock the main isolate — that is the ANR seen when pressing back
      // repeatedly while the loading screen is on screen.
      if (!mounted || _disposed) return;

      final tmpFile = File(resolvedPath);
      if (!await tmpFile.exists() || await tmpFile.length() == 0) {
        throw Exception('Decrypted file is empty or missing');
      }

      final controller = VideoPlayerController.file(tmpFile);

      if (_disposed) {
        unawaited(controller.dispose());
        return;
      }

      await controller.initialize();

      if (!mounted || _disposed) {
        unawaited(controller.dispose());
        return;
      }

      controller.addListener(_onControllerUpdate);

      setState(() {
        _controller = controller;
        _duration = controller.value.duration;
        _isLoading = false;
      });

      try {
        await controller.play();
      } catch (e) {
        debugPrint('[VideoPlayer] play() failed: $e');
      }
      _startHideControlsTimer();
    } catch (e, st) {
      debugPrint('[VideoPlayer] init error: $e\n$st');
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _cleanStaleCaches(
      String tmpDir, String itemId, String keepKey) async {
    try {
      final dir = Directory(tmpDir);
      if (!await dir.exists()) return;
      final prefix = 'oz_vault_video_${itemId}_';
      final keepName = 'oz_vault_video_$keepKey.mp4';
      await for (final entry in dir.list(followLinks: false)) {
        if (entry is! File) continue;
        final name = p.basename(entry.path);
        if (name.startsWith(prefix) && name != keepName) {
          try {
            await entry.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  void _onControllerUpdate() {
    if (!mounted || _controller == null) return;

    final v = _controller!.value;

    if (_position == v.position &&
        _playing == v.isPlaying &&
        _buffering == v.isBuffering) {
      return;
    }

    if (mounted) {
      setState(() {
        _position = v.position;
        _duration = v.duration;
        _playing = v.isPlaying;
        _buffering = v.isBuffering;
      });
    }
  }

  void _startHideControlsTimer() {
    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _playing) {
        setState(() => _showControls = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _showControls = !_showControls);
    if (_showControls) _startHideControlsTimer();
  }

  void _togglePlay() {
    if (_controller == null) return;
    if (_controller!.value.isPlaying) {
      _controller!.pause();
      _hideControlsTimer?.cancel();
      setState(() => _showControls = true);
    } else {
      _controller!.play();
      _startHideControlsTimer();
    }
  }

  Future<void> _seek(Duration position) async {
    if (_controller == null) return;
    final clamped = position < Duration.zero
        ? Duration.zero
        : position > _duration
        ? _duration
        : position;
    await _controller!.seekTo(clamped);
  }

  void _handleBack() {
    // Don't await pause()/dispose() before popping — that was the source of
    // the laggy back-button behavior the user reported. The controller is
    // torn down in dispose() asynchronously after the pop.
    _hideControlsTimer?.cancel();
    final c = _controller;
    if (c != null) {
      unawaited(c.pause().catchError((_) {}));
    }
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/library');
    }
  }


  @override
  void dispose() {
    // Set _disposed FIRST so any in-flight _initializePlayer continuation
    // skips VideoPlayerController.initialize() and avoids the ANR.
    _disposed = true;
    _hideControlsTimer?.cancel();

    final c = _controller;
    if (c != null) {
      try {
        c.removeListener(_onControllerUpdate);
      } catch (_) {}
      unawaited(c.dispose());
    }

    // Keep the cached decrypted file on disk so re-opening the same video
    // is instant. It will be replaced when the encrypted source changes
    // (different size/mtime → different cache key) and stale entries for
    // the same item are cleaned up on the next decrypt.
    super.dispose();
  }

  String _fmt(Duration d) {
    final h = d.inHours;
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleBack();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          bottom: false,
          child: _buildBody(),
        ),
      ),
    );
  }

  Widget _buildBody() {
    final isLandscape = MediaQuery.of(context).size.width > MediaQuery.of(context).size.height;
    if (_isLoading) {
      return Stack(
        children: [
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const CircularProgressIndicator(color: Color(0xFFe91e8c)),
                const SizedBox(height: 16),
                Text(
                  _loadingStatus,
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ],
            ),
          ),
          Positioned(
            top: 8,
            left: 8,
            child: IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              onPressed: _handleBack,
            ),
          ),
        ],
      );
    }

    if (_error != null) {
      return Stack(
        children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error_outline,
                      color: Colors.redAccent, size: 56),
                  const SizedBox(height: 16),
                  const Text(
                    'Unable to play video',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: _handleBack,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFe91e8c),
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('Back to library'),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    final c = _controller;
    if (c == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return GestureDetector(
      onTap: _toggleControls,
      behavior: HitTestBehavior.opaque,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: AspectRatio(
              aspectRatio: c.value.aspectRatio > 0 ? c.value.aspectRatio : 16 / 9,
              child: VideoPlayer(c),
            ),
          ),
          if (_buffering)
            const Center(
              child: CircularProgressIndicator(color: Color(0xFFe91e8c)),
            ),
          if (_showControls) ...[
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black87, Colors.transparent],
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: _handleBack,
                    ),
                    Expanded(
                      child: Text(
                        _item?.title ?? '',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Colors.black87, Colors.transparent],
                  ),
                ),
                padding: EdgeInsets.fromLTRB(12, isLandscape ? 0 : 12, 12,
    MediaQuery.of(context).padding.bottom + (isLandscape ? 0 : 8)),
    constraints: BoxConstraints(
    maxHeight: MediaQuery.of(context).size.height * (isLandscape ? 0.55 : 0.45),
    ),
    child: SingleChildScrollView(
    child: Column(
    mainAxisSize: MainAxisSize.min,
    children: [
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 2,
                        thumbShape:
                        const RoundSliderThumbShape(enabledThumbRadius: 6),
                        overlayShape:
                        const RoundSliderOverlayShape(overlayRadius: 12),
                      ),
                      child: Slider(
                        value: _duration.inMilliseconds > 0
                            ? (_position.inMilliseconds /
                            _duration.inMilliseconds)
                            .clamp(0.0, 1.0)
                            : 0.0,
                        onChanged: _duration.inMilliseconds > 0
                            ? (v) {
                          _seek(Duration(
                            milliseconds:
                            (v * _duration.inMilliseconds).round(),
                          ));
                          _startHideControlsTimer();
                        }
                            : null,
                        activeColor: const Color(0xFFe91e8c),
                        inactiveColor: Colors.white24,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(_fmt(_position),
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 12)),
                          Text(_fmt(_duration),
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 12)),
                        ],
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.replay_10,
                              color: Colors.white, size: isLandscape ? 22 : 32,),
                          onPressed: () {
                            _seek(_position - const Duration(seconds: 10));
                            _startHideControlsTimer();
                          },
                        ),
                        IconButton(
                          iconSize: isLandscape ? 36 : 56,
                          icon: Icon(
                            _playing
                                ? Icons.pause_circle_filled
                                : Icons.play_circle_filled,
                            color: Colors.white,
                          ),
                          onPressed: _togglePlay,
                        ),
    IconButton(
    icon: const Icon(Icons.forward_10,
    color: Colors.white, size: isLandscape ? 22 : 32,),
    onPressed: () {
    _seek(_position + const Duration(seconds: 10));
    _startHideControlsTimer();
    },
    ),
                      ],
                    ),
    ],
    ),
    ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}