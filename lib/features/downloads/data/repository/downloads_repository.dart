import 'package:dio/dio.dart';
import '../api/downloads_api.dart';
import '../models/download_response.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/secure_storage_service.dart';
import 'dart:io';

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
      final dio = DioClient.instance.dio;
     // const baseUrl = 'https://dev-streaming.openzippers.com';
      const baseUrl = 'https://openzippers.com';
      const path = '/api/v1/ozvault';
      final res = await dio.get(
        '$baseUrl$path',
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
            'Accept': 'application/json',
          },
        ),
      );

      // Map the new response shape to existing models used by UI
      final List<dynamic> items = res.data['data'] as List<dynamic>;
      final mapped = items.map((j) {
        final Map<String, dynamic> m = j as Map<String, dynamic>;
        final String postType = (m['post_type'] ?? '').toString();
        final String? imageUrl = m['image'] as String?;
        String? fileUrl;
        if (postType == 'audio') fileUrl = m['audio_url'] as String?;
        else if (postType == 'video') fileUrl = m['video_url'] as String?;
        else if (postType == 'literature') fileUrl = m['literature_url'] as String?;
        // For 'post' images, keep fileUrl null

        final String priceStr = (m['price'] ?? '0').toString();
        final String time = (m['time'] ?? '').toString();
        final bool isFree = priceStr == '0' || priceStr == '0.00';
        final String metaLabel = isFree
            ? 'Free${time.isNotEmpty ? ' • $time' : ''}'
            : '\$' + priceStr + (time.isNotEmpty ? ' • $time' : '');

        return DownloadItem(
          id: m['id'] as int,
          transactableId: m['post_id'] as int,
          transactable: Transactable(
            id: m['post_id'] as int,
            title: (m['title'] ?? '').toString(),
            postType: postType,
            imageUrl: imageUrl,
            fileUrl: fileUrl,
            duration: metaLabel, // reuse for price/time display
          ),
        );
      }).toList();

      return DownloadResponse(
        success: true,
        data: DownloadData(downloads: mapped),
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        throw Exception('Authentication required');
      } else if (e.response?.statusCode == 403) {
        throw Exception('Access forbidden');
      } else if (e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          e.error is SocketException) {
        throw Exception('Offline: showing your downloaded library');
      } else {
        throw Exception('Failed to fetch downloads: ${e.message}');
      }
    } catch (e) {
      throw Exception('Failed to fetch downloads: $e');
    }
  }

  Future<void> clearAllDownloads() async {
    try {
      // For now, just clear the download progress state
      // In a real implementation, this would delete actual downloaded files
      // and clear the database
      print('Clearing all downloads - placeholder implementation');
    } catch (e) {
      throw Exception('Failed to clear downloads: $e');
    }
  }
}
