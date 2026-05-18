import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import '../data/repository/manifest_repository.dart';
import '../data/models/download_item.dart';
import '../../downloads/data/models/local_item.dart';
import '../../downloads/data/database/database.dart';
import '../../../../core/logging/logger.dart';
import '../../downloads/domain/downloads_notifier.dart';

part 'manifest_notifier.freezed.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  return AppDatabase();
});

final manifestRepositoryProvider = Provider<ManifestRepository>((ref) {
  final database = ref.watch(appDatabaseProvider);
  final itemsDao = ref.watch(itemsDaoProvider);
  return ManifestRepository(database: database, itemsDao: itemsDao);
});

final manifestStateProvider = StateNotifierProvider<ManifestNotifier, ManifestState>((ref) {
  final repository = ref.watch(manifestRepositoryProvider);
  return ManifestNotifier(repository);
});

@freezed
class ManifestState with _$ManifestState {
  const factory ManifestState.initial() = _Initial;
  const factory ManifestState.loading() = _Loading;
  const factory ManifestState.loaded(List<LocalItem> items) = _Loaded;
  const factory ManifestState.error(String message) = _Error;
}

class ManifestNotifier extends StateNotifier<ManifestState> {
  final ManifestRepository _repository;
  
  ManifestNotifier(this._repository) : super(const ManifestState.initial());
  
  Future<void> loadItems() async {
    try {
      state = const ManifestState.loading();
      final items = await _repository.getAllItems();
      state = ManifestState.loaded(items);
    } catch (e) {
      Logger.error('Error loading items', e);
      state = ManifestState.error('Failed to load items: ${e.toString()}');
    }
  }
  
  Future<void> syncManifest({bool forceFullSync = false}) async {
    try {
      state = const ManifestState.loading();
      await _repository.syncManifest(forceFullSync: forceFullSync);
      final items = await _repository.getAllItems();
      state = ManifestState.loaded(items);
    } catch (e) {
      Logger.error('Error syncing manifest', e);
      state = ManifestState.error('Failed to sync manifest: ${e.toString()}');
    }
  }
  
  Future<void> filterByType(DownloadType? type) async {
    try {
      state = const ManifestState.loading();
      final items = type != null 
          ? await _repository.getItemsByType(type)
          : await _repository.getAllItems();
      state = ManifestState.loaded(items);
    } catch (e) {
      Logger.error('Error filtering items by type', e);
      state = ManifestState.error('Failed to filter items: ${e.toString()}');
    }
  }
  
  Future<void> searchItems(String query) async {
    try {
      if (query.isEmpty) {
        await loadItems();
        return;
      }
      
      state = const ManifestState.loading();
      final items = await _repository.searchItems(query);
      state = ManifestState.loaded(items);
    } catch (e) {
      Logger.error('Error searching items', e);
      state = ManifestState.error('Failed to search items: ${e.toString()}');
    }
  }
}
