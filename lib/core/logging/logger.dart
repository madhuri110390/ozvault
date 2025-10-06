import 'package:flutter/foundation.dart';

class Logger {
  static void debug(String message, [Object? error, StackTrace? stackTrace]) {
    if (kDebugMode) {
      print('[DEBUG] $message');
      if (error != null) {
        print('[DEBUG] Error: $error');
      }
      if (stackTrace != null) {
        print('[DEBUG] StackTrace: $stackTrace');
      }
    }
  }
  
  static void info(String message) {
    if (kDebugMode) {
      print('[INFO] $message');
    }
  }
  
  static void warning(String message, [Object? error]) {
    if (kDebugMode) {
      print('[WARNING] $message');
      if (error != null) {
        print('[WARNING] Error: $error');
      }
    }
  }
  
  static void error(String message, [Object? error, StackTrace? stackTrace]) {
    print('[ERROR] $message');
    if (error != null) {
      print('[ERROR] Error: $error');
    }
    if (stackTrace != null) {
      print('[ERROR] StackTrace: $stackTrace');
    }
  }
  
  // Never log secrets or sensitive data
  static void secure(String message) {
    if (kDebugMode) {
      print('[SECURE] $message');
    }
  }
}
