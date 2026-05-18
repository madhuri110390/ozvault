import 'dart:typed_data';
import 'package:freezed_annotation/freezed_annotation.dart';
import '../../../manifest/data/models/download_item.dart';

part 'local_item.freezed.dart';
part 'local_item.g.dart';

@freezed
abstract class LocalItem with _$LocalItem {
  const factory LocalItem({
    required String id,
    @JsonKey(fromJson: _downloadTypeFromJson, toJson: _downloadTypeToJson) required DownloadType type,
    required String title,
    String? artist,
    String? coverUrl,
    required int version,
    required int bytes,
    required String checksumSha256,
    String? purchasedAt,
    @JsonKey(fromJson: _itemStatusFromJson, toJson: _itemStatusToJson) required ItemStatus status,
    String? localPath,
    @JsonKey(fromJson: _uint8ListFromJson, toJson: _uint8ListToJson) Uint8List? cipherNonce,
    required String lastUpdated,
  }) = _LocalItem;

  factory LocalItem.fromJson(Map<String, dynamic> json) =>
      _$LocalItemFromJson(json);
}

enum ItemStatus {
  @JsonValue('notDownloaded')
  notDownloaded,
  @JsonValue('downloading')
  downloading,
  @JsonValue('downloaded')
  downloaded,
  @JsonValue('updateAvailable')
  updateAvailable,
  @JsonValue('failed')
  failed,
}

// Helper functions for enum serialization
DownloadType _downloadTypeFromJson(String json) => DownloadType.values.firstWhere((e) => e.name == json);
String _downloadTypeToJson(DownloadType type) => type.name;

ItemStatus _itemStatusFromJson(String json) => ItemStatus.values.firstWhere((e) => e.name == json);
String _itemStatusToJson(ItemStatus status) => status.name;

// Helper functions for Uint8List serialization
Uint8List? _uint8ListFromJson(List<dynamic>? json) => json != null ? Uint8List.fromList(json.cast<int>()) : null;
List<int>? _uint8ListToJson(Uint8List? data) => data?.toList();

// Extension to convert from DownloadItem
extension DownloadItemToLocalItem on DownloadItem {
  LocalItem toLocalItem({ItemStatus status = ItemStatus.notDownloaded}) {
    return LocalItem(
      id: id,
      type: type,
      title: title,
      artist: artist,
      coverUrl: coverUrl,
      version: version,
      bytes: bytes,
      checksumSha256: checksumSha256,
      purchasedAt: purchasedAt,
      status: status,
      lastUpdated: DateTime.now().toIso8601String(),
    );
  }
}
