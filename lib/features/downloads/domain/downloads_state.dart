// import 'package:freezed_annotation/freezed_annotation.dart';
// import '../data/models/download_response.dart';
//
// part 'downloads_state.freezed.dart';
// part 'downloads_state.g.dart';
//
// @freezed
// class DownloadsState with _$DownloadsState {
//   const factory DownloadsState.initial() = _Initial;
//   const factory DownloadsState.loading() = _Loading;
//   const factory DownloadsState.loaded(List<DownloadItem> downloads) = _Loaded;
//   const factory DownloadsState.error(String message) = _Error;
// }
//
// @freezed
// class DownloadProgress with _$DownloadProgress {
//   const factory DownloadProgress({
//     required String itemId,
//     required double progress, // 0.0 to 1.0
//     required bool isDownloading,
//     required bool isCompleted,
//     String? error,
//   }) = _DownloadProgress;
//
//   factory DownloadProgress.fromJson(Map<String, dynamic> json) => _$DownloadProgressFromJson(json);
// }
import 'package:freezed_annotation/freezed_annotation.dart';
import '../data/models/download_response.dart';

part 'downloads_state.freezed.dart';
part 'downloads_state.g.dart';

@freezed
abstract class DownloadsState with _$DownloadsState {
  const factory DownloadsState.initial() = _Initial;
  const factory DownloadsState.loading() = _Loading;
  const factory DownloadsState.loaded(List<DownloadItem> downloads) = _Loaded;
  const factory DownloadsState.error(String message) = _Error;
}

@freezed
abstract class DownloadProgress with _$DownloadProgress {
  const factory DownloadProgress({
    required String itemId,
    required double progress,
    required bool isDownloading,
    required bool isCompleted,
    String? error,
  }) = _DownloadProgress;

  factory DownloadProgress.fromJson(Map<String, dynamic> json) =>
      _$DownloadProgressFromJson(json);
}

// Extension — no build_runner needed
extension DownloadProgressX on DownloadProgress {
  bool get isFailed => error != null && !isDownloading && !isCompleted;
}