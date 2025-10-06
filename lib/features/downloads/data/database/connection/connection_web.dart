import 'package:drift/drift.dart';
import 'package:drift/web.dart';

import 'connection.dart';

QueryExecutor _openConnection() {
  return WebDatabase.withStorage(DriftWebStorage.indexedDb('oz_vault'));
}


