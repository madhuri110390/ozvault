import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'features/viewers/ui/pdf_viewer_screen.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/ui/login_screen.dart';
import 'features/home/ui/home_screen.dart';
import 'features/manifest/ui/library_screen.dart';
import 'features/auth/ui/settings_screen.dart';
import 'features/auth/ui/account_screen.dart';
import 'features/auth/ui/storage_screen.dart';
import 'features/auth/domain/auth_notifier.dart';
import 'features/viewers/ui/image_viewer_screen.dart';
import 'features/downloads/data/services/download_manager.dart';
import 'features/downloads/data/models/local_item.dart';
import 'features/manifest/domain/manifest_notifier.dart';
import 'features/downloads/domain/downloads_notifier.dart';
import 'core/logging/logger.dart';
import 'features/playlists/ui/playlist_screen.dart';
import 'features/playlists/ui/player_screen.dart';
import 'features/playlists/domain/playlist_notifier.dart';

final goRouterProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authStateProvider);

  return GoRouter(
    initialLocation: '/home',
    redirect: (context, state) {
      return authState.when(
        initial: () => '/loading',
        loading: () => '/loading',
        authenticated: (_) {
          if (state.uri.path == '/login' || state.uri.path == '/loading') {
            return '/home';
          }
          return null;
        },
        unauthenticated: () {
          if (state.uri.path != '/login') {
            return '/login';
          }
          return null;
        },
        error: (_) {
          if (state.uri.path != '/login') {
            return '/login';
          }
          return null;
        },
      );
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/home',
        builder: (context, state) => const HomeScreen(),
      ),
      GoRoute(
        path: '/loading',
        builder: (context, state) => const _LoadingScreen(),
      ),
      GoRoute(
        path: '/library',
        builder: (context, state) => const LibraryScreen(),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/account',
        builder: (context, state) => const AccountScreen(),
      ),
      GoRoute(
        path: '/storage',
        builder: (context, state) => const StorageScreen(),
      ),
      GoRoute(
        path: '/audio-player/:itemId',
        name: 'audio-player',
        builder: (context, state) {
          final itemId = state.pathParameters['itemId']!;
          final title = state.uri.queryParameters['title'] ?? 'Audio';
          return _SimplePlayerScreen(
              title: title, itemId: itemId, isVideo: false);
        },
      ),
      GoRoute(
        path: '/video-player/:itemId',
        name: 'video-player',
        builder: (context, state) {
          final itemId = state.pathParameters['itemId']!;
          final title = state.uri.queryParameters['title'] ?? 'Video';
          return _SimplePlayerScreen(
              title: title, itemId: itemId, isVideo: true);
        },
      ),
      GoRoute(
        path: '/pdf-viewer/:itemId',
        name: 'pdf-viewer',
        builder: (context, state) {
          final itemId = state.pathParameters['itemId']!;
          final url = state.uri.queryParameters['url'];
          final title = state.uri.queryParameters['title'];
          return PdfViewerScreen(
              itemId: itemId, pdfUrl: url, displayTitle: title);
        },
      ),
      GoRoute(
        path: '/image-viewer/:itemId',
        name: 'image-viewer',
        builder: (context, state) {
          final itemId = state.pathParameters['itemId']!;
          final url = state.uri.queryParameters['url'];
          final title = state.uri.queryParameters['title'];
          return ImageViewerScreen(
              itemId: itemId, imageUrl: url, displayTitle: title);
        },
      ),
      GoRoute(
        path: '/playlists',
        name: 'playlists',
        builder: (context, state) => const PlaylistScreen(),
      ),
      GoRoute(
        path: '/playlists/:id',
        name: 'playlist-detail',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['id']!);
          return Consumer(
            builder: (context, ref, _) {
              final playlist = ref.watch(playlistByIdProvider(id));
              if (playlist == null) {
                return const Scaffold(
                  backgroundColor: Color(0xFF0f1623),
                  body: Center(child: CircularProgressIndicator()),
                );
              }
              return PlayerScreen(playlist: playlist);
            },
          );
        },
      ),
    ],
  );
});

