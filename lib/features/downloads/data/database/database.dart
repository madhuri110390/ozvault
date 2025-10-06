import 'package:drift/drift.dart';
import '../models/local_item.dart';
import 'package:ozvault/features/downloads/data/database/connection/connection.dart';

part 'database.g.dart';

@DriftDatabase(tables: [Items])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(openConnection());

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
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
  Set<Column> get primaryKey => {id};
}
