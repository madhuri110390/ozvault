import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift/web.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'dart:io';

export 'connection_stub.dart' if (dart.library.html) 'connection_web.dart' if (dart.library.io) 'connection_io.dart';

QueryExecutor openConnection() {
  if (Platform.isAndroid || Platform.isIOS || Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
    return _openNativeConnection();
  } else {
    return _openWebConnection();
  }
}

QueryExecutor _openNativeConnection() {
  return NativeDatabase.createInBackground();
}

QueryExecutor _openWebConnection() {
  return WebDatabase('ozvault_db');
}


