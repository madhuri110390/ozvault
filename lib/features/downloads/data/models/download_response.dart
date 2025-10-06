import 'package:freezed_annotation/freezed_annotation.dart';
import 'download_item.dart';

part 'download_response.freezed.dart';
part 'download_response.g.dart';

@freezed
class DownloadResponse with _$DownloadResponse {
  const factory DownloadResponse({
    required bool success,
    required DownloadData data,
  }) = _DownloadResponse;

  factory DownloadResponse.fromJson(Map<String, dynamic> json) =>
      _$DownloadResponseFromJson(json);
}

@freezed
class DownloadData with _$DownloadData {
  const factory DownloadData({
    required List<DownloadItem> downloads,
  }) = _DownloadData;

  factory DownloadData.fromJson(Map<String, dynamic> json) =>
      _$DownloadDataFromJson(json);
}

@freezed
class DownloadItem with _$DownloadItem {
  const factory DownloadItem({
    required int id,
    @JsonKey(name: 'transactable_id') required int transactableId,
    required Transactable transactable,
  }) = _DownloadItem;

  factory DownloadItem.fromJson(Map<String, dynamic> json) =>
      _$DownloadItemFromJson(json);
}

@freezed
class Transactable with _$Transactable {
  const factory Transactable({
    required int id,
    required String title,
    @JsonKey(name: 'post_type') required String postType,
    @JsonKey(name: 'image_url') String? imageUrl,
    @JsonKey(name: 'file_url') String? fileUrl,
    String? duration,
  }) = _Transactable;

  factory Transactable.fromJson(Map<String, dynamic> json) =>
      _$TransactableFromJson(json);
}

