import 'package:flutter_test/flutter_test.dart';
import 'package:cryptography/cryptography.dart';
import 'package:ozvault/core/crypto/crypto_service.dart';
import 'dart:typed_data';

void main() {
  group('CryptoService', () {
    const testData = 'Hello, OZ Vault!';
    const testToken = 'test_auth_token_12345';
    
    test('HKDF derivation should produce consistent results', () async {
      // Test HKDF derivation
      final userKey1 = await CryptoService.getUserKey(testToken);
      final userKey2 = await CryptoService.getUserKey(testToken);
      
      // Should produce the same key for the same token
      final key1Bytes = await userKey1.extractBytes();
      final key2Bytes = await userKey2.extractBytes();
      
      expect(key1Bytes, equals(key2Bytes));
      expect(key1Bytes.length, equals(32)); // 256 bits
    });
    
    test('AES-GCM encrypt/decrypt round-trip', () async {
      final userKey = await CryptoService.getUserKey(testToken);
      final data = Uint8List.fromList(testData.codeUnits);
      
      // Encrypt
      final encryptedData = await CryptoService.encrypt(data, userKey);
      
      // Verify encrypted data structure
      expect(encryptedData.cipherText, isNotNull);
      expect(encryptedData.nonce, isNotNull);
      expect(encryptedData.mac, isNotNull);
      expect(encryptedData.cipherText.length, greaterThan(0));
      expect(encryptedData.nonce.length, equals(12)); // AES-GCM nonce size
      
      // Decrypt
      final decryptedData = await CryptoService.decrypt(encryptedData, userKey);
      
      // Verify decryption
      expect(decryptedData, equals(data));
      expect(String.fromCharCodes(decryptedData), equals(testData));
    });
    
    test('Different tokens should produce different keys', () async {
      const token1 = 'token1';
      const token2 = 'token2';
      
      final key1 = await CryptoService.getUserKey(token1);
      final key2 = await CryptoService.getUserKey(token2);
      
      final key1Bytes = await key1.extractBytes();
      final key2Bytes = await key2.extractBytes();
      
      expect(key1Bytes, isNot(equals(key2Bytes)));
    });
    
    test('Checksum verification with known vector', () async {
      const testString = 'OZ Vault Test Data';
      final testBytes = Uint8List.fromList(testString.codeUnits);
      
      // Generate checksum
      final checksum = CryptoService.generateChecksum(testBytes);
      
      // Verify checksum
      final isValid = CryptoService.verifyChecksum(testBytes, checksum);
      expect(isValid, isTrue);
      
      // Test with wrong checksum
      final wrongChecksum = 'wrong_checksum';
      final isInvalid = CryptoService.verifyChecksum(testBytes, wrongChecksum);
      expect(isInvalid, isFalse);
    });
    
    test('Checksum should be consistent', () async {
      const testString = 'Consistent Test Data';
      final testBytes = Uint8List.fromList(testString.codeUnits);
      
      final checksum1 = CryptoService.generateChecksum(testBytes);
      final checksum2 = CryptoService.generateChecksum(testBytes);
      
      expect(checksum1, equals(checksum2));
    });
    
    test('Encrypted data serialization/deserialization', () async {
      final userKey = await CryptoService.getUserKey(testToken);
      final data = Uint8List.fromList(testData.codeUnits);
      
      // Encrypt
      final encryptedData = await CryptoService.encrypt(data, userKey);
      
      // Serialize
      final json = encryptedData.toJson();
      
      // Deserialize
      final deserializedData = EncryptedData.fromJson(json);
      
      // Verify structure
      expect(deserializedData.cipherText, equals(encryptedData.cipherText));
      expect(deserializedData.nonce, equals(encryptedData.nonce));
      expect(deserializedData.mac.bytes, equals(encryptedData.mac.bytes));
      
      // Verify decryption still works
      final decryptedData = await CryptoService.decrypt(deserializedData, userKey);
      expect(decryptedData, equals(data));
    });
    
    test('Empty data encryption/decryption', () async {
      final userKey = await CryptoService.getUserKey(testToken);
      final emptyData = Uint8List(0);
      
      // Encrypt
      final encryptedData = await CryptoService.encrypt(emptyData, userKey);
      
      // Decrypt
      final decryptedData = await CryptoService.decrypt(encryptedData, userKey);
      
      expect(decryptedData, equals(emptyData));
    });
    
    test('Large data encryption/decryption', () async {
      final userKey = await CryptoService.getUserKey(testToken);
      final largeData = Uint8List(1024 * 1024); // 1MB
      
      // Fill with test data
      for (int i = 0; i < largeData.length; i++) {
        largeData[i] = i % 256;
      }
      
      // Encrypt
      final encryptedData = await CryptoService.encrypt(largeData, userKey);
      
      // Decrypt
      final decryptedData = await CryptoService.decrypt(encryptedData, userKey);
      
      expect(decryptedData, equals(largeData));
    });
  });
}
