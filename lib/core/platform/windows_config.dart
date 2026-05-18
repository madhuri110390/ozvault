import 'dart:io';
import 'package:flutter/foundation.dart';

class WindowsConfig {
  // Windows-specific configurations
  static bool get isWindows => !kIsWeb && Platform.isWindows;
  
  // Windows-specific storage configuration
  static String get windowsStoragePath {
    final appData = Platform.environment['LOCALAPPDATA'] ?? 
                   Platform.environment['APPDATA'] ?? 
                   'C:\\Users\\${Platform.environment['USERNAME'] ?? 'User'}\\AppData\\Local';
    return '$appData\\OZVault';
  }
  
  // Windows-specific download configuration
  static bool get supportsBackgroundDownloads => false; // Use foreground downloads on Windows
  
  // Windows-specific security configuration
  static bool get supportsSecureStorage => true;
  
  // Windows-specific media player configuration
  static bool get supportsNativeVideoPlayer => true;
  static bool get supportsNativeAudioPlayer => true;
  
  // Windows-specific network configuration
  static Map<String, String> get windowsHttpHeaders => {
    'User-Agent': 'OZ-Vault-Windows/1.0',
    'Accept': 'application/json',
    'Content-Type': 'application/json',
  };
  
  // Windows-specific debug configuration
  static bool get enableWindowsDebugLogging => kDebugMode;
  
  // Windows-specific feature flags
  static bool get enableScreenshotProtection => false; // Not implemented on Windows yet
  static bool get enableBiometricAuth => false; // Not implemented on Windows yet
  
  // Windows-specific window configuration
  static double get defaultWindowWidth => 1280;
  static double get defaultWindowHeight => 720;
  
  // Windows-specific file handling
  static String get tempDirectory => Directory.systemTemp.path;
  static String get documentsDirectory => Platform.environment['USERPROFILE'] ?? 'C:\\Users\\User';
}