class OZVaultApp extends ConsumerWidget {
  const OZVaultApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(goRouterProvider);

    return MaterialApp.router(
      title: 'OZ Vault',
      theme: AppTheme.darkTheme,
      routerConfig: router,
      debugShowCheckedModeBanner: false,
    );
  }
}

class _SimplePlayerScreen extends ConsumerStatefulWidget {
  final String title;
  final String itemId;
  final bool isVideo;

  const _SimplePlayerScreen({
    required this.title,
    required this.itemId,
    required this.isVideo,
  });

  @override
  ConsumerState<_SimplePlayerScreen> createState() =>
      _SimplePlayerScreenState();
}

class _SimplePlayerScreenState extends ConsumerState<_SimplePlayerScreen> {
  VideoPlayerController? _videoController;
  Player? _mediaKitPlayer;
  VideoController? _mediaKitVideoController;
  bool _isInitialized = false;
  bool _hasError = false;
  String? _errorMessage;
  // ignore: prefer_final_fields
  bool _isWindows = Platform.isWindows;
  File? _tempFile;
  bool _isCheckingLocal = true;
  String? _dbCoverPath;

  @override
  void initState() {
    super.initState();
    _initializePlayer();
  }

  @override
  void dispose() {
    _disposePlayers();
    _cleanupTempFile();
    super.dispose();
  }

  void _disposePlayers() {
    try {
      _videoController?.pause();
      _videoController?.dispose();
      _videoController = null;
    } catch (_) {}
    try {
      _mediaKitPlayer?.pause();
      _mediaKitPlayer?.dispose();
      _mediaKitPlayer = null;
      _mediaKitVideoController = null;
    } catch (_) {}
  }

  void _cleanupTempFile() {
    try {
      final f = _tempFile;
      if (f != null) {
        final parent = f.parent;
        if (f.existsSync()) f.deleteSync();
        if (parent.existsSync()) parent.deleteSync(recursive: true);
      }
    } catch (_) {}
  }

  String _extensionForCurrentItem() {
    return widget.isVideo ? 'mp4' : 'mp3';
  }

