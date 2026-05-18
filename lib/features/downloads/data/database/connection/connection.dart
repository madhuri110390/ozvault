import 'package:drift/drift.dart';

// Conditionally import platform-specific implementation so symbols are
// available in this library at compile time on the active platform.
import 'connection_stub.dart'
    if (dart.library.html) 'connection_web.dart'
    if (dart.library.io) 'connection_io.dart' as impl;

// Single entry point used by the rest of the app
QueryExecutor openConnection() => impl.openConnectionImpl();


