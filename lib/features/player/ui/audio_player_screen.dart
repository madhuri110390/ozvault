import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../data/services/audio_player_service.dart';
import '../../downloads/data/services/download_manager.dart';
import '../../downloads/data/database/database.dart';
import '../../manifest/data/repository/manifest_repository.dart';
import '../../downloads/data/models/local_item.dart';

class AudioPlayerScreen extends ConsumerStatefulWidget {
  final String itemId;

  const AudioPlayerScreen({super.key, required this.itemId});

  @override
  ConsumerState<AudioPlayerScreen> createState() => _AudioPlayerScreenState();
}

class _AudioPlayerScreenState extends ConsumerState<AudioPlayerScreen> {
  AudioPlayerService? _audioPlayerService;
  LocalItem? _item;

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

      // Initialize audio player
      _audioPlayerService = AudioPlayerService(downloadManager);
      await _audioPlayerService!.playItem(item);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading audio: $e')),
        );
        context.pop();
      }
    }
  }

  @override
  void dispose() {
    _audioPlayerService?.dispose();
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
      appBar: AppBar(
        title: Text(_item!.title),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            _audioPlayerService?.stop();
            context.pop();
          },
        ),
      ),
      body: Column(
        children: [
          // Album art placeholder
          Expanded(
            flex: 3,
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(
                Icons.music_note,
                size: 120,
                color: Theme.of(context).colorScheme.onPrimaryContainer,
              ),
            ),
          ),
          
          // Track info
          Expanded(
            flex: 2,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Text(
                    _item!.title,
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  if (_item!.artist != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _item!.artist!,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 32),
                  
                  // Progress bar
                  StreamBuilder<Duration>(
                    stream: _audioPlayerService?.positionStream,
                    builder: (context, positionSnapshot) {
                      final position = positionSnapshot.data ?? Duration.zero;
                      
                      return StreamBuilder<Duration?>(
                        stream: _audioPlayerService?.durationStream,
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
                                  _audioPlayerService?.seek(newPosition);
                                },
                              ),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(_formatDuration(position)),
                                  Text(_formatDuration(duration)),
                                ],
                              ),
                            ],
                          );
                        },
                      );
                    },
                  ),
                  
                  const SizedBox(height: 32),
                  
                  // Control buttons
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.replay_10),
                        iconSize: 32,
                        onPressed: () {
                          final currentPosition = _audioPlayerService?.position ?? Duration.zero;
                          final newPosition = currentPosition - const Duration(seconds: 10);
                          _audioPlayerService?.seek(newPosition);
                        },
                      ),
                      StreamBuilder<bool>(
                        stream: _audioPlayerService?.playingStream,
                        builder: (context, snapshot) {
                          final isPlaying = snapshot.data ?? false;
                          
                          return IconButton(
                            icon: Icon(isPlaying ? Icons.pause : Icons.play_arrow),
                            iconSize: 48,
                            onPressed: () {
                              if (isPlaying) {
                                _audioPlayerService?.pause();
                              } else {
                                _audioPlayerService?.resume();
                              }
                            },
                          );
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.forward_10),
                        iconSize: 32,
                        onPressed: () {
                          final currentPosition = _audioPlayerService?.position ?? Duration.zero;
                          final newPosition = currentPosition + const Duration(seconds: 10);
                          _audioPlayerService?.seek(newPosition);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
}
