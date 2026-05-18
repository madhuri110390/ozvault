import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import '../data/repository/downloads_repository.dart';
import '../data/models/download_response.dart';
import '../data/services/download_manager.dart' as download_service;
import '../../manifest/domain/manifest_notifier.dart';
import '../../manifest/data/repository/manifest_repository.dart';
import 'downloads_state.dart';
export 'downloads_state.dart';
import '../data/models/local_item.dart';
import '../../auth/domain/auth_notifier.dart';
import '../data/database/items_dao.dart';
import '../data/database/database.dart';
import 'package:drift/drift.dart';

final downloadsRepositoryProvider = Provider<DownloadsRepository>((ref) {
  return DownloadsRepository();
});

final downloadsNotifierProvider = StateNotifierProvider<DownloadsNotifier, DownloadsState>((ref) {
  final repository = ref.watch(downloadsRepositoryProvider);
  return DownloadsNotifier(repository, ref);
});

// Provider for tracking download progress
final downloadProgressProvider = StateNotifierProvider<DownloadProgressNotifier, Map<String, DownloadProgress>>((ref) {
  return DownloadProgressNotifier();
});

// User-scoped ItemsDao provider
final itemsDaoProvider = Provider<ItemsDao>((ref) {
  final database = ref.watch(appDatabaseProvider);
  final authState = ref.watch(authStateProvider);
  final userId = authState.maybeWhen(
    authenticated: (user) => user?.id.toString() ?? '',
    orElse: () => '',
  );
  final dao = ItemsDao(database, userId);
  if (userId.isNotEmpty) {
    dao.migrateOrphanDownloads();
  }
  return dao;
});

// StreamProvider to watch the real downloaded items count in database for the active profile
final downloadedItemsCountProvider = StreamProvider<int>((ref) {
  final dao = ref.watch(itemsDaoProvider);
  final db = ref.watch(appDatabaseProvider);
  return (db.select(db.items)..where((t) => t.status.equals(ItemStatus.downloaded.name) & t.userId.equals(dao.currentUserId)))
      .watch()
      .map((list) => list.length);
});

class DownloadsNotifier extends StateNotifier<DownloadsState> {
  final DownloadsRepository _repository;
  final Ref _ref;

  DownloadsNotifier(this._repository, this._ref) : super(const DownloadsState.initial());

  Future<void> loadDownloads() async {
    try {
      // Don't clear old list while refreshing
      state.maybeWhen(
        loaded: (_) {},
        orElse: () {
          state = const DownloadsState.loading();
        },
      );

      final response = await _repository.getDownloads();

      state = DownloadsState.loaded(response.data.downloads);
    } catch (e) {
      state = DownloadsState.error(e.toString());
    }
  }

  Future<void> refreshDownloads() async {
    try {
      final response = await _repository.getDownloads();

      state = DownloadsState.loaded(response.data.downloads);
    } catch (e) {
      print('Refresh failed: $e');
    }
  }

  // Method to set custom token for downloads API
  void setCustomToken(String token) {
    _repository.setCustomToken(token);
  }

  // Method to clear custom token
  void clearCustomToken() {
    _repository.clearCustomToken();
  }

  // Method to clear all downloads
  Future<void> clearAllDownloads() async {
    try {
      // Use DownloadManager to clear database and files
      final itemsDao = _ref.read(itemsDaoProvider);
      final manifestRepository = _ref.read(manifestRepositoryProvider);
      final downloadManager = download_service.DownloadManager(itemsDao, manifestRepository);
      
      // Clear all downloads (files and database)
      await downloadManager.clearAllDownloads();
      
      // Also call repository clear (for any other cleanup if needed)
      await _repository.clearAllDownloads();
      
      // Reload downloads to reflect the changes
      await loadDownloads();
    } catch (e) {
      state = DownloadsState.error('Failed to clear downloads: ${e.toString()}');
      rethrow;
    }
  }

  // Method to start download for an item
  Future<void> downloadItem(String itemId) async {
    try {
      // TODO: Implement actual download logic
      // For now, just show a success message
      print('Download started for item: $itemId');
      
      // You can add actual download logic here using background_downloader
      // or integrate with the DownloadManager class
      
    } catch (e) {
      print('Download failed for item: $itemId - $e');
      // Handle error - could show a snackbar or update UI
    }
  }
}

class DownloadProgressNotifier extends StateNotifier<Map<String, DownloadProgress>> {
  DownloadProgressNotifier() : super({}) {
    _loadPersistedState();
  }

  static const String _prefsKey = 'download_progress_state';

  Future<void> _loadPersistedState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stateJson = prefs.getString(_prefsKey);
      if (stateJson != null) {
        final Map<String, dynamic> stateMap = json.decode(stateJson);
        final Map<String, DownloadProgress> loadedState = {};
        
        for (final entry in stateMap.entries) {
          final progress = DownloadProgress.fromJson(entry.value);
          if (progress.isDownloading) {
            loadedState[entry.key] = progress.copyWith(
              isDownloading: false,
              isCompleted: false,
              error: 'Download interrupted',
            );
          } else {
            loadedState[entry.key] = progress;
          }
        }
        
        state = loadedState;
        // Persist the corrected state immediately so we don't restore it again
        _persistState();
      }
    } catch (e) {
      print('Error loading persisted download state: $e');
    }
  }

  Future<void> _persistState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stateMap = <String, dynamic>{};
      
      for (final entry in state.entries) {
        stateMap[entry.key] = entry.value.toJson();
      }
      
      await prefs.setString(_prefsKey, json.encode(stateMap));
    } catch (e) {
      print('Error persisting download state: $e');
    }
  }

  void startDownload(String itemId) {
    state = {
      ...state,
      itemId: DownloadProgress(
        itemId: itemId,
        progress: 0.0,
        isDownloading: true,
        isCompleted: false,
        error: null,
      ),
    };
    _persistState();
  }

  void updateProgress(String itemId, double progress) {
    if (state.containsKey(itemId)) {
      state = {
        ...state,
        itemId: state[itemId]!.copyWith(progress: progress),
      };
      _persistState();
    }
  }

  void completeDownload(String itemId) {
    final newState = Map<String, DownloadProgress>.from(state);

    // Remove completed item from progress state
    newState.remove(itemId);

    state = newState;

    _persistState();
  }

  void failDownload(String itemId, String error) {
    if (state.containsKey(itemId)) {
      state = {
        ...state,
        itemId: state[itemId]!.copyWith(
          isDownloading: false,
          isCompleted: false,
          error: error,
        ),
      };
      _persistState();
    }
  }

  void removeDownload(String itemId) {
    final newState = Map<String, DownloadProgress>.from(state);
    newState.remove(itemId);
    state = newState;
    _persistState();
  }

  void clearAllProgress() {
    state = {};
    _persistState();
  }

  DownloadProgress? getProgress(String itemId) {
    return state[itemId];
  }
}
