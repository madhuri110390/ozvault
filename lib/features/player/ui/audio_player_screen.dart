import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:audio_session/audio_session.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import '../../downloads/domain/downloads_notifier.dart';
import '../../downloads/data/database/database.dart';
import '../../manifest/domain/manifest_notifier.dart';
import '../../../core/crypto/crypto_service.dart';
import '../../../core/network/image_service.dart';
import '../../../core/storage/secure_storage_service.dart';

class _AudioDecryptResult {
  final String? path;
  final String? error;
  const _AudioDecryptResult({this.path, this.error});
}

Future<_AudioDecryptResult> _audioDecryptIsolate(
    Map<String, dynamic> args) async {
  final encPath = args['encPath'] as String;
  final nonceBytes = args['nonce'] as Uint8List;
  final keyBytes = args['keyBytes'] as Uint8List;
  final tmpPath = args['tmpPath'] as String;

  try {
    final encFile = File(encPath);
    if (!await encFile.exists()) {
      return const _AudioDecryptResult(error: 'Encrypted file is missing');
    }

    final encBytes = await encFile.readAsBytes();
    const macLen = 16;
    if (encBytes.length <= macLen) {
      return const _AudioDecryptResult(error: 'Encrypted file is corrupted');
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
      return const _AudioDecryptResult(error: 'Decrypted file is empty');
    }

    final sink = File(tmpPath).openWrite();
    sink.add(plain);
    await sink.flush();
    await sink.close();

    return _AudioDecryptResult(path: tmpPath);
  } on SecretBoxAuthenticationError {
    return const _AudioDecryptResult(
        error: 'Decryption failed: wrong key or corrupted file');
  } catch (e, st) {
    debugPrint('[AudioDecryptIsolate] $e\n$st');
    return _AudioDecryptResult(error: e.toString());
  }
}

// Detect audio container from the first bytes so we use the right extension.
// just_audio on iOS / older Android can fail when the file extension does not
// match the actual codec, leaving the cover visible with no playback.
String _audioExtensionFromMagic(List<int> head) {
  if (head.length >= 4) {
    // ID3 tag -> mp3
    if (head[0] == 0x49 && head[1] == 0x44 && head[2] == 0x33) return '.mp3';
    // MPEG frame sync (0xFFEx / 0xFFFx) -> mp3
    if (head[0] == 0xFF && (head[1] & 0xE0) == 0xE0) return '.mp3';
    // RIFF...WAVE -> wav
    if (head[0] == 0x52 &&
        head[1] == 0x49 &&
        head[2] == 0x46 &&
        head[3] == 0x46) return '.wav';
    // OggS -> ogg
    if (head[0] == 0x4F &&
        head[1] == 0x67 &&
        head[2] == 0x67 &&
        head[3] == 0x53) return '.ogg';
    // fLaC -> flac
    if (head[0] == 0x66 &&
        head[1] == 0x4C &&
        head[2] == 0x61 &&
        head[3] == 0x43) return '.flac';
  }
  if (head.length >= 12) {
    // 'ftyp' at offset 4 -> m4a/mp4
    if (head[4] == 0x66 &&
        head[5] == 0x74 &&
        head[6] == 0x79 &&
        head[7] == 0x70) return '.m4a';
  }
  return '.mp3';
}

class AudioPlayerScreen extends ConsumerStatefulWidget {
  final String itemId;

  const AudioPlayerScreen({super.key, required this.itemId});

  @override
  ConsumerState<AudioPlayerScreen> createState() => _AudioPlayerScreenState();
}

class _AudioPlayerScreenState extends ConsumerState<AudioPlayerScreen> {
  final AudioPlayer _player = AudioPlayer();
  Item? _item;
  bool _isLoading = true;
  String? _error;

  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _playing = false;
  bool _buffering = false;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration?>? _durSub;
  StreamSubscription<PlayerState>? _stateSub;

  @override
  void initState() {
    super.initState();
    _posSub = _player.positionStream.listen((p) {
      if (mounted) setState(() => _position = p);
    });
    _durSub = _player.durationStream.listen((d) {
      if (mounted) setState(() => _duration = d ?? Duration.zero);
    });
    _stateSub = _player.playerStateStream.listen((s) {
      if (!mounted) return;
      setState(() {
        _playing = s.playing;
        _buffering = s.processingState == ProcessingState.buffering ||
            s.processingState == ProcessingState.loading;
      });
    });
    _initializePlayer();
  }

