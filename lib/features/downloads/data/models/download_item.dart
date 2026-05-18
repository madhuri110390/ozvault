import 'package:freezed_annotation/freezed_annotation.dart';

part 'download_item.freezed.dart';
part 'download_item.g.dart';

@freezed
abstract class DownloadItem with _$DownloadItem {
  const factory DownloadItem({
    required String id,
    required String type,
    required String title,
    String? artist,
    @JsonKey(name: 'cover_url') String? coverUrl,
    @JsonKey(name: 'stream_url') String? streamUrl,
    @JsonKey(name: 'download_url') String? downloadUrl,
    required int bytes,
    @JsonKey(name: 'checksum_sha256') required String checksumSha256,
    required int version,
    @JsonKey(name: 'purchased_at') String? purchasedAt,
    @JsonKey(name: 'expires_at') String? expiresAt,
  }) = _DownloadItem;

  factory DownloadItem.fromJson(Map<String, dynamic> json) =>
      _$DownloadItemFromJson(json);
}
