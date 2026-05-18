import 'package:drift/drift.dart';
import '../models/local_item.dart';
import 'package:ozvault/features/downloads/data/database/connection/connection.dart';
import '../../../manifest/data/models/download_item.dart';

part 'database.g.dart';

@DriftDatabase(tables: [Items])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(openConnection());

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
    },
    onUpgrade: (Migrator m, int from, int to) async {
      if (from < 3) {
        // Safely migrate/rebuild the items table to ensure the compound primary key {id, userId} is fully active on disk.
        await m.database.customStatement('DROP TABLE IF EXISTS _items_old;');
        await m.database.customStatement('ALTER TABLE items RENAME TO _items_old;');
        await m.createTable(items);
        if (from == 2) {
          await m.database.customStatement(
            'INSERT INTO items (id, user_id, type, title, artist, cover_url, version, bytes, checksum_sha256, purchased_at, status, local_path, cipher_nonce, last_updated) '
            'SELECT id, user_id, type, title, artist, cover_url, version, bytes, checksum_sha256, purchased_at, status, local_path, cipher_nonce, last_updated FROM _items_old;'
          );
        } else {
          await m.database.customStatement(
            'INSERT INTO items (id, user_id, type, title, artist, cover_url, version, bytes, checksum_sha256, purchased_at, status, local_path, cipher_nonce, last_updated) '
            'SELECT id, \'\', type, title, artist, cover_url, version, bytes, checksum_sha256, purchased_at, status, local_path, cipher_nonce, last_updated FROM _items_old;'
          );
        }
        await m.database.customStatement('DROP TABLE _items_old;');
      }
    },
  );

  // Items table operations
  Future<List<Item>> getAllItems() => select(items).get();
  
  Future<List<Item>> getItemsByType(DownloadType type) =>
      (select(items)..where((t) => t.type.equals(type.name))).get();
  
  Future<List<Item>> getItemsByStatus(ItemStatus status) =>
      (select(items)..where((t) => t.status.equals(status.name))).get();
  
  Future<Item?> getItemById(String id) =>
      (select(items)..where((t) => t.id.equals(id))).getSingleOrNull();
  
  Future<int> insertItem(ItemsCompanion item) => into(items).insert(item);
  
  Future<bool> updateItem(ItemsCompanion item) => update(items).replace(item);
  
  Future<int> deleteItem(String id) =>
      (delete(items)..where((t) => t.id.equals(id))).go();
  
  Future<int> deleteAllItems() => delete(items).go();
  
  Future<List<Item>> searchItems(String query) =>
      (select(items)..where((t) => t.title.contains(query))).get();
}

// Connection is provided by platform-specific executors in connection/ folder

class Items extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().withDefault(const Constant(''))();
  TextColumn get type => text()();
  TextColumn get title => text()();
  TextColumn get artist => text().nullable()();
  TextColumn get coverUrl => text().nullable()();
  IntColumn get version => integer()();
  IntColumn get bytes => integer()();
  TextColumn get checksumSha256 => text()();
  TextColumn get purchasedAt => text().nullable()();
  TextColumn get status => text()();
  TextColumn get localPath => text().nullable()();
  BlobColumn get cipherNonce => blob().nullable()();
  TextColumn get lastUpdated => text()();

  @override
  Set<Column> get primaryKey => {id, userId};
}
