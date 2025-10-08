import 'dart:io';
import 'dart:typed_data';
import 'package:just_audio/just_audio.dart';
import 'package:audio_session/audio_session.dart';
import '../../../downloads/data/models/local_item.dart';
import '../../../downloads/data/services/download_manager.dart';
import '../../../../core/logging/logger.dart';

class AudioPlayerService {
  final AudioPlayer _audioPlayer;
  final DownloadManager _downloadManager;
  LocalItem? _currentItem;
  File? _tempFile;
  
  AudioPlayerService(DownloadManager downloadManager)
      : _audioPlayer = AudioPlayer(),
        _downloadManager = downloadManager;
  
  Future<void> playItem(LocalItem item) async {
    try {
      Logger.info('Playing audio item: ${item.title}');
      
      // Stop current playback
      await stop();
      
      _currentItem = item;
      
      // Configure audio session
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
      
      if (item.status == ItemStatus.downloaded) {
        // Play from local encrypted file
        await _playFromLocalFile(item);
      // TODO: Fix undefined streamUrl getter
      // } else if (item.streamUrl != null) {
      //   // Stream from URL
      //   await _playFromStream(item);
      } else {
        throw AudioPlayerException('No playable source available for item');
      }
    } catch (e) {
      Logger.error('Error playing audio item: ${item.title}', e);
      rethrow;
    }
  }
  
  Future<void> _playFromLocalFile(LocalItem item) async {
    try {
      // Decrypt item to temp file
      final decryptedData = await _downloadManager.decryptItem(item.id);
      
      // Create temp file
      final tempDir = await Directory.systemTemp.createTemp('oz_vault_audio_');
      _tempFile = File('${tempDir.path}/${item.id}.tmp');
      await _tempFile!.writeAsBytes(decryptedData);
      
      // Play from temp file
      await _audioPlayer.setFilePath(_tempFile!.path);
      await _audioPlayer.play();
      
      Logger.info('Playing audio from local file: ${item.title}');
    } catch (e) {
      Logger.error('Error playing from local file', e);
      rethrow;
    }
  }
  
  Future<void> _playFromStream(LocalItem item) async {
    try {
      // TODO: Fix undefined streamUrl getter
      // Play from stream URL
      // await _audioPlayer.setUrl(item.streamUrl!);
      // await _audioPlayer.play();
      // Logger.info('Playing audio from stream: ${item.title}');
      throw UnimplementedError('Stream playback not implemented');
    } catch (e) {
      Logger.error('Error playing from stream', e);
      rethrow;
    }
  }
  
  Future<void> pause() async {
    try {
      await _audioPlayer.pause();
      Logger.info('Audio playback paused');
    } catch (e) {
      Logger.error('Error pausing audio', e);
    }
  }
  
  Future<void> resume() async {
    try {
      await _audioPlayer.play();
      Logger.info('Audio playback resumed');
    } catch (e) {
      Logger.error('Error resuming audio', e);
    }
  }
  
  Future<void> stop() async {
    try {
      await _audioPlayer.stop();
      await _cleanupTempFile();
      _currentItem = null;
      Logger.info('Audio playback stopped');
    } catch (e) {
      Logger.error('Error stopping audio', e);
    }
  }
  
  Future<void> seek(Duration position) async {
    try {
      await _audioPlayer.seek(position);
    } catch (e) {
      Logger.error('Error seeking audio', e);
    }
  }
  
  Future<void> _cleanupTempFile() async {
    try {
      if (_tempFile != null && await _tempFile!.exists()) {
        await _tempFile!.delete();
        _tempFile = null;
        Logger.info('Cleaned up temp audio file');
      }
    } catch (e) {
      Logger.error('Error cleaning up temp file', e);
    }
  }
  
  // Getters for UI
  Stream<Duration> get positionStream => _audioPlayer.positionStream;
  Stream<Duration?> get durationStream => _audioPlayer.durationStream;
  Stream<PlayerState> get playerStateStream => _audioPlayer.playerStateStream;
  Stream<bool> get playingStream => _audioPlayer.playingStream;
  
  Duration get position => _audioPlayer.position;
  Duration? get duration => _audioPlayer.duration;
  PlayerState get playerState => _audioPlayer.playerState;
  bool get playing => _audioPlayer.playing;
  
  LocalItem? get currentItem => _currentItem;
  
  Future<void> dispose() async {
    try {
      await stop();
      await _audioPlayer.dispose();
      Logger.info('Audio player disposed');
    } catch (e) {
      Logger.error('Error disposing audio player', e);
    }
  }
}

class AudioPlayerException implements Exception {
  final String message;
  
  const AudioPlayerException(this.message);
  
  @override
  String toString() => 'AudioPlayerException: $message';
}
