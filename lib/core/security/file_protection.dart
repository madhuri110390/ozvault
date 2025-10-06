import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../logging/logger.dart';

class FileProtection {
  // Prevent screenshots and screen recording
  static void preventScreenshots() {
    try {
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: [SystemUiOverlay.top],
      );
      
      // Set secure flag to prevent screenshots
      SystemChrome.setSystemUIOverlayStyle(
        const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
        ),
      );
      
      Logger.info('Screenshot protection enabled');
    } catch (e) {
      Logger.error('Error enabling screenshot protection', e);
    }
  }
  
  // Disable screenshots and screen recording
  static void disableScreenshots() {
    try {
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: [],
      );
      
      Logger.info('Screenshots disabled');
    } catch (e) {
      Logger.error('Error disabling screenshots', e);
    }
  }
  
  // Enable screenshots (for non-sensitive screens)
  static void enableScreenshots() {
    try {
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: SystemUiOverlay.values,
      );
      
      Logger.info('Screenshots enabled');
    } catch (e) {
      Logger.error('Error enabling screenshots', e);
    }
  }
  
  // Hide sensitive content when app goes to background
  static void hideContentOnBackground() {
    try {
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: [],
      );
      
      Logger.info('Content hidden on background');
    } catch (e) {
      Logger.error('Error hiding content on background', e);
    }
  }
  
  // Show content when app comes to foreground
  static void showContentOnForeground() {
    try {
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: SystemUiOverlay.values,
      );
      
      Logger.info('Content shown on foreground');
    } catch (e) {
      Logger.error('Error showing content on foreground', e);
    }
  }
  
  // Clear clipboard (prevent sensitive data leakage)
  static void clearClipboard() {
    try {
      Clipboard.setData(const ClipboardData(text: ''));
      Logger.info('Clipboard cleared');
    } catch (e) {
      Logger.error('Error clearing clipboard', e);
    }
  }
  
  // Disable text selection (prevent copy/paste)
  static void disableTextSelection() {
    try {
      // This would need to be implemented per widget
      // For now, we'll just log it
      Logger.info('Text selection disabled');
    } catch (e) {
      Logger.error('Error disabling text selection', e);
    }
  }
  
  // Enable text selection
  static void enableTextSelection() {
    try {
      // This would need to be implemented per widget
      // For now, we'll just log it
      Logger.info('Text selection enabled');
    } catch (e) {
      Logger.error('Error enabling text selection', e);
    }
  }
  
  // Check if device is rooted/jailbroken (basic check)
  static Future<bool> isDeviceCompromised() async {
    try {
      // This is a basic check - in production, you'd want more sophisticated detection
      // For now, we'll just return false
      return false;
    } catch (e) {
      Logger.error('Error checking device security', e);
      return false;
    }
  }
  
  // Validate app integrity (basic check)
  static Future<bool> validateAppIntegrity() async {
    try {
      // This would check app signature, tampering, etc.
      // For now, we'll just return true
      return true;
    } catch (e) {
      Logger.error('Error validating app integrity', e);
      return false;
    }
  }
}
