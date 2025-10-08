import 'dart:io';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:background_downloader/background_downloader.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import '../models/local_item.dart';
import '../database/items_dao.dart';
import '../database/database.dart';
import '../../../manifest/data/repository/manifest_repository.dart';
import '../../../../core/crypto/crypto_service.dart';
import '../../../../core/storage/secure_storage_service.dart';
import '../../../../core/logging/logger.dart';

class DownloadManager {
  final ItemsDao _itemsDao;
  final ManifestRepository _manifestRepository;
  
  DownloadManager(AppDatabase database, ManifestRepository manifestRepository)
      : _itemsDao = ItemsDao(database),
        _manifestRepository = manifestRepository;
  
  // TODO: Fix undefined classes and methods
  Future<void> downloadItem(String itemId) async {
    throw UnimplementedError('Download functionality not implemented');
    // try {
    //   Logger.info('Starting download for item: $itemId');
    //   
    //   // Get item from database
    //   final item = await _itemsDao.getItemById(itemId);
    //   if (item == null) {
    //     throw DownloadException('Item not found: $itemId');
    //   }
    //   
    //   // Update status to downloading
    //   await _itemsDao.updateItemStatus(itemId, ItemStatus.downloading);
    //   
    //   // Get fresh download URL from manifest
    //   final manifestItems = await _manifestRepository.syncManifest();
    //   final manifestItem = manifestItems.firstWhere(
    //     (i) => i.id == itemId,
    //     orElse: () => throw DownloadException('Item not found in manifest'),
    //   );
    //   
    //   if (manifestItem.downloadUrl == null) {
    //     throw DownloadException('No download URL available for item');
    //   }
    //   
    //   // Get app documents directory
    //   final appDir = await getApplicationDocumentsDirectory();
    //   final downloadsDir = Directory(p.join(appDir.path, 'downloads'));
    //   if (!await downloadsDir.exists()) {
    //     await downloadsDir.create(recursive: true);
    //   }
    //   
    //   // Create temp file for download
    //   final tempFile = File(p.join(downloadsDir.path, '${itemId}_temp'));
    //   
    //   // Download file
    //   final task = DownloadTask(
    //     url: manifestItem.downloadUrl!,
    //     filename: tempFile.path,
    //     allowCellular: true,
    //     retries: 3,
    //     retriesRemaining: 3,
    //     post: '',
    //     headers: {},
    //     httpRequestMethod: 'GET',
    //     baseDirectory: BaseDirectory.applicationDocuments,
    //     directory: 'downloads',
    //     updates: Updates.statusAndProgress,
    //     requiresWiFi: false,
    //     allowPause: true,
    //     metaData: {'itemId': itemId},
    //   );
    //   
    //   final result = await FileDownloader().download(task);
    //   
    //   if (result.status == DownloadTaskStatus.complete) {
    //     await _processDownloadedFile(itemId, tempFile, manifestItem);
    //   } else {
    //     await _itemsDao.updateItemStatus(itemId, ItemStatus.failed);
    //     throw DownloadException('Download failed: ${result.status}');
    //   }
    // } catch (e) {
    //   Logger.error('Download error for item: $itemId', e);
    //   await _itemsDao.updateItemStatus(itemId, ItemStatus.failed);
    //   rethrow;
    // }
  }
  
  Future<void> _processDownloadedFile(
    String itemId,
    File tempFile,
    LocalItem manifestItem,
  ) async {
    try {
      Logger.info('Processing downloaded file for item: $itemId');
      
      // Read file data
      final fileData = await tempFile.readAsBytes();
      
      // Verify checksum
      if (!CryptoService.verifyChecksum(fileData, manifestItem.checksumSha256)) {
        await tempFile.delete();
        throw DownloadException('Checksum verification failed');
      }
      
      // Get auth token for encryption
      final authToken = await SecureStorageService.getAuthToken();
      if (authToken == null) {
        throw DownloadException('No auth token available for encryption');
      }
      
      // Get user key
      final userKey = await CryptoService.getUserKey(authToken);
      
      // Encrypt file data
      final encryptedData = await CryptoService.encrypt(fileData, userKey);
      
      // Save encrypted file
      final appDir = await getApplicationDocumentsDirectory();
      final encryptedDir = Directory(p.join(appDir.path, 'encrypted'));
      if (!await encryptedDir.exists()) {
        await encryptedDir.create(recursive: true);
      }
      
      final encryptedFile = File(p.join(encryptedDir.path, '$itemId.enc'));
      await encryptedFile.writeAsBytes(encryptedData.cipherText);
      
      // Update database with encrypted file info
      await _itemsDao.updateItemLocalData(
        itemId,
        encryptedFile.path,
        encryptedData.nonce,
      );
      
      // Delete temp file
      await tempFile.delete();
      
      Logger.info('Successfully processed and encrypted file for item: $itemId');
    } catch (e) {
      Logger.error('Error processing downloaded file for item: $itemId', e);
      rethrow;
    }
  }
  
