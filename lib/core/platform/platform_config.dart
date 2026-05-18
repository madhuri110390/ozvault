import 'dart:io';
import 'package:flutter/foundation.dart';

class PlatformConfig {
  static bool get isAndroid => !kIsWeb && Platform.isAndroid;
  static bool get isIOS => !kIsWeb && Platform.isIOS;
  static bool get isWindows => !kIsWeb && Platform.isWindows;
  static bool get isMacOS => !kIsWeb && Platform.isMacOS;
  static bool get isLinux => !kIsWeb && Platform.isLinux;
  static bool get isWeb => kIsWeb;
  static bool get isMobile => isAndroid || isIOS;
  static bool get isDesktop => isWindows || isMacOS || isLinux;

  // Platform-specific configurations
  static String get appName {
    if (isWeb) return 'OZ Vault Web';
    if (isAndroid) return 'OZ Vault Android';
    if (isIOS) return 'OZ Vault iOS';
    if (isWindows) return 'OZ Vault Windows';
    if (isMacOS) return 'OZ Vault macOS';
    if (isLinux) return 'OZ Vault Linux';
    return 'OZ Vault';
  }

  // Platform-specific storage paths
  static String get storagePath {
    if (isWeb) return '/oz_vault_storage';
    if (isAndroid) return '/storage/emulated/0/Android/data/com.ozvault.app/files';
    if (isIOS) return '/Documents/OZVault';
    if (isWindows) return '%LOCALAPPDATA%/OZVault';
    if (isMacOS) return '~/Library/Application Support/OZVault';
    if (isLinux) return '~/.local/share/ozvault';
    return './ozvault_storage';
  }

  // Platform-specific download configurations
  static bool get supportsBackgroundDownloads {
    if (isWeb) return false;
    if (isAndroid) return true;
    if (isIOS) return true;
    if (isWindows) return false; // Will use foreground downloads
    if (isMacOS) return false;
    if (isLinux) return false;
    return false;
  }

  // Platform-specific security features
  static bool get supportsSecureStorage {
    if (isWeb) return false; // Use IndexedDB instead
    return true;
  }

  static bool get supportsFileEncryption {
    if (isWeb) return false; // Limited file system access
    return true;
  }

  // Platform-specific UI configurations
  static double get defaultWindowWidth {
    if (isWeb) return 1200;
    if (isMobile) return 400;
    return 1280;
  }

  static double get defaultWindowHeight {
    if (isWeb) return 800;
    if (isMobile) return 800;
    return 720;
  }

  // Platform-specific media player configurations
  static bool get supportsNativeVideoPlayer {
    if (isWeb) return false; // Use web video player
    return true;
  }

  static bool get supportsNativeAudioPlayer {
    if (isWeb) return false; // Use web audio player
    return true;
  }

  // Platform-specific network configurations
  static Map<String, String> get defaultHttpHeaders {
    final headers = <String, String>{
      'User-Agent': 'OZ-Vault-App/1.0',
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };

    if (isWeb) {
     // headers['Origin'] = 'https://dev-streaming.openzippers.com';
    //  headers['Origin']= 'https://dev-streaming.openzippers.com/playlists';
      headers['Origin']= 'https://openzippers.com/api/v1/playlists';
    }

    return headers;
  }

  // Platform-specific debug configurations
  static bool get enableDebugLogging {
    if (kDebugMode) return true;
    if (isWeb) return false; // Disable in production web
    return false;
  }

  // Platform-specific feature flags
  static bool get enableScreenshotProtection {
    if (isWeb) return false; // Not possible on web
    if (isMobile) return true;
    return false; // Desktop platforms handle this differently
  }

  static bool get enableBiometricAuth {
    if (isWeb) return false;
    if (isMobile) return true;
    return false; // Desktop platforms may support this
  }
}
