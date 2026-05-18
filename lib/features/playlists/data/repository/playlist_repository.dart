import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';

import '../api/playlist_api.dart';
import '../models/playlist_model.dart';
import '../../../../core/network/dio_client.dart';

final playlistRepositoryProvider = Provider((ref) {
  return PlaylistRepository(
    PlaylistApi(DioClient.instance.dio),
  );
});

class PlaylistRepository {
  final PlaylistApi _api;

  PlaylistRepository(this._api);

  static const String cacheBox = 'playlist_cache';
  static const String cacheKey = 'playlists';

  Future<List<PlaylistModel>> getPlaylists() async {
    final box = await Hive.openBox(cacheBox);

    try {
      // API CALL
      final playlists = await _api.getPlaylists();

      // SAVE CACHE
      final jsonList = playlists.map((e) => e.toJson()).toList();

      await box.put(
        cacheKey,
        jsonEncode(jsonList),
      );

      return playlists;
    } catch (e) {
      // LOAD CACHE WHEN API FAILS

      final cachedData = box.get(cacheKey);

      if (cachedData != null) {
        final List decoded = jsonDecode(cachedData);

        return decoded
            .map((e) => PlaylistModel.fromJson(e))
            .toList();
      }

      rethrow;
    }
  }
}