  Future<Uint8List> decryptItem(String itemId) async {
    try {
      Logger.info('Decrypting item: $itemId');
      
      // Get item from database
      final item = await _itemsDao.getItemById(itemId);
      if (item == null) {
        throw DownloadException('Item not found: $itemId');
      }
      
      if (item.localPath == null || item.cipherNonce == null) {
        throw DownloadException('Item not downloaded or missing encryption data');
      }
      
      // Read encrypted file
      final encryptedFile = File(item.localPath!);
      if (!await encryptedFile.exists()) {
        throw DownloadException('Encrypted file not found');
      }
      
      final encryptedData = await encryptedFile.readAsBytes();
      
      // Get auth token for decryption
      final authToken = await SecureStorageService.getAuthToken();
      if (authToken == null) {
        throw DownloadException('No auth token available for decryption');
      }
      
      // Get user key
      final userKey = await CryptoService.getUserKey(authToken);
      
      // Create encrypted data object
      final cryptoData = EncryptedData(
        cipherText: encryptedData,
        nonce: item.cipherNonce!,
        mac: Mac(Uint8List(16)), // TODO: Store MAC separately if needed
      );
      
      // Decrypt data
      final decryptedData = await CryptoService.decrypt(cryptoData, userKey);
      
      Logger.info('Successfully decrypted item: $itemId');
      return decryptedData;
    } catch (e) {
      Logger.error('Error decrypting item: $itemId', e);
      rethrow;
    }
  }
  
  Future<void> deleteItem(String itemId) async {
    try {
      Logger.info('Deleting item: $itemId');
      
      // Get item from database
      final item = await _itemsDao.getItemById(itemId);
      if (item == null) {
        throw DownloadException('Item not found: $itemId');
      }
      
      // Delete encrypted file if it exists
      if (item.localPath != null) {
        final encryptedFile = File(item.localPath!);
        if (await encryptedFile.exists()) {
          await encryptedFile.delete();
        }
      }
      
      // Remove from database
      await _itemsDao.deleteItem(itemId);
      
      Logger.info('Successfully deleted item: $itemId');
    } catch (e) {
      Logger.error('Error deleting item: $itemId', e);
      rethrow;
    }
  }
  
  Future<void> clearAllDownloads() async {
    try {
      Logger.info('Clearing all downloads');
      
      // Get all downloaded items
      final downloadedItems = await _itemsDao.getDownloadedItems();
      
      // Delete all encrypted files
      for (final item in downloadedItems) {
        if (item.localPath != null) {
          final encryptedFile = File(item.localPath!);
          if (await encryptedFile.exists()) {
            await encryptedFile.delete();
          }
        }
      }
      
      // Clear database
      await _itemsDao.deleteAllItems();
      
      Logger.info('Successfully cleared all downloads');
    } catch (e) {
      Logger.error('Error clearing all downloads', e);
      rethrow;
    }
  }
  
  Future<DownloadProgress?> getDownloadProgress(String itemId) async {
    try {
      // This would need to be implemented with background_downloader
      // For now, return null as we don't have real-time progress tracking
      return null;
    } catch (e) {
      Logger.error('Error getting download progress for item: $itemId', e);
      return null;
    }
  }
}

class DownloadException implements Exception {
  final String message;
  
  const DownloadException(this.message);
  
  @override
  String toString() => 'DownloadException: $message';
}

class DownloadProgress {
  final double progress;
  final int bytesDownloaded;
  final int totalBytes;
  final double speed; // bytes per second
  
  const DownloadProgress({
    required this.progress,
    required this.bytesDownloaded,
    required this.totalBytes,
    required this.speed,
  });
}
