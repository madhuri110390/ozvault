import 'package:dio/dio.dart';
import '../api/downloads_api.dart';
import '../models/download_response.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/secure_storage_service.dart';

class DownloadsRepository {
  final DownloadsApi _downloadsApi;
  String? _customToken;

  DownloadsRepository() 
    : _downloadsApi = DownloadsApi(DioClient.instance.dio);

  // Method to set a custom token for downloads API
  void setCustomToken(String token) {
    _customToken = token;
  }

  // Method to clear custom token
  void clearCustomToken() {
    _customToken = null;
  }

  Future<DownloadResponse> getDownloads() async {
    try {
      // Use custom token if set, otherwise try secure storage
      final token = _customToken ?? await SecureStorageService.getAuthToken();
      if (token == null) {
        throw Exception('No authentication token found');
      }

      final response = await _downloadsApi.getDownloads(
        authorization: 'Bearer $token',
      );
      return response;
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        throw Exception('Authentication required');
      } else if (e.response?.statusCode == 403) {
        throw Exception('Access forbidden');
      } else {
        throw Exception('Failed to fetch downloads: ${e.message}');
      }
    } catch (e) {
      throw Exception('Failed to fetch downloads: $e');
    }
  }
}
