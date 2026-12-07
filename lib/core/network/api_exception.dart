import 'package:dio/dio.dart';

sealed class ApiException implements Exception {
  const ApiException(this.message);
  final String message;

  factory ApiException.fromDio(DioException error) {
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
      return const ApiTimeoutException();
    }
    final status = error.response?.statusCode;
    if (status != null) return ApiHttpException(status, error.message);
    return ApiNetworkException(error.message ?? 'Network request failed');
  }

  @override
  String toString() => '$runtimeType: $message';
}

final class ApiTimeoutException extends ApiException {
  const ApiTimeoutException() : super('The request timed out');
}

final class ApiNetworkException extends ApiException {
  const ApiNetworkException(super.message);
}

final class ApiHttpException extends ApiException {
  const ApiHttpException(this.statusCode, [String? detail])
    : super(detail ?? 'HTTP request failed with status $statusCode');
  final int statusCode;
}

final class ApiFormatException extends ApiException {
  const ApiFormatException(super.message);
}
