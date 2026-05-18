import 'package:drift/drift.dart';
import 'package:drift/web.dart';

import 'connection.dart';

QueryExecutor openConnectionImpl() {
  return WebDatabase.withStorage(DriftWebStorage.indexedDb('oz_vault'));
}


