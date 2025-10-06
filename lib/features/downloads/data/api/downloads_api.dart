import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';
import '../models/download_response.dart';

part 'downloads_api.g.dart';

@RestApi()
abstract class DownloadsApi {
  factory DownloadsApi(Dio dio, {String baseUrl}) = _DownloadsApi;

  @GET('/api/v1/downloads')
  Future<DownloadResponse> getDownloads({
    @Header('Authorization') required String authorization,
    @Header('Accept') String accept = 'application/json',
    @Header('Content-Type') String contentType = 'application/json',
  });
}
