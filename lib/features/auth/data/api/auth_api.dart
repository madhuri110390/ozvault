import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';
import '../models/login_request.dart';
import '../models/login_response.dart';
import '../models/user_profile_response.dart';

part 'auth_api.g.dart';

@RestApi()
abstract class AuthApi {
  factory AuthApi(Dio dio, {String baseUrl}) = _AuthApi;

  @POST('/api/v1/login')
  Future<LoginResponse> login(@Body() LoginRequest request);

  @GET('/api/v1/user')
  Future<UserProfileResponse> getUserProfile();
}