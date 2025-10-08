import 'package:dio/dio.dart';
import '../api/auth_api.dart';
import '../models/login_request.dart';
import '../models/login_response.dart';
import '../models/user_profile_response.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/secure_storage_service.dart';

class AuthRepository {
  final AuthApi _authApi;

  AuthRepository({AuthApi? authApi})
      : _authApi = authApi ?? AuthApi(DioClient.instance.dio);

  Future<LoginResponse> login(String email, String password) async {
    try {
      final request = LoginRequest(email: email, password: password);
      final response = await _authApi.login(request);

      if (!response.success) {
        throw AuthException(response.message ?? 'Login failed');
      }

      // Store auth token and user email
      if (response.data.token != null) {
        DioClient.updateAuthToken(response.data.token!);
        await SecureStorageService.setAuthToken(response.data.token!);
        await SecureStorageService.write('user_email', email);
      }

      return response;
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        // Try to extract the actual error message from the response
        final responseData = e.response?.data;
        if (responseData is Map<String, dynamic> && responseData['message'] != null) {
          throw AuthException(responseData['message']);
        }
        throw AuthException('Invalid email or password');
      } else if (e.response?.statusCode == 422) {
        final responseData = e.response?.data;
        if (responseData is Map<String, dynamic> && responseData['message'] != null) {
          throw AuthException(responseData['message']);
        }
        throw AuthException('Validation error');
      } else {
        throw AuthException('Network error. Please try again.');
      }
    } catch (e) {
      if (e is AuthException) rethrow;
      throw AuthException('An unexpected error occurred. Please try again.');
    }
  }

  Future<void> logout() async {
    DioClient.updateAuthToken(null);
    await SecureStorageService.clearAll();
  }

  Future<bool> isAuthenticated() async {
    try {
      // Check if we have a stored token
      final token = await SecureStorageService.getAuthToken();
      if (token == null || token.isEmpty) {
        return false;
      }
      
      // Update Dio client with the stored token
      DioClient.updateAuthToken(token);
      
      // Verify the token is still valid by fetching user profile
      await getUserProfile();
      return true;
    } catch (e) {
      // Token is invalid or expired, clear it
      await logout();
      return false;
    }
  }

  Future<User> getUserProfile() async {
    try {
      final response = await _authApi.getUserProfile();
      if (!response.success) {
        throw AuthException('Failed to fetch user profile');
      }
      return response.data.user;
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        // Token is invalid or expired
        await logout();
        throw AuthException('Session expired. Please login again.');
      }
      throw AuthException('Failed to fetch user profile');
    } catch (e) {
      if (e is AuthException) rethrow;
      throw AuthException('Failed to fetch user profile');
    }
  }
}

class AuthException implements Exception {
  final String message;

  AuthException(this.message);

  @override
  String toString() => 'AuthException: $message';
}