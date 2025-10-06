import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';
import '../data/services/video_player_service.dart';
import '../../downloads/data/services/download_manager.dart';
import '../../downloads/data/database/database.dart';
import '../../manifest/data/repository/manifest_repository.dart';
import '../../downloads/data/models/local_item.dart';

class VideoPlayerScreen extends ConsumerStatefulWidget {
  final String itemId;

  const VideoPlayerScreen({super.key, required this.itemId});

  @override
  ConsumerState<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends ConsumerState<VideoPlayerScreen> {
  VideoPlayerService? _videoPlayerService;
  LocalItem? _item;
  bool _showControls = true;

  @override
  void initState() {
    super.initState();
    _initializePlayer();
  }

  Future<void> _initializePlayer() async {
    try {
      // Get item from database
      final database = ref.read(appDatabaseProvider);
      final manifestRepository = ref.read(manifestRepositoryProvider);
      final downloadManager = DownloadManager(database, manifestRepository);
      
      final item = await manifestRepository.getItemById(widget.itemId);
      if (item == null) {
        throw Exception('Item not found');
      }

      setState(() {
        _item = item;
      });

      // Initialize video player
      _videoPlayerService = VideoPlayerService(downloadManager);
      await _videoPlayerService!.playItem(item);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading video: $e')),
        );
        context.pop();
      }
    }
  }

  @override
  void dispose() {
    _videoPlayerService?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_item == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: _showControls
          ? AppBar(
              backgroundColor: Colors.black54,
              title: Text(_item!.title),
              leading: IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () {
                  _videoPlayerService?.stop();
                  context.pop();
                },
              ),
            )
          : null,
      body: GestureDetector(
        onTap: () {
          setState(() {
            _showControls = !_showControls;
          });
        },
        child: Stack(
          children: [
            // Video player
            Center(
              child: _videoPlayerService?.controller != null
                  ? AspectRatio(
                      aspectRatio: _videoPlayerService!.controller!.value.aspectRatio,
                      child: VideoPlayer(_videoPlayerService!.controller!),
                    )
                  : const CircularProgressIndicator(),
            ),
            
            // Controls overlay
            if (_showControls)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black54,
                      ],
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Progress bar
                        StreamBuilder<Duration>(
                          stream: _videoPlayerService?.controller?.positionStream,
                          builder: (context, positionSnapshot) {
                            final position = positionSnapshot.data ?? Duration.zero;
                            
                            return StreamBuilder<Duration>(
                              stream: _videoPlayerService?.controller?.durationStream,
                              builder: (context, durationSnapshot) {
                                final duration = durationSnapshot.data ?? Duration.zero;
                                
                                return Column(
                                  children: [
                                    Slider(
                                      value: duration.inMilliseconds > 0
                                          ? position.inMilliseconds / duration.inMilliseconds
                                          : 0.0,
                                      onChanged: (value) {
                                        final newPosition = Duration(
                                          milliseconds: (value * duration.inMilliseconds).round(),
                                        );
                                        _videoPlayerService?.seek(newPosition);
                                      },
                                      activeColor: Colors.white,
                                      inactiveColor: Colors.white30,
                                    ),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          _formatDuration(position),
                                          style: const TextStyle(color: Colors.white),
                                        ),
                                        Text(
                                          _formatDuration(duration),
                                          style: const TextStyle(color: Colors.white),
                                        ),
                                      ],
                                    ),
                                  ],
                                );
                              },
                            );
                          },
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
                              onPressed: () {
                                final currentPosition = _videoPlayerService?.position ?? Duration.zero;
                                final newPosition = currentPosition - const Duration(seconds: 10);
                                _videoPlayerService?.seek(newPosition);
                              },
                            ),
                            StreamBuilder<bool>(
                              stream: _videoPlayerService?.controller?.playingStream,
                              builder: (context, snapshot) {
                                final isPlaying = snapshot.data ?? false;
                                
                                return IconButton(
                                  icon: Icon(isPlaying ? Icons.pause : Icons.play_arrow),
                                  iconSize: 48,
                                  color: Colors.white,
                                  onPressed: () {
                                    if (isPlaying) {
                                      _videoPlayerService?.pause();
                                    } else {
                                      _videoPlayerService?.resume();
                                    }
                                  },
                                );
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.forward_10),
                              iconSize: 32,
                              color: Colors.white,
                              onPressed: () {
                                final currentPosition = _videoPlayerService?.position ?? Duration.zero;
                                final newPosition = currentPosition + const Duration(seconds: 10);
                                _videoPlayerService?.seek(newPosition);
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
        ),
      ),
    );
  }

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
}
