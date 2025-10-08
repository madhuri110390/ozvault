import 'package:drift/drift.dart';

export 'connection_stub.dart' if (dart.library.html) 'connection_web.dart' if (dart.library.io) 'connection_io.dart';

// TODO: Fix database connection
// QueryExecutor openConnection() => _openConnection();
QueryExecutor openConnection() => throw UnimplementedError('Database connection not implemented');


