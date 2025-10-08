import 'dart:io';
import 'dart:typed_data';
import 'package:video_player/video_player.dart';
import '../../../downloads/data/models/local_item.dart';
import '../../../downloads/data/services/download_manager.dart';
import '../../../../core/logging/logger.dart';

class VideoPlayerService {
  final DownloadManager _downloadManager;
  VideoPlayerController? _controller;
  LocalItem? _currentItem;
  File? _tempFile;
  
  VideoPlayerService(DownloadManager downloadManager)
      : _downloadManager = downloadManager;
  
  Future<void> playItem(LocalItem item) async {
    try {
      Logger.info('Playing video item: ${item.title}');
      
      // Stop current playback
      await stop();
      
      _currentItem = item;
      
      if (item.status == ItemStatus.downloaded) {
        // Play from local encrypted file
        await _playFromLocalFile(item);
      // TODO: Fix undefined streamUrl getter
      // } else if (item.streamUrl != null) {
        // TODO: Fix stream playback
        // Stream from URL
        // await _playFromStream(item);
        throw UnimplementedError('Stream playback not implemented');
      } else {
        throw VideoPlayerException('No playable source available for item');
      }
    } catch (e) {
      Logger.error('Error playing video item: ${item.title}', e);
      rethrow;
    }
  }
  
  Future<void> _playFromLocalFile(LocalItem item) async {
    try {
      // Decrypt item to temp file
      final decryptedData = await _downloadManager.decryptItem(item.id);
      
      // Create temp file
      final tempDir = await Directory.systemTemp.createTemp('oz_vault_video_');
      _tempFile = File('${tempDir.path}/${item.id}.tmp');
      await _tempFile!.writeAsBytes(decryptedData);
      
      // Create video controller
      _controller = VideoPlayerController.file(_tempFile!);
      await _controller!.initialize();
      await _controller!.play();
      
      Logger.info('Playing video from local file: ${item.title}');
    } catch (e) {
      Logger.error('Error playing from local file', e);
      rethrow;
    }
  }
  
  Future<void> _playFromStream(LocalItem item) async {
    try {
      // TODO: Fix undefined streamUrl getter
      // Create video controller for stream
      // _controller = VideoPlayerController.networkUrl(Uri.parse(item.streamUrl!));
      // await _controller!.initialize();
      // await _controller!.play();
      // Logger.info('Playing video from stream: ${item.title}');
      throw UnimplementedError('Stream playback not implemented');
    } catch (e) {
      Logger.error('Error playing from stream', e);
      rethrow;
    }
  }
  
  Future<void> pause() async {
    try {
      if (_controller != null && _controller!.value.isInitialized) {
        await _controller!.pause();
        Logger.info('Video playback paused');
      }
    } catch (e) {
      Logger.error('Error pausing video', e);
    }
  }
  
  Future<void> resume() async {
    try {
      if (_controller != null && _controller!.value.isInitialized) {
        await _controller!.play();
        Logger.info('Video playback resumed');
      }
    } catch (e) {
      Logger.error('Error resuming video', e);
    }
  }
  
  Future<void> stop() async {
    try {
      if (_controller != null) {
        await _controller!.dispose();
        _controller = null;
      }
      await _cleanupTempFile();
      _currentItem = null;
      Logger.info('Video playback stopped');
    } catch (e) {
      Logger.error('Error stopping video', e);
    }
  }
  
  Future<void> seek(Duration position) async {
    try {
      if (_controller != null && _controller!.value.isInitialized) {
        await _controller!.seekTo(position);
      }
    } catch (e) {
      Logger.error('Error seeking video', e);
    }
  }
  
  Future<void> _cleanupTempFile() async {
    try {
      if (_tempFile != null && await _tempFile!.exists()) {
        await _tempFile!.delete();
        _tempFile = null;
        Logger.info('Cleaned up temp video file');
      }
    } catch (e) {
      Logger.error('Error cleaning up temp file', e);
    }
  }
  
  // Getters for UI
  VideoPlayerController? get controller => _controller;
  LocalItem? get currentItem => _currentItem;
  
  bool get isInitialized => _controller?.value.isInitialized ?? false;
  bool get isPlaying => _controller?.value.isPlaying ?? false;
  Duration get position => _controller?.value.position ?? Duration.zero;
  Duration get duration => _controller?.value.duration ?? Duration.zero;
  
  Future<void> dispose() async {
    try {
      await stop();
      Logger.info('Video player disposed');
    } catch (e) {
      Logger.error('Error disposing video player', e);
    }
  }
}

class VideoPlayerException implements Exception {
  final String message;
  
  const VideoPlayerException(this.message);
  
  @override
  String toString() => 'VideoPlayerException: $message';
}
