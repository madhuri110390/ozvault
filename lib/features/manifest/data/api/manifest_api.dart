import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';
import '../models/download_item.dart';

part 'manifest_api.g.dart';

@RestApi()
abstract class ManifestApi {
  factory ManifestApi(Dio dio, {String baseUrl}) = _ManifestApi;

  @GET('/api/v1/downloads')
  Future<List<DownloadItem>> getDownloads({
    @Query('since') String? since,
    @Query('cursor') String? cursor,
  });
}