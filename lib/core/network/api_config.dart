import '../secrets.dart';

abstract final class ApiConfig {
  static const baseUrl = Secrets.apiBaseUrl;
  static const timeout = Duration(seconds: 15);
}
