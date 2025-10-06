import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import '../logging/logger.dart';

class SecurityConstraints {
  // Ensure files are only stored in app sandbox
  static Future<Directory> getSecureAppDirectory() async {
    final appDir = await getApplicationDocumentsDirectory();
    return appDir;
  }
  
  // Get secure downloads directory
  static Future<Directory> getSecureDownloadsDirectory() async {
    final appDir = await getSecureAppDirectory();
    final downloadsDir = Directory(p.join(appDir.path, 'downloads'));
    if (!await downloadsDir.exists()) {
      await downloadsDir.create(recursive: true);
    }
    return downloadsDir;
  }
  
  // Get secure encrypted files directory
  static Future<Directory> getSecureEncryptedDirectory() async {
    final appDir = await getSecureAppDirectory();
    final encryptedDir = Directory(p.join(appDir.path, 'encrypted'));
    if (!await encryptedDir.exists()) {
      await encryptedDir.create(recursive: true);
    }
    return encryptedDir;
  }
  
  // Get secure temp directory
  static Future<Directory> getSecureTempDirectory() async {
    final appDir = await getSecureAppDirectory();
    final tempDir = Directory(p.join(appDir.path, 'temp'));
    if (!await tempDir.exists()) {
      await tempDir.create(recursive: true);
    }
    return tempDir;
  }
  
  // Validate file path is within app sandbox
  static bool isPathSecure(String filePath) {
    try {
      final appDir = getApplicationDocumentsDirectory();
      final normalizedPath = p.normalize(filePath);
      final normalizedAppDir = p.normalize(appDir.toString());
      
      return normalizedPath.startsWith(normalizedAppDir);
    } catch (e) {
      Logger.error('Error validating file path security', e);
      return false;
    }
  }
  
  // Clean up temp files aggressively
  static Future<void> cleanupTempFiles() async {
    try {
      final tempDir = await getSecureTempDirectory();
      if (await tempDir.exists()) {
        await for (final entity in tempDir.list()) {
          if (entity is File) {
            try {
              await entity.delete();
              Logger.info('Cleaned up temp file: ${entity.path}');
            } catch (e) {
              Logger.warning('Failed to delete temp file: ${entity.path}', e);
            }
          }
        }
      }
    } catch (e) {
      Logger.error('Error cleaning up temp files', e);
    }
  }
  
  // Clean up old temp files (older than 1 hour)
  static Future<void> cleanupOldTempFiles() async {
    try {
      final tempDir = await getSecureTempDirectory();
      if (await tempDir.exists()) {
        final now = DateTime.now();
        await for (final entity in tempDir.list()) {
          if (entity is File) {
            try {
              final stat = await entity.stat();
              final age = now.difference(stat.modified);
              
              if (age.inHours > 1) {
                await entity.delete();
                Logger.info('Cleaned up old temp file: ${entity.path}');
              }
            } catch (e) {
              Logger.warning('Failed to process temp file: ${entity.path}', e);
            }
          }
        }
      }
    } catch (e) {
      Logger.error('Error cleaning up old temp files', e);
    }
  }
  
  // Secure file deletion (overwrite with zeros)
  static Future<void> secureDeleteFile(File file) async {
    try {
      if (await file.exists()) {
        // Overwrite with zeros
        final size = await file.length();
        final zeros = List.filled(size, 0);
        await file.writeAsBytes(zeros);
        
        // Delete the file
        await file.delete();
        
        Logger.info('Securely deleted file: ${file.path}');
      }
    } catch (e) {
      Logger.error('Error securely deleting file: ${file.path}', e);
      rethrow;
    }
  }
  
  // Check if file is encrypted (has .enc extension)
  static bool isEncryptedFile(String filePath) {
    return p.extension(filePath).toLowerCase() == '.enc';
  }
  
  // Get encrypted file path for an item
  static Future<String> getEncryptedFilePath(String itemId) async {
    final encryptedDir = await getSecureEncryptedDirectory();
    return p.join(encryptedDir.path, '$itemId.enc');
  }
  
  // Get temp file path for an item
  static Future<String> getTempFilePath(String itemId, String extension) async {
    final tempDir = await getSecureTempDirectory();
    return p.join(tempDir.path, '${itemId}_temp$extension');
  }
  
  // Validate item ID format (alphanumeric and hyphens only)
  static bool isValidItemId(String itemId) {
    final regex = RegExp(r'^[a-zA-Z0-9\-_]+$');
    return regex.hasMatch(itemId) && itemId.length > 0 && itemId.length <= 100;
  }
  
  // Sanitize filename
  static String sanitizeFilename(String filename) {
    // Remove or replace dangerous characters
    return filename
        .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')
        .replaceAll(RegExp(r'\s+'), '_')
        .substring(0, filename.length > 100 ? 100 : filename.length);
  }
}