  Future<void> _onBackPressed() async {
    try {
      await _videoController?.pause();
    } catch (_) {}
    try {
      await _mediaKitPlayer?.pause();
    } catch (_) {}
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/library');
    }
  }

  Future<void> _initializePlayer() async {
    try {
      setState(() {
        _isCheckingLocal = true;
        _hasError = false;
        _errorMessage = null;
      });

      final itemsDao = ref.read(itemsDaoProvider);
      final localItem = await itemsDao.getItemById(widget.itemId);

      if (localItem != null && mounted) {
        setState(() => _dbCoverPath = localItem.coverUrl);
      }

      if (localItem == null ||
          localItem.status != ItemStatus.downloaded.name) {
        throw Exception(
            'Item not downloaded. Please download the item first to play it.');
      }

      if (localItem.localPath == null || localItem.cipherNonce == null) {
        throw Exception(
            'Download incomplete. The file encryption data is missing. Please download again.');
      }

      final encryptedFile = File(localItem.localPath!);
      if (!await encryptedFile.exists()) {
        throw Exception('Downloaded file not found. Please download again.');
      }

      Logger.info(
          'Item ${widget.itemId} is downloaded, using local file: ${localItem.localPath}');

      final manifestRepository = ref.read(manifestRepositoryProvider);
      final downloadManager = DownloadManager(itemsDao, manifestRepository);
      final decryptedData = await downloadManager.decryptItem(widget.itemId);

      final tempDir = await Directory.systemTemp.createTemp(
          widget.isVideo ? 'oz_vault_video_' : 'oz_vault_audio_');
      final ext = _extensionForCurrentItem();
      _tempFile = File('${tempDir.path}/${widget.itemId}.$ext');
      await _tempFile!.writeAsBytes(decryptedData, flush: true);

      final source = _tempFile!.path;
      Logger.info('Playing from local file: $source');

      if (_isWindows) {
        // Use media_kit for Windows (both video and audio)
        _mediaKitPlayer = Player();
        if (widget.isVideo) {
          _mediaKitVideoController = VideoController(_mediaKitPlayer!);
        }

        await _mediaKitPlayer!.open(Media(source));
        await _mediaKitPlayer!.play();

        if (mounted) {
          setState(() {
            _isInitialized = true;
            _isCheckingLocal = false;
          });
        }
      } else {
        // Use video_player for non-Windows platforms
        _videoController = VideoPlayerController.file(_tempFile!);

        try {
          await _videoController!.initialize();
        } catch (initErr) {
          try {
            await _videoController!.dispose();
          } catch (_) {}
          _videoController = null;
          throw Exception(
            'Unable to play this ${widget.isVideo ? 'video' : 'audio'}. '
                'The file may be in an unsupported format. ($initErr)',
          );
        }

        if (!mounted) return;
        setState(() {
          _isInitialized = true;
          _isCheckingLocal = false;
        });

        try {
          await _videoController!.setLooping(false);
          await _videoController!.play();
        } catch (_) {
          // Playback start failure is non-fatal; user can tap play manually.
        }
      }
    } catch (e) {
      if (mounted) {
        String errorMsg = e.toString();

        if (errorMsg.contains('SecretBoxAuthenticationError') ||
            errorMsg.contains('MAC') ||
            errorMsg.contains('decryption failed')) {
          errorMsg =
          'File decryption failed. The downloaded file may be corrupted or in an old format. Please delete and re-download this item.';
        } else if (errorMsg.contains('not downloaded')) {
          errorMsg =
          'Item not downloaded. Please download the item first to play it.';
        } else if (errorMsg.contains('not found')) {
          errorMsg =
          'Downloaded file not found. Please re-download this item.';
        } else if (errorMsg.contains('encryption data')) {
          errorMsg =
          'Download incomplete. The file encryption data is missing. Please re-download this item.';
        }

        setState(() {
          _hasError = true;
          _errorMessage = errorMsg;
          _isCheckingLocal = false;
        });
      }
    }
  }

  /// Returns true when a player is ready to render controls.
  bool get _playerReady {
    if (!_isInitialized) return false;
    if (_isWindows) return _mediaKitPlayer != null;
    return _videoController != null;
  }

  @override
  Widget build(BuildContext context) {
    // FIX: replaced deprecated WillPopScope with PopScope (Flutter 3.12+).
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop) await _onBackPressed();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: MediaQuery.of(context).orientation == Orientation.landscape &&
            widget.isVideo
            ? null
            : AppBar(
          backgroundColor: Colors.black54,
          title: Text(widget.title),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: _onBackPressed,
          ),
        ),
        body: OrientationBuilder(
          builder: (context, orientation) {
            final isLandscape = orientation == Orientation.landscape;

            return Column(
              children: [
                // VIDEO / AUDIO AREA
                Flexible(
                  flex: isLandscape ? 5 : 2,
                  child: Container(
                    width: double.infinity,
                    color: Colors.black,
                    child: _buildVideoContent(),
                  ),
                ),

                // FIX: show controls for VIDEO only (audio controls are already
                // embedded inside _buildVideoContent via _buildAudioUI).
                // FIX: removed the `!widget.isVideo` branch that made the
                // Windows-video condition always evaluate to false.
                if (widget.isVideo && _playerReady)
                  Container(
                    height: 75,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.black54, Colors.black],
                      ),
                    ),
                    child: _isWindows && _mediaKitPlayer != null
                        ? _buildMediaKitVideoControls()
                        : _buildVideoPlayerControls(),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildVideoContent() {
    // ── AUDIO UI ────────────────────────────────────────────────────────────
    if (!widget.isVideo) {
      return _buildAudioUI();
    }

    // ── ERROR ────────────────────────────────────────────────────────────────
    if (_hasError) {
      final isNotDownloaded =
          _errorMessage?.contains('not downloaded') ?? false;

      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isNotDownloaded
                    ? Icons.download_outlined
                    : Icons.error_outline,
                size: 120,
                color: isNotDownloaded ? Colors.orange : Colors.red,
              ),
              const SizedBox(height: 20),
              Text(
                isNotDownloaded
                    ? 'Item Not Downloaded'
                    : 'Error Loading Video',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                isNotDownloaded
                    ? 'Please download this item from the library before playing it.'
                    : (_errorMessage ?? 'Unknown error'),
                style:
                const TextStyle(color: Colors.white70, fontSize: 16),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    // ── LOADING ──────────────────────────────────────────────────────────────
    if (!_isInitialized || _isCheckingLocal) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }

    // ── WINDOWS VIDEO (media_kit) ────────────────────────────────────────────
    if (_isWindows && _mediaKitVideoController != null) {
      return Video(
        controller: _mediaKitVideoController!,
        width: double.infinity,
        height: double.infinity,
        fill: Colors.black,
      );
    }

    // ── NON-WINDOWS VIDEO (video_player) ─────────────────────────────────────
    if (_videoController != null) {
      if (!_videoController!.value.isInitialized) {
        return const Center(child: CircularProgressIndicator());
      }

      return SizedBox.expand(
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: _videoController!.value.size.width,
            height: _videoController!.value.size.height,
            child: VideoPlayer(_videoController!),
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  // ── AUDIO UI ──────────────────────────────────────────────────────────────
  // FIX: extracted into its own method so the error/loading state is handled
  // BEFORE trying to build controls, avoiding null-controller crashes.
  Widget _buildAudioUI() {
    final params = GoRouterState.of(context).uri.queryParameters;
    final localCoverParam = params['localCover'];
    final coverFromQuery = params['cover'];

    String? localPath;
    String? networkUrl;

    if (localCoverParam != null && localCoverParam.isNotEmpty) {
      final file = File(localCoverParam);
      if (file.existsSync()) localPath = localCoverParam;
    }

    if (localPath == null &&
        _dbCoverPath != null &&
        _dbCoverPath!.isNotEmpty) {
      if (!_dbCoverPath!.startsWith('http')) {
        final file = File(_dbCoverPath!);
        if (file.existsSync()) localPath = _dbCoverPath;
      } else {
        networkUrl = _dbCoverPath;
      }
    }

    if (localPath == null &&
        networkUrl == null &&
        coverFromQuery != null &&
        coverFromQuery.isNotEmpty) {
      networkUrl = coverFromQuery;
    }

    final screen = MediaQuery.of(context).size;
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;

    final coverSize = isLandscape
        ? (screen.height * 0.42).clamp(140.0, 220.0)
        : (screen.width * 0.65).clamp(180.0, 320.0);

    Widget coverPlaceholder() => Container(
      width: coverSize,
      height: coverSize,
      decoration: BoxDecoration(
        color: Colors.grey.shade900,
        borderRadius: BorderRadius.circular(24),
      ),
      child: const Icon(Icons.music_note, color: Colors.white, size: 80),
    );

    Widget coverWidget;
    if (localPath != null) {
      coverWidget = Image.file(
        File(localPath),
        width: coverSize,
        height: coverSize,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => coverPlaceholder(),
      );
    } else if (networkUrl != null) {
      coverWidget = CachedNetworkImage(
        cacheKey: networkUrl,
        imageUrl: networkUrl,
        width: coverSize,
        height: coverSize,
        fit: BoxFit.cover,
        placeholder: (_, __) => coverPlaceholder(),
        errorWidget: (_, __, ___) => coverPlaceholder(),
      );
    } else {
      coverWidget = coverPlaceholder();
    }

    // FIX: show error/loading states inside audio UI so we never call
    // control-builders when the controller is null.
    Widget controlsWidget;
    if (_hasError) {
      final isNotDownloaded =
          _errorMessage?.contains('not downloaded') ?? false;
      controlsWidget = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isNotDownloaded ? Icons.download_outlined : Icons.error_outline,
            size: 64,
            color: isNotDownloaded ? Colors.orange : Colors.red,
          ),
          const SizedBox(height: 12),
          Text(
            isNotDownloaded
                ? 'Item Not Downloaded'
                : 'Error Loading Audio',
            style: const TextStyle(
                color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              isNotDownloaded
                  ? 'Please download this item from the library before playing it.'
                  : (_errorMessage ?? 'Unknown error'),
              style: const TextStyle(color: Colors.white70, fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      );
    } else if (!_isInitialized || _isCheckingLocal) {
      controlsWidget = const CircularProgressIndicator(color: Colors.white);
    } else if (_isWindows && _mediaKitPlayer != null) {
      controlsWidget = _buildMediaKitAudioControls();
    } else if (_videoController != null) {
      controlsWidget = _buildVideoPlayerControls();
    } else {
      controlsWidget = const SizedBox.shrink();
    }

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Padding(
                padding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: isLandscape
                    ? Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: SizedBox(
                        width: coverSize,
                        height: coverSize,
                        child: coverWidget,
                      ),
                    ),
                    const SizedBox(width: 24),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Text(
                            widget.title,
                            textAlign: TextAlign.center,
                            softWrap: true,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 20),
                          controlsWidget,
                        ],
                      ),
                    ),
                  ],
                )
                    : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: SizedBox(
                        width: coverSize,
                        height: coverSize,
                        child: coverWidget,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      widget.title,
                      textAlign: TextAlign.center,
                      softWrap: true,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 20),
                    controlsWidget,
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ── VIDEO PLAYER CONTROLS (video_player package, non-Windows) ────────────
  Widget _buildVideoPlayerControls() {
    // Guard: controller must be non-null and initialised before building.
    if (_videoController == null || !_videoController!.value.isInitialized) {
      return const SizedBox.shrink();
    }

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Time row
            Padding(
              padding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 0),
              child: ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: _videoController!,
                builder: (context, value, child) {
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _formatDuration(value.position),
                        style: const TextStyle(
                            color: Colors.white, fontSize: 12),
                      ),
                      Text(
                        _formatDuration(value.duration),
                        style: const TextStyle(
                            color: Colors.white, fontSize: 12),
                      ),
                    ],
                  );
                },
              ),
            ),

            // Seek slider
            ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: _videoController!,
              builder: (context, value, child) {
                final position = value.position;
                final duration = value.duration;
                return Slider(
                  value: duration.inMilliseconds > 0
                      ? position.inMilliseconds / duration.inMilliseconds
                      : 0.0,
                  onChanged: (v) {
                    _videoController!.seekTo(Duration(
                      milliseconds:
                      (v * duration.inMilliseconds).round(),
                    ));
                  },
                  activeColor: Colors.white,
                  inactiveColor: Colors.white30,
                );
              },
            ),

            // Buttons
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  icon: const Icon(Icons.replay_10),
                  color: Colors.white,
                  iconSize: 26,
                  onPressed: () {
                    final current = _videoController!.value.position;
                    final newPos = current - const Duration(seconds: 10);
                    _videoController!.seekTo(
                        newPos.isNegative ? Duration.zero : newPos);
                  },
                ),
                ValueListenableBuilder<VideoPlayerValue>(
                  valueListenable: _videoController!,
                  builder: (context, value, child) {
                    return IconButton(
                      icon: Icon(
                          value.isPlaying ? Icons.pause : Icons.play_arrow),
                      color: Colors.white,
                      iconSize: 38,
                      onPressed: () {
                        value.isPlaying
                            ? _videoController!.pause()
                            : _videoController!.play();
                      },
                    );
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.forward_10),
                  color: Colors.white,
                  iconSize: 26,
                  onPressed: () {
                    final current = _videoController!.value.position;
                    final duration = _videoController!.value.duration;
                    final newPos = current + const Duration(seconds: 10);
                    _videoController!
                        .seekTo(newPos > duration ? duration : newPos);
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ── MEDIA KIT VIDEO CONTROLS (Windows video) ─────────────────────────────
  // FIX: separated from the audio controls so video can use this standalone
  // in the bottom bar while audio embeds _buildMediaKitAudioControls() inline.
  Widget _buildMediaKitVideoControls() {
    if (_mediaKitPlayer == null) return const SizedBox.shrink();
    return _buildMediaKitAudioControls(); // same layout, reused
  }

  // ── MEDIA KIT AUDIO CONTROLS (Windows audio + Windows video bottom bar) ──
  Widget _buildMediaKitAudioControls() {
    if (_mediaKitPlayer == null) return const SizedBox.shrink();

    return StreamBuilder<Duration>(
      stream: _mediaKitPlayer!.stream.position,
      builder: (context, positionSnapshot) {
        return StreamBuilder<Duration>(
          stream: _mediaKitPlayer!.stream.duration,
          builder: (context, durationSnapshot) {
            return StreamBuilder<bool>(
              stream: _mediaKitPlayer!.stream.playing,
              builder: (context, playingSnapshot) {
                final position =
                    positionSnapshot.data ?? Duration.zero;
                final duration =
                    durationSnapshot.data ?? Duration.zero;
                final isPlaying = playingSnapshot.data ?? false;

                return SingleChildScrollView(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Seek slider
                      Slider(
                        value: duration.inMilliseconds > 0
                            ? position.inMilliseconds /
                            duration.inMilliseconds
                            : 0.0,
                        onChanged: (v) {
                          _mediaKitPlayer!.seek(Duration(
                            milliseconds:
                            (v * duration.inMilliseconds).round(),
                          ));
                        },
                        activeColor: Colors.white,
                        inactiveColor: Colors.white30,
                      ),

                      // Time display
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8.0, vertical: 4.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _formatDuration(position),
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 14),
                            ),
                            Text(
                              _formatDuration(duration),
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 14),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Control buttons
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.replay_10),
                            iconSize: 32,
                            color: Colors.white,
                            padding: const EdgeInsets.all(8.0),
                            constraints: const BoxConstraints(),
                            onPressed: () {
                              final newPos = position -
                                  const Duration(seconds: 10);
                              _mediaKitPlayer!.seek(newPos.isNegative
                                  ? Duration.zero
                                  : newPos);
                            },
                          ),
                          IconButton(
                            icon: Icon(isPlaying
                                ? Icons.pause
                                : Icons.play_arrow),
                            iconSize: 48,
                            color: Colors.white,
                            padding: const EdgeInsets.all(8.0),
                            constraints: const BoxConstraints(),
                            onPressed: () {
                              isPlaying
                                  ? _mediaKitPlayer!.pause()
                                  : _mediaKitPlayer!.play();
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.forward_10),
                            iconSize: 32,
                            color: Colors.white,
                            padding: const EdgeInsets.all(8.0),
                            constraints: const BoxConstraints(),
                            onPressed: () {
                              final newPos = position +
                                  const Duration(seconds: 10);
                              _mediaKitPlayer!.seek(
                                  newPos > duration ? duration : newPos);
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.darkGradient.colors.first,
      body: Container(
        decoration: const BoxDecoration(
          gradient: AppTheme.darkGradient,
        ),
        child: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(
                color: AppTheme.accentPink,
                strokeWidth: 3,
              ),
              SizedBox(height: 20),
              Text(
                'Loading...',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}