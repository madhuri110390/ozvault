import 'dart:io';
import 'package:flutter/foundation.dart';

/// Windows-specific dependency configuration
/// This handles dependencies that may not work properly on Windows
class WindowsDependencies {
  static bool get isWindows => !kIsWeb && Platform.isWindows;
  
  /// Check if background_downloader is available on Windows
  static bool get supportsBackgroundDownloader {
    if (!isWindows) return true;
    // background_downloader may not work properly on Windows
    return false;
  }
  
  /// Check if flutter_secure_storage works properly on Windows
  static bool get supportsFlutterSecureStorage {
    if (!isWindows) return true;
    // flutter_secure_storage may have issues on Windows
    return false;
  }
  
  /// Check if sqlite3_flutter_libs works on Windows
  static bool get supportsSqlite3FlutterLibs {
    if (!isWindows) return true;
    // sqlite3_flutter_libs may have issues on Windows
    return false;
  }
  
  /// Get Windows-specific storage implementation
  static String get storageImplementation {
    if (!isWindows) return 'flutter_secure_storage';
    return 'windows_file_storage';
  }
  
  /// Get Windows-specific download implementation
  static String get downloadImplementation {
    if (!isWindows) return 'background_downloader';
    return 'foreground_downloader';
  }
  
  /// Get Windows-specific database implementation
  static String get databaseImplementation {
    if (!isWindows) return 'drift_sqlite';
    return 'drift_sqlite_windows';
  }
  
  /// Windows-specific error messages
  static String get backgroundDownloadErrorMessage {
    return 'Background downloads are not supported on Windows. Downloads will run in the foreground.';
  }
  
  static String get secureStorageErrorMessage {
    return 'Secure storage is not fully supported on Windows. Using file-based storage instead.';
  }
  
  static String get sqliteErrorMessage {
    return 'SQLite may not work properly on Windows. Using alternative storage.';
  }
}
