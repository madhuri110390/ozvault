import 'package:dio/dio.dart';
import '../api/auth_api.dart';
import '../models/login_request.dart';
import '../models/login_response.dart';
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
        throw AuthException(response.message);
      }

      // Store auth token and user email
      DioClient.updateAuthToken(response.data.token);
      await SecureStorageService.setAuthToken(response.data.token);
      await SecureStorageService.write('user_email', email);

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
    // Check if we have a token in the Dio client
    final token = DioClient.instance.dio.options.headers['Authorization'];
    return token != null && token.toString().isNotEmpty;
  }
}

class AuthException implements Exception {
  final String message;

  AuthException(this.message);

  @override
  String toString() => 'AuthException: $message';
}