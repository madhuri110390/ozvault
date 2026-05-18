import 'package:drift/drift.dart';
import 'dart:typed_data';
import '../models/local_item.dart';
import '../../../manifest/data/models/download_item.dart';
import 'database.dart';

part 'items_dao.g.dart';

@DriftAccessor(tables: [Items])
class ItemsDao extends DatabaseAccessor<AppDatabase> with _$ItemsDaoMixin {
  final String currentUserId;

  ItemsDao(AppDatabase db, [this.currentUserId = '']) : super(db);

  // Get all items
  Future<List<Item>> getAllItems() =>
      (select(items)..where((t) => t.userId.equals(currentUserId))).get();

  // Get items by type
  Future<List<Item>> getItemsByType(DownloadType type) =>
      (select(items)..where((t) => t.type.equals(type.name) & t.userId.equals(currentUserId))).get();

  // Get items by status
  Future<List<Item>> getItemsByStatus(ItemStatus status) =>
      (select(items)..where((t) => t.status.equals(status.name) & t.userId.equals(currentUserId))).get();

  // Get single item by ID
  Future<Item?> getItemById(String id) =>
      (select(items)..where((t) => t.id.equals(id) & t.userId.equals(currentUserId))).getSingleOrNull();

  // Search items by title
  Future<List<Item>> searchItems(String query) =>
      (select(items)..where((t) => t.title.contains(query) & t.userId.equals(currentUserId))).get();

  // Insert or update item
  Future<void> upsertItem(LocalItem localItem) async {
    final item = ItemsCompanion(
      id: Value(localItem.id),
      userId: Value(currentUserId),
      type: Value(localItem.type.name),
      title: Value(localItem.title),
      artist: Value(localItem.artist),
      coverUrl: Value(localItem.coverUrl),
      version: Value(localItem.version),
      bytes: Value(localItem.bytes),
      checksumSha256: Value(localItem.checksumSha256),
      purchasedAt: Value(localItem.purchasedAt),
      status: Value(localItem.status.name),
      localPath: Value(localItem.localPath),
      cipherNonce: Value(localItem.cipherNonce),
      lastUpdated: Value(localItem.lastUpdated),
    );

    await into(items).insertOnConflictUpdate(item);
  }

  // Update item status
  Future<void> updateItemStatus(String id, ItemStatus status) async {
    await (update(items)..where((t) => t.id.equals(id) & t.userId.equals(currentUserId)))
        .write(ItemsCompanion(
      status: Value(status.name),
      lastUpdated: Value(DateTime.now().toIso8601String()),
    ));
  }

  // Update item local path and nonce
  Future<void> updateItemLocalData(
      String id,
      String localPath,
      Uint8List? cipherNonce,
      ) async {
    await (update(items)..where((t) => t.id.equals(id) & t.userId.equals(currentUserId)))
        .write(ItemsCompanion(
      localPath: Value(localPath),
      cipherNonce: Value(cipherNonce),
      status: Value(ItemStatus.downloaded.name),
      lastUpdated: Value(DateTime.now().toIso8601String()),
    ));
  }

  // Delete item
  Future<void> deleteItem(String id) async {
    await (delete(items)..where((t) => t.id.equals(id) & t.userId.equals(currentUserId))).go();
  }

  // Delete all items
  Future<void> deleteAllItems() async {
    await (delete(items)..where((t) => t.userId.equals(currentUserId))).go();
  }

  // Get items that need updates
  Future<List<Item>> getItemsNeedingUpdate() =>
      (select(items)..where((t) => t.status.equals(ItemStatus.updateAvailable.name) & t.userId.equals(currentUserId))).get();

  // Get downloaded items
  Future<List<Item>> getDownloadedItems() =>
      (select(items)..where((t) => t.status.equals(ItemStatus.downloaded.name) & t.userId.equals(currentUserId))).get();

  // Get downloading items
  Future<List<Item>> getDownloadingItems() =>
      (select(items)..where((t) => t.status.equals(ItemStatus.downloading.name) & t.userId.equals(currentUserId))).get();

  // Migrate any orphan rows (where userId == '') to currentUserId
  Future<void> migrateOrphanDownloads() async {
    if (currentUserId.isEmpty) return;
    await (update(items)..where((t) => t.userId.equals('')))
        .write(ItemsCompanion(
      userId: Value(currentUserId),
    ));
  }
}
