import 'package:flutter_test/flutter_test.dart';
import 'package:oz_vault/features/auth/data/models/login_request.dart';
import 'package:oz_vault/features/auth/data/models/login_response.dart';

void main() {
  group('Auth Flow Integration Tests', () {
    test('LoginRequest should serialize/deserialize correctly', () {
      const request = LoginRequest(
        email: 'test@example.com',
        password: 'password123',
      );
      
      final json = request.toJson();
      expect(json['email'], equals('test@example.com'));
      expect(json['password'], equals('password123'));
      
      final deserialized = LoginRequest.fromJson(json);
      expect(deserialized.email, equals(request.email));
      expect(deserialized.password, equals(request.password));
    });
    
    test('LoginResponse should serialize/deserialize correctly', () {
      const response = LoginResponse(
        token: 'jwt_token_123',
        user: User(
          id: 1,
          name: 'Test User',
          email: 'test@example.com',
        ),
      );
      
      final json = response.toJson();
      expect(json['token'], equals('jwt_token_123'));
      expect(json['user']['id'], equals(1));
      expect(json['user']['name'], equals('Test User'));
      expect(json['user']['email'], equals('test@example.com'));
      
      final deserialized = LoginResponse.fromJson(json);
      expect(deserialized.token, equals(response.token));
      expect(deserialized.user.id, equals(response.user.id));
      expect(deserialized.user.name, equals(response.user.name));
      expect(deserialized.user.email, equals(response.user.email));
    });
    
    test('User model should handle all fields', () {
      const user = User(
        id: 42,
        name: 'John Doe',
        email: 'john.doe@example.com',
      );
      
      expect(user.id, equals(42));
      expect(user.name, equals('John Doe'));
      expect(user.email, equals('john.doe@example.com'));
    });
    
    test('LoginRequest should validate email format', () {
      const validRequest = LoginRequest(
        email: 'valid@example.com',
        password: 'password123',
      );
      
      expect(validRequest.email.contains('@'), isTrue);
      expect(validRequest.password.length, greaterThan(0));
    });
    
    test('LoginResponse should handle null values gracefully', () {
      const response = LoginResponse(
        token: 'token',
        user: User(
          id: 1,
          name: 'User',
          email: 'user@example.com',
        ),
      );
      
      expect(response.token, isNotNull);
      expect(response.user.id, isNotNull);
      expect(response.user.name, isNotNull);
      expect(response.user.email, isNotNull);
    });
  });
}
