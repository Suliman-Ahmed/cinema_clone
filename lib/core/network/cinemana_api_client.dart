import 'package:dio/dio.dart';

import 'api_config.dart';
import 'api_exception.dart';

final class CinemanaApiClient {
  CinemanaApiClient({Dio? dio}) : _dio = dio ?? _createDio();

  final Dio _dio;

  static Dio _createDio() => Dio(
    BaseOptions(
      baseUrl: ApiConfig.baseUrl,
      connectTimeout: ApiConfig.timeout,
      receiveTimeout: ApiConfig.timeout,
      sendTimeout: ApiConfig.timeout,
      headers: const {
        'User-Agent': 'Flutter; CinemaClone 1.0.0; Mobile',
        'Accept': 'application/json',
      },
    ),
  );

  Future<Object?> get(
    String path, {
    Map<String, Object?>? queryParameters,
    bool cache = true,
  }) async {
    try {
      final response = await _dio.get<Object?>(
        path,
        queryParameters: queryParameters,
        options: Options(
          headers: {'Cache-Control': cache ? 'max-age=300' : 'no-cache'},
        ),
      );
      return response.data;
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }
}
