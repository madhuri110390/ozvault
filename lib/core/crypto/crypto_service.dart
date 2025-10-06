import 'dart:convert';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../env/app_config.dart';
import '../logging/logger.dart';

class CryptoService {
  static const _storage = FlutterSecureStorage();
  static const _salt = AppConfig.cryptoSalt;
  
  // Derive user key from auth token using HKDF
  static Future<SecretKey> _deriveUserKey(String authToken) async {
    try {
      final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
      final inputKey = SecretKey(utf8.encode(authToken));
      final salt = utf8.encode(_salt);
      
      final derivedKey = await hkdf.deriveKey(
        secretKey: inputKey,
        nonce: salt,
      );
      
      return derivedKey;
    } catch (e) {
      Logger.error('Failed to derive user key', e);
      rethrow;
    }
  }
  
  // Get or derive user key for current session
  static Future<SecretKey> getUserKey(String authToken) async {
    try {
      // Check if we have a cached key for this session
      final cachedKey = await _storage.read(key: AppConfig.userKey);
      if (cachedKey != null) {
        return SecretKey(base64Decode(cachedKey));
      }
      
      // Derive new key
      final userKey = await _deriveUserKey(authToken);
      
      // Cache the key for this session
      final keyBytes = await userKey.extractBytes();
      await _storage.write(
        key: AppConfig.userKey,
        value: base64Encode(keyBytes),
      );
      
      return userKey;
    } catch (e) {
      Logger.error('Failed to get user key', e);
      rethrow;
    }
  }
  
  // Clear cached user key
  static Future<void> clearUserKey() async {
    await _storage.delete(key: AppConfig.userKey);
  }
  
  // Encrypt data with AES-GCM
  static Future<EncryptedData> encrypt(Uint8List data, SecretKey key) async {
    try {
      final algorithm = AesGcm.with256bits();
      final secretBox = await algorithm.encrypt(
        data,
        secretKey: key,
      );
      
      return EncryptedData(
        cipherText: Uint8List.fromList(secretBox.cipherText),
        nonce: Uint8List.fromList(secretBox.nonce),
        mac: Uint8List.fromList(secretBox.mac.bytes),
      );
    } catch (e) {
      Logger.error('Failed to encrypt data', e);
      rethrow;
    }
  }
  
  // Decrypt data with AES-GCM
  static Future<Uint8List> decrypt(EncryptedData encryptedData, SecretKey key) async {
    try {
      final algorithm = AesGcm.with256bits();
      final secretBox = SecretBox(
        encryptedData.cipherText,
        nonce: encryptedData.nonce,
        mac: encryptedData.mac,
      );
      
      final decryptedBytes = await algorithm.decrypt(secretBox, secretKey: key);
      return Uint8List.fromList(decryptedBytes);
    } catch (e) {
      Logger.error('Failed to decrypt data', e);
      rethrow;
    }
  }
  
  // Verify checksum
  static Future<bool> verifyChecksum(Uint8List data, String expectedChecksum) async {
    try {
      final hash = await Sha256().hash(data);
      final actualChecksum = base64Encode(hash.bytes);
      return actualChecksum == expectedChecksum;
    } catch (e) {
      Logger.error('Failed to verify checksum', e);
      return false;
    }
  }
  
  // Generate checksum for data
  static Future<String> generateChecksum(Uint8List data) async {
    try {
      final hash = await Sha256().hash(data);
      return base64Encode(hash.bytes);
    } catch (e) {
      Logger.error('Failed to generate checksum', e);
      rethrow;
    }
  }
}

class EncryptedData {
  final Uint8List cipherText;
  final Uint8List nonce;
  final Mac mac;
  
  const EncryptedData({
    required this.cipherText,
    required this.nonce,
    required this.mac,
  });
  
  // Serialize for storage
  Map<String, dynamic> toJson() {
    return {
      'cipherText': base64Encode(cipherText),
      'nonce': base64Encode(nonce),
      'mac': base64Encode(mac.bytes),
    };
  }
  
  // Deserialize from storage
  factory EncryptedData.fromJson(Map<String, dynamic> json) {
    return EncryptedData(
      cipherText: base64Decode(json['cipherText']),
      nonce: base64Decode(json['nonce']),
      mac: Mac(base64Decode(json['mac'])),
    );
  }
}