  Future<void> _initializePlayer() async {
    try {
      // Configure audio session up-front. Without this, on some Android
      // devices the system never grants audio focus and play() silently
      // no-ops while the cover stays visible.
      try {
        final session = await AudioSession.instance;
        await session.configure(const AudioSessionConfiguration.music());
      } catch (e) {
        debugPrint('[AudioPlayer] audio session configure failed: $e');
      }

      final itemsDao = ref.read(itemsDaoProvider);
      final item = await itemsDao.getItemById(widget.itemId);

      if (item == null) {
        throw Exception('Audio not found in library');
      }
      if (item.localPath == null || item.cipherNonce == null) {
        throw Exception('Audio has not been downloaded yet');
      }

      final encFile = File(item.localPath!);
      if (!await encFile.exists()) {
        throw Exception('Encrypted audio file is missing');
      }

      if (mounted) setState(() => _item = item);

      final authToken = await SecureStorageService.getAuthToken();
      if (authToken == null) {
        throw Exception('Not signed in');
      }

      Uint8List keyBytes;
      final storedKey = await SecureStorageService.getUserKey();
      if (storedKey != null && storedKey.isNotEmpty) {
        keyBytes = Uint8List.fromList(storedKey);
      } else {
        final userKey = await CryptoService.getUserKey(authToken);
        final extracted = await userKey.extractBytes();
        keyBytes = Uint8List.fromList(extracted);
        await SecureStorageService.saveUserKey(keyBytes);
      }

      // ----- Decrypt to a temp file (with content-fingerprint cache) -----
      final tmpDir = await getTemporaryDirectory();
      final encStat = await encFile.stat();
      final cacheKey =
          '${item.id}_${encStat.size}_${encStat.modified.millisecondsSinceEpoch}';
      // Sniff the magic first so the very first file we create already has
      // the correct extension. just_audio on Android refuses to play a `.bin`
      // file even if the bytes are a valid mp3 / m4a — this was the silent
      // failure behind "cover shows but nothing plays".
      final stagingBin = '${tmpDir.path}/oz_vault_audio_$cacheKey.bin';

      String resolvedPath;
      // Look for a pre-existing decrypted file with ANY known extension first.
      String? existing;
      for (final ext in const ['.mp3', '.m4a', '.wav', '.ogg', '.flac']) {
        final candidate = '${tmpDir.path}/oz_vault_audio_$cacheKey$ext';
        if (await File(candidate).exists() &&
            await File(candidate).length() > 0) {
          existing = candidate;
          break;
        }
      }

      if (existing != null) {
        resolvedPath = existing;
      } else {
        final result = await compute<Map<String, dynamic>, _AudioDecryptResult>(
          _audioDecryptIsolate,
          {
            'encPath': item.localPath!,
            'nonce': item.cipherNonce!,
            'keyBytes': keyBytes,
            'tmpPath': stagingBin,
          },
        );
        if (!mounted) return;
        if (result.path == null) {
          throw Exception(result.error ?? 'Failed to decrypt audio');
        }
        resolvedPath = result.path!;

        // Detect the real container and rename to the right extension.
        try {
          final raf = await File(resolvedPath).open();
          final head = await raf.read(12);
          await raf.close();
          final ext = _audioExtensionFromMagic(head);
          final finalPath = resolvedPath.replaceFirst('.bin', ext);
          if (resolvedPath != finalPath) {
            try {
              await File(resolvedPath).rename(finalPath);
              resolvedPath = finalPath;
            } catch (_) {
              await File(resolvedPath).copy(finalPath);
              try {
                await File(resolvedPath).delete();
              } catch (_) {}
              resolvedPath = finalPath;
            }
          }
        } catch (e) {
          debugPrint('[AudioPlayer] format sniff failed: $e');
        }
      }

      // Verify the final file is real and non-empty before handing to engine.
      final finalFile = File(resolvedPath);
      if (!await finalFile.exists() || await finalFile.length() == 0) {
        throw Exception('Decrypted audio file is empty');
      }

      // Hand to just_audio. Use AudioSource.uri with a file:// URI — this is
      // more reliable than AudioSource.file across just_audio versions.
      try {
        await _player.setAudioSource(
          AudioSource.uri(Uri.file(resolvedPath)),
          preload: true,
        );
      } catch (e) {
        debugPrint('[AudioPlayer] setAudioSource failed: $e');
        // Fall back to the older API just in case.
        await _player.setFilePath(resolvedPath);
      }

      if (!mounted) return;

      setState(() {
        _isLoading = false;
      });

      // Surface play() errors instead of swallowing them.
      try {
        await _player.play();
      } catch (e) {
        debugPrint('[AudioPlayer] play() failed: $e');
        if (mounted) {
          setState(() {
            _error = 'Audio engine refused to start: $e';
          });
        }
      }
    } catch (e, st) {
      debugPrint('[AudioPlayer] init error: $e\n$st');
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  void _handleBack() {
    // Fire and forget — never await heavyweight engine calls on the back
    // press path. Awaiting was making the back button feel sluggish when
    // the player was in a buffering/loading state.
    unawaited(_player.pause().catchError((_) {}));
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/library');
    }
  }

  void _togglePlay() {
    if (_playing) {
      unawaited(_player.pause().catchError((_) {}));
    } else {
      unawaited(_player.play().catchError((_) {}));
    }
  }

  Future<void> _seek(Duration pos) async {
    final clamped = pos < Duration.zero
        ? Duration.zero
        : pos > _duration
        ? _duration
        : pos;
    try {
      await _player.seek(clamped);
    } catch (_) {}
  }

  String _fmt(Duration d) {
    final h = d.inHours;
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _durSub?.cancel();
    _stateSub?.cancel();
    unawaited(_player.dispose());
    super.dispose();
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
        backgroundColor: const Color(0xFF0f1623),
        body: SafeArea(
          bottom: false,
          child: _buildBody(),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline,
                  color: Colors.redAccent, size: 56),
              const SizedBox(height: 16),
              const Text(
                'Unable to play audio',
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
      );
    }

    final coverUrl = _item?.coverUrl;

    // ----- LAYOUT FIX -----
    // Previously: Expanded(flex:5) wrapping AspectRatio(1) ate the entire
    // screen on tall phones, leaving the Expanded(flex:3) controls with
    // 0 height. That's why screenshot #1 shows only cover + title.
    // New layout: top bar, fixed/sized cover, then SCROLLABLE controls
    // that always render at the bottom regardless of screen height.
    return LayoutBuilder(
      builder: (context, constraints) {
        // Cap the cover so controls always fit.
        final isLandscape = constraints.maxWidth > constraints.maxHeight;
        final maxCover = constraints.maxHeight * (isLandscape ? 0.35 : 0.45);
        final coverSize = constraints.maxWidth < maxCover
            ? constraints.maxWidth - 48
            : maxCover;

        return Column(
          children: [
            // Top bar
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                  onPressed: _handleBack,
                ),
                Expanded(
                  child: Text(
                    _item?.title ?? '',
                    style: const TextStyle(
                        color: Colors.blueAccent,
                        fontSize: 18,
                        fontWeight: FontWeight.w700),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 48),
              ],
            ),
            // Cover (fixed size, won't squeeze controls)
            Padding(
              padding: EdgeInsets.symmetric(vertical: isLandscape ? 2 : 16, horizontal: 12),
              child: SizedBox(
                width: coverSize,
                height: coverSize,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF1a2332), Color(0xFF111827)],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.4),
                          blurRadius: 24,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (coverUrl != null && coverUrl.isNotEmpty)
                          _buildCover(coverUrl)
                        else
                          const Center(
                            child: Icon(Icons.music_note,
                                color: Colors.white24, size: 96),
                          ),
                        if (_isLoading || _buffering)
                          Container(
                            color: Colors.black38,
                            child: const Center(
                              child: CircularProgressIndicator(
                                  color: Color(0xFFe91e8c)),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // Controls — wrapped in Expanded so they always get the remaining
            // space, and SingleChildScrollView so they never overflow.
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(8, 8, 8, 8),
        child: Column(
        children: [
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 6),
                        overlayShape:
                        const RoundSliderOverlayShape(overlayRadius: 12),
                      ),
                      child: Slider(
                        value: _duration.inMilliseconds > 0
                            ? (_position.inMilliseconds /
                            _duration.inMilliseconds)
                            .clamp(0.0, 1.0)
                            : 0.0,
                        onChanged: _duration.inMilliseconds > 0 && !_isLoading
                            ? (v) {
                          _seek(Duration(
                            milliseconds:
                            (v * _duration.inMilliseconds).round(),
                          ));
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
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.replay_10,
                              color: Colors.white, size: 36),
                          onPressed: _isLoading
                              ? null
                              : () => _seek(
                              _position - const Duration(seconds: 10)),
                        ),
                        Container(
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFFe91e8c),
                          ),
                          child: IconButton(
                            iconSize: 48,
                            icon: Icon(
                              _playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: Colors.white,
                            ),
                            onPressed: _isLoading ? null : _togglePlay,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.forward_10,
                              color: Colors.white, size: 36),
                          onPressed: _isLoading
                              ? null
                              : () => _seek(
                              _position + const Duration(seconds: 10)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildCover(String coverUrl) {
    // If it's a local file path (offline cached cover), show via Image.file.
    if (!coverUrl.startsWith('http')) {
      final f = File(coverUrl);
      if (f.existsSync()) {
        return Image.file(
          f,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const Center(
            child:
            Icon(Icons.music_note, color: Colors.white24, size: 96),
          ),
        );
      }
      return const Center(
        child: Icon(Icons.music_note, color: Colors.white24, size: 96),
      );
    }
    return CachedNetworkImage(
      imageUrl: ImageService.getWorkingProxyUrl(coverUrl),
      fit: BoxFit.cover,
      httpHeaders: const {
        'User-Agent': 'OZ-Vault-App/1.0',
        'Accept': 'image/*',
      },
      placeholder: (_, __) => const Center(
        child: Icon(Icons.music_note, color: Colors.white24, size: 96),
      ),
      errorWidget: (_, __, ___) => const Center(
        child: Icon(Icons.music_note, color: Colors.white24, size: 96),
      ),
    );
  }
}