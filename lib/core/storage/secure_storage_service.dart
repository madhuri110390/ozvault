import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/foundation.dart';
import '../env/app_config.dart';
import '../logging/logger.dart';
import 'dart:io';
import 'windows_secure_storage.dart';

class SecureStorageService {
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
  
  // Use Windows-specific storage on Windows
  static bool get _isWindows => !kIsWeb && Platform.isWindows;
  
  // Auth token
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
  
  // Last sync timestamp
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
  
  // Generic storage methods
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
  
  // Clear all data (logout)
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
