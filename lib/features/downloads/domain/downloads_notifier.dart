import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/repository/downloads_repository.dart';
import '../data/models/download_response.dart';
import 'downloads_state.dart';

final downloadsRepositoryProvider = Provider<DownloadsRepository>((ref) {
  return DownloadsRepository();
});

final downloadsNotifierProvider = StateNotifierProvider<DownloadsNotifier, DownloadsState>((ref) {
  final repository = ref.watch(downloadsRepositoryProvider);
  return DownloadsNotifier(repository);
});

class DownloadsNotifier extends StateNotifier<DownloadsState> {
  final DownloadsRepository _repository;

  DownloadsNotifier(this._repository) : super(const DownloadsState.initial());

  Future<void> loadDownloads() async {
    state = const DownloadsState.loading();
    
    try {
      final response = await _repository.getDownloads();
      state = DownloadsState.loaded(response.data.downloads);
    } catch (e) {
      state = DownloadsState.error(e.toString());
    }
  }

  void refreshDownloads() {
    loadDownloads();
  }

  // Method to set custom token for downloads API
  void setCustomToken(String token) {
    _repository.setCustomToken(token);
  }

  // Method to clear custom token
  void clearCustomToken() {
    _repository.clearCustomToken();
  }
}
