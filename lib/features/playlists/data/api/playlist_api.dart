import 'package:dio/dio.dart';
import '../../../../core/storage/secure_storage_service.dart';
import '../models/playlist_model.dart';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/playlist_model.dart';

class PlaylistApi {
  final Dio dio;

  PlaylistApi(this.dio);

  Future<List<PlaylistModel>> getPlaylists() async {

    final token = await SecureStorageService.getAuthToken();

    print("PLAYLIST TOKEN: $token");

    final res = await dio.get(
      'https://openzippers.com/api/v1/zippfans/playlists',
      options: Options(
        headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
      ),
    );

    final list = res.data['data']['playlists'] as List;

    return list.map((e) => PlaylistModel.fromJson(e)).toList();
  }
}