import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:crypto/crypto.dart';

class WindowsSecureStorage {
  static const String _storageFileName = 'ozvault_secure_storage.dat';
  static const String _keyFileName = 'ozvault_key.dat';
  
  static String? _storagePath;
  static String? _keyPath;
  static Map<String, String>? _cache;
  
  static Future<void> _initialize() async {
    if (_storagePath != null) return;
    
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final ozvaultDir = Directory(path.join(appDir.path, 'OZVault'));
      
      if (!await ozvaultDir.exists()) {
        await ozvaultDir.create(recursive: true);
      }
      
      _storagePath = path.join(ozvaultDir.path, _storageFileName);
      _keyPath = path.join(ozvaultDir.path, _keyFileName);
      
      await _loadFromDisk();
    } catch (e) {
      if (kDebugMode) {
        print('WindowsSecureStorage initialization error: $e');
      }
      // Fallback to temp directory
      final tempDir = Directory.systemTemp;
      _storagePath = path.join(tempDir.path, _storageFileName);
      _keyPath = path.join(tempDir.path, _keyFileName);
      _cache = <String, String>{};
    }
  }
  
  static Future<void> _loadFromDisk() async {
    try {
      final file = File(_storagePath!);
      if (await file.exists()) {
        final content = await file.readAsString();
        if (content.isNotEmpty) {
          final decoded = base64Decode(content);
          final decrypted = _decrypt(decoded);
          _cache = Map<String, String>.from(jsonDecode(decrypted));
        } else {
          _cache = <String, String>{};
        }
      } else {
        _cache = <String, String>{};
      }
    } catch (e) {
      if (kDebugMode) {
        print('WindowsSecureStorage load error: $e');
      }
      _cache = <String, String>{};
    }
  }
  
  static Future<void> _saveToDisk() async {
    try {
      if (_storagePath == null) await _initialize();
      
      final content = jsonEncode(_cache);
      final encrypted = _encrypt(content);
      final encoded = base64Encode(encrypted);
      
      final file = File(_storagePath!);
      await file.writeAsString(encoded);
    } catch (e) {
      if (kDebugMode) {
        print('WindowsSecureStorage save error: $e');
      }
    }
  }
  
  static String _encrypt(String data) {
    // Simple XOR encryption for Windows (not production-grade)
    final key = _getOrCreateKey();
    final bytes = utf8.encode(data);
    final encrypted = <int>[];
    
    for (int i = 0; i < bytes.length; i++) {
      encrypted.add(bytes[i] ^ key[i % key.length]);
    }
    
    return String.fromCharCodes(encrypted);
  }
  
  static String _decrypt(String encrypted) {
    // Simple XOR decryption for Windows
    final key = _getOrCreateKey();
    final bytes = utf8.encode(encrypted);
    final decrypted = <int>[];
    
    for (int i = 0; i < bytes.length; i++) {
      decrypted.add(bytes[i] ^ key[i % key.length]);
    }
    
    return String.fromCharCodes(decrypted);
  }
  
  static List<int> _getOrCreateKey() {
    try {
      final keyFile = File(_keyPath!);
      if (keyFile.existsSync()) {
        final keyContent = keyFile.readAsStringSync();
        return base64Decode(keyContent);
      } else {
        // Generate new key
        final key = List.generate(32, (index) => DateTime.now().millisecondsSinceEpoch % 256);
        keyFile.writeAsStringSync(base64Encode(key));
        return key;
      }
    } catch (e) {
      // Fallback key
      return utf8.encode('ozvault_default_key_2024').take(32).toList();
    }
  }
  
  // Public API
  static Future<String?> read(String key) async {
    await _initialize();
    return _cache?[key];
  }
  
  static Future<void> write(String key, String value) async {
    await _initialize();
    _cache?[key] = value;
    await _saveToDisk();
  }
  
  static Future<void> delete(String key) async {
    await _initialize();
    _cache?.remove(key);
    await _saveToDisk();
  }
  
  static Future<void> deleteAll() async {
    await _initialize();
    _cache?.clear();
    await _saveToDisk();
  }
  
  static Future<bool> containsKey(String key) async {
    await _initialize();
    return _cache?.containsKey(key) ?? false;
  }
  
  static Future<Map<String, String>> readAll() async {
    await _initialize();
    return Map<String, String>.from(_cache ?? {});
  }
}
