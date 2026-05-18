import 'package:freezed_annotation/freezed_annotation.dart';

part 'download_item.freezed.dart';
part 'download_item.g.dart';

@freezed
abstract class DownloadItem with _$DownloadItem {
  const factory DownloadItem({
    required String id,
    required DownloadType type,
    required String title,
    String? artist,
    String? coverUrl,
    required int version,
    required int bytes,
    required String checksumSha256,
    String? purchasedAt,
    String? streamUrl,
  }) = _DownloadItem;

  factory DownloadItem.fromJson(Map<String, dynamic> json) =>
      _$DownloadItemFromJson(json);
}

enum DownloadType {
  @JsonValue('song')
  song,
  @JsonValue('video')
  video,
  @JsonValue('image')
  image,
  @JsonValue('literature')
  literature,
}