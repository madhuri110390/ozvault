import 'package:flutter/foundation.dart';

class AppConfig {
  static const String _baseUrlKey = 'BASE_URL';
  static const String _debugKey = 'DEBUG';
  static const String userIdKey = 'user_id';


  static String get baseUrl {
    const baseUrl = String.fromEnvironment(_baseUrlKey);
    if (baseUrl.isEmpty) {
      // Default to the OpenZippers dev API
     // return 'https://dev-streaming.openzippers.com';
      return 'https://openzippers.com';

    }
    return baseUrl;
  }

  static bool get isDebug {
    const debug = String.fromEnvironment(_debugKey, defaultValue: 'false');
    return debug.toLowerCase() == 'true' || kDebugMode;
  }

  static const String userKey = 'user_encryption_key';
  static const String authTokenKey = 'auth_token';
  static const String lastSyncKey = 'last_sync_timestamp';
  static const String cryptoSalt = 'oz_vault_v1';
}