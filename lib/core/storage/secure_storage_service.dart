import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:io';
import '../env/app_config.dart';
import '../logging/logger.dart';

class SecureStorageService {
  static const _userKey = 'user_encryption_key';

  static Future<void> saveUserKey(Uint8List key) async {
    await _storage.write(key: _userKey, value: base64.encode(key));
  }

  static Future<Uint8List?> getUserKey() async {
    final encoded = await _storage.read(key: _userKey);
    return encoded != null ? base64.decode(encoded) : null;
  }
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(
      encryptedSharedPreferences: true,
    ),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
    wOptions: WindowsOptions(
      useBackwardCompatibility: false,
    ),
  );

  // ----------------------------------------------------------------------
  // Auth token
  // ----------------------------------------------------------------------
  static Future<String?> getAuthToken() async {
    try {
      return await _storage.read(key: AppConfig.authTokenKey);
    } catch (e) {
      Logger.error('Failed to read auth token', e);
      return null;
    }
  }

  static Future<void> setAuthToken(String token) async {
    try {
      await _storage.write(key: AppConfig.authTokenKey, value: token);
    } catch (e) {
      Logger.error('Failed to write auth token', e);
      rethrow;
    }
  }

  static Future<void> clearAuthToken() async {
    try {
      await _storage.delete(key: AppConfig.authTokenKey);
    } catch (e) {
      Logger.error('Failed to clear auth token', e);
    }
  }

  // ----------------------------------------------------------------------
  // User ID (stable identifier for encryption key)
  // ----------------------------------------------------------------------
  static Future<String?> getUserId() async {
    try {
      return await _storage.read(key: AppConfig.userIdKey);
    } catch (e) {
      Logger.error('Failed to read user ID', e);
      return null;
    }
  }

  static Future<void> setUserId(String userId) async {
    try {
      await _storage.write(key: AppConfig.userIdKey, value: userId);
    } catch (e) {
      Logger.error('Failed to write user ID', e);
      rethrow;
    }
  }

  // FIX: Removed deleteUserId() as a standalone public method.
  // Always use logout() so enc key is cleared BEFORE user ID is wiped.

  // ----------------------------------------------------------------------
  // Persistent encryption key (tied to user ID, NOT auth token)
  // ----------------------------------------------------------------------
  static const String _userEncryptionKeyPrefix = 'user_enc_key_';

  /// Returns a stable 32-byte (256-bit) encryption key for the current user.
  /// The key is generated randomly once and stored securely.
  /// It does NOT change when the auth token is refreshed.
  static Future<Uint8List> getPersistentUserEncryptionKey() async {
    final userId = await getUserId();
    if (userId == null) {
      throw Exception('User not logged in – cannot get persistent encryption key');
    }

    final storageKey = '$_userEncryptionKeyPrefix$userId';

    try {
      final existing = await _storage.read(key: storageKey);
      if (existing != null) {
        final decoded = base64Decode(existing);
        if (decoded.length != 32) {
          // FIX: Corrupt key detected — delete and regenerate
          Logger.error('Corrupt encryption key for user $userId '
              '(${decoded.length} bytes), regenerating', null);
          await _storage.delete(key: storageKey);
        } else {
          return Uint8List.fromList(decoded);
        }
      }
    } catch (e) {
      Logger.error('Failed to read existing encryption key, regenerating', e);
      // Fall through to generate a new key
    }

    // Generate a new random 256-bit key (32 bytes)
    final random = Random.secure();
    final newKey = Uint8List(32);
    for (int i = 0; i < 32; i++) {
      newKey[i] = random.nextInt(256);
    }

    // FIX: Verify write succeeded before returning key
    final encoded = base64Encode(newKey);
    try {
      await _storage.write(key: storageKey, value: encoded);
      // Read back to confirm it was actually stored
      final verify = await _storage.read(key: storageKey);
      if (verify != encoded) {
        throw Exception('Encryption key write verification failed');
      }
    } catch (e) {
      Logger.error('Failed to persist new encryption key', e);
      rethrow;
    }

    Logger.info('Generated new persistent encryption key for user $userId');
    return newKey;
  }

  /// Clears the persistent encryption key for the given userId.
  /// Pass userId explicitly because getUserId() may already be cleared.
  static Future<void> _clearEncryptionKeyForUser(String userId) async {
    try {
      final storageKey = '$_userEncryptionKeyPrefix$userId';
      await _storage.delete(key: storageKey);
      Logger.info('Cleared encryption key for user $userId');
    } catch (e) {
      Logger.error('Failed to clear encryption key for user $userId', e);
    }
  }

  // ----------------------------------------------------------------------
  // Last sync timestamp
  // ----------------------------------------------------------------------
  static Future<String?> getLastSync() async {
    try {
      return await _storage.read(key: AppConfig.lastSyncKey);
    } catch (e) {
      Logger.error('Failed to read last sync', e);
      return null;
    }
  }

  static Future<void> setLastSync(String timestamp) async {
    try {
      await _storage.write(key: AppConfig.lastSyncKey, value: timestamp);
    } catch (e) {
      Logger.error('Failed to write last sync', e);
      rethrow;
    }
  }

  static Future<void> clearLastSync() async {
    try {
      await _storage.delete(key: AppConfig.lastSyncKey);
    } catch (e) {
      Logger.error('Failed to clear last sync', e);
    }
  }

  // ----------------------------------------------------------------------
  // Generic storage methods
  // ----------------------------------------------------------------------
  static Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (e) {
      Logger.error('Failed to read key: $key', e);
      return null;
    }
  }

  static Future<void> write(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
    } catch (e) {
      Logger.error('Failed to write key: $key', e);
      rethrow;
    }
  }

  static Future<void> delete(String key) async {
    try {
      await _storage.delete(key: key);
    } catch (e) {
      Logger.error('Failed to delete key: $key', e);
    }
  }

  // ----------------------------------------------------------------------
  // Logout — MUST be called instead of clearAll() directly
  // FIX: Clears enc key FIRST (needs userId), THEN clears everything else.
  // Calling clearAll() directly would orphan the enc key in secure storage.
  // ----------------------------------------------------------------------
  static Future<void> logout() async {
    try {
      // Step 1: Read userId BEFORE wiping anything
      final userId = await getUserId();

      // Step 2: Clear enc key while we still have the userId
      if (userId != null) {
        await _clearEncryptionKeyForUser(userId);
      } else {
        Logger.error('logout() called but no userId found — '
            'enc key may be orphaned', null);
      }

      // Step 3: Now safe to wipe everything else
      await _storage.deleteAll();
      Logger.info('Logout complete — all secure storage cleared');
    } catch (e) {
      Logger.error('Failed during logout', e);
      rethrow;
    }
  }

  // ----------------------------------------------------------------------
  // clearAll — kept for non-logout use (e.g. factory reset / debug)
  // WARNING: Will orphan the enc key if user ID was set.
  // Prefer logout() for normal sign-out flow.
  // ----------------------------------------------------------------------
  static Future<void> clearAll() async {
    try {
      await _storage.deleteAll();
      Logger.info('All secure storage cleared');
    } catch (e) {
      Logger.error('Failed to clear all storage', e);
      rethrow;
    }
  }
}