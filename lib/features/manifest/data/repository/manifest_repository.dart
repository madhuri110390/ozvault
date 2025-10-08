import 'package:dio/dio.dart';
import '../api/manifest_api.dart';
import '../models/download_item.dart';
import '../../../downloads/data/models/local_item.dart';
import '../../../downloads/data/database/items_dao.dart';
import '../../../downloads/data/database/database.dart';
import '../../../../core/storage/secure_storage_service.dart';
import '../../../../core/logging/logger.dart';
import '../../../../core/network/dio_client.dart';

class ManifestRepository {
  final ManifestApi _manifestApi;
  final ItemsDao _itemsDao;
  
  ManifestRepository({AppDatabase? database, ItemsDao? itemsDao})
      : _manifestApi = ManifestApi(DioClient.instance.dio),
        _itemsDao = itemsDao ?? ItemsDao(database ?? AppDatabase());
  
  Future<List<LocalItem>> syncManifest({bool forceFullSync = false}) async {
    try {
      Logger.info('Starting manifest sync (forceFullSync: $forceFullSync)');
      
      String? since;
      if (!forceFullSync) {
        since = await SecureStorageService.getLastSync();
      }
      
      final response = await _manifestApi.getDownloads(
        since: since,
        cursor: null, // TODO: Implement cursor-based pagination
      );
      
      final List<LocalItem> updatedItems = [];
      
      // TODO: Fix undefined getter
      // for (final downloadItem in response.items) {
      for (final downloadItem in response) {
        final existingItem = await _itemsDao.getItemById(downloadItem.id);
        
        if (existingItem == null) {
          // New item
          final localItem = downloadItem.toLocalItem();
          await _itemsDao.upsertItem(localItem);
          updatedItems.add(localItem);
          Logger.info('Added new item: ${downloadItem.title}');
        } else {
          // Check if item needs update
          final needsUpdate = existingItem.version < downloadItem.version ||
              existingItem.checksumSha256 != downloadItem.checksumSha256;
          
          if (needsUpdate) {
            final localItem = downloadItem.toLocalItem(
              // TODO: Fix type comparison
              // status: existingItem.status == ItemStatus.downloaded 
              //     ? ItemStatus.updateAvailable 
              //     : ItemStatus.notDownloaded,
              status: existingItem.status == 'downloaded' 
                  ? 'updateAvailable' 
                  : 'notDownloaded',
            );
            await _itemsDao.upsertItem(localItem);
            updatedItems.add(localItem);
            Logger.info('Updated item: ${downloadItem.title}');
          }
        }
      }
      
      // Update last sync timestamp
      await SecureStorageService.setLastSync(DateTime.now().toIso8601String());
      
      Logger.info('Manifest sync completed. Updated ${updatedItems.length} items');
      return updatedItems;
    } on DioException catch (e) {
      Logger.error('Manifest sync failed', e);
      if (e.response?.statusCode == 401) {
        throw ManifestException('Authentication failed. Please login again.');
      } else if (e.response?.statusCode == 403) {
        throw ManifestException('Access forbidden. Please check your permissions.');
      } else {
        throw ManifestException('Failed to sync manifest. Please try again.');
      }
    } catch (e) {
      Logger.error('Unexpected manifest sync error', e);
      throw ManifestException('An unexpected error occurred during sync.');
    }
  }
  
  Future<List<LocalItem>> getAllItems() async {
    try {
      final items = await _itemsDao.getAllItems();
      return items.map((item) => _itemToLocalItem(item)).toList();
    } catch (e) {
      Logger.error('Error getting all items', e);
      throw ManifestException('Failed to get items from local database.');
    }
  }
  
  Future<List<LocalItem>> getItemsByType(DownloadType type) async {
    try {
      final items = await _itemsDao.getItemsByType(type);
      return items.map((item) => _itemToLocalItem(item)).toList();
    } catch (e) {
      Logger.error('Error getting items by type', e);
      throw ManifestException('Failed to get items by type.');
    }
  }
  
  Future<List<LocalItem>> searchItems(String query) async {
    try {
      final items = await _itemsDao.searchItems(query);
      return items.map((item) => _itemToLocalItem(item)).toList();
    } catch (e) {
      Logger.error('Error searching items', e);
      throw ManifestException('Failed to search items.');
    }
  }
  
  Future<LocalItem?> getItemById(String id) async {
    try {
      final item = await _itemsDao.getItemById(id);
      return item != null ? _itemToLocalItem(item) : null;
    } catch (e) {
      Logger.error('Error getting item by ID', e);
      throw ManifestException('Failed to get item.');
    }
  }
  
  LocalItem _itemToLocalItem(Item item) {
    return LocalItem(
      id: item.id,
      type: DownloadType.values.firstWhere((e) => e.name == item.type),
      title: item.title,
      artist: item.artist,
      coverUrl: item.coverUrl,
      version: item.version,
      bytes: item.bytes,
      checksumSha256: item.checksumSha256,
      purchasedAt: item.purchasedAt,
      status: ItemStatus.values.firstWhere((e) => e.name == item.status),
      localPath: item.localPath,
      cipherNonce: item.cipherNonce,
      lastUpdated: item.lastUpdated,
    );
  }
}

class ManifestException implements Exception {
  final String message;
  
  const ManifestException(this.message);
  
  @override
  String toString() => 'ManifestException: $message';
}
