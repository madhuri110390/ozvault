import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../../downloads/data/models/local_item.dart';
import '../../../downloads/data/services/download_manager.dart';
import '../../../../core/logging/logger.dart';

class ImageViewerService {
  final DownloadManager _downloadManager;
  
  ImageViewerService(DownloadManager downloadManager)
      : _downloadManager = downloadManager;
  
  Future<Uint8List> getImageData(LocalItem item) async {
    try {
      Logger.info('Loading image data for item: ${item.title}');
      
      if (item.status == ItemStatus.downloaded) {
        // Decrypt local file
        return await _downloadManager.decryptItem(item.id);
      // TODO: Fix undefined streamUrl getter
      // } else if (item.streamUrl != null) {
        // For now, we can't stream images directly
        // In a real implementation, you might want to download and cache
        throw ImageViewerException('Image not downloaded. Please download first.');
      } else {
        throw ImageViewerException('No image source available');
      }
    } catch (e) {
      Logger.error('Error loading image data for item: ${item.title}', e);
      rethrow;
    }
  }
  
  Future<ImageProvider> getImageProvider(LocalItem item) async {
    try {
      final imageData = await getImageData(item);
      return MemoryImage(imageData);
    } catch (e) {
      Logger.error('Error creating image provider for item: ${item.title}', e);
      rethrow;
    }
  }
  
  // Create a temporary file for the image (for photo_view)
  Future<File> createTempImageFile(LocalItem item) async {
    try {
      final imageData = await getImageData(item);
      
      // Create temp directory
      final tempDir = await Directory.systemTemp.createTemp('oz_vault_image_');
      final tempFile = File('${tempDir.path}/${item.id}.tmp');
      
      // Write image data to temp file
      await tempFile.writeAsBytes(imageData);
      
      Logger.info('Created temp image file for item: ${item.title}');
      return tempFile;
    } catch (e) {
      Logger.error('Error creating temp image file for item: ${item.title}', e);
      rethrow;
    }
  }
  
  // Clean up temp file
  Future<void> cleanupTempFile(File tempFile) async {
    try {
      if (await tempFile.exists()) {
        await tempFile.delete();
        Logger.info('Cleaned up temp image file');
      }
    } catch (e) {
      Logger.error('Error cleaning up temp image file', e);
    }
  }
}

class ImageViewerException implements Exception {
  final String message;
  
  const ImageViewerException(this.message);
  
  @override
  String toString() => 'ImageViewerException: $message';
}
