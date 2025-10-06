import 'package:freezed_annotation/freezed_annotation.dart';
import '../data/models/download_response.dart';

part 'downloads_state.freezed.dart';

@freezed
class DownloadsState with _$DownloadsState {
  const factory DownloadsState.initial() = _Initial;
  const factory DownloadsState.loading() = _Loading;
  const factory DownloadsState.loaded(List<DownloadItem> downloads) = _Loaded;
  const factory DownloadsState.error(String message) = _Error;
}
