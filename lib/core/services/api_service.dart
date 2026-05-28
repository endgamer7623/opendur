import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Dio HTTP client pre-configured for the OpenDur FastAPI backend.
///
/// Usage:
/// ```dart
/// final api = ApiService.instance;
/// final response = await api.get('/investments');
/// ```
class ApiService {
  ApiService._();

  static ApiService? _instance;
  static ApiService get instance => _instance ??= ApiService._();

  // Change this via --dart-define=API_BASE_URL=...
  static const String _baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:8000/api/v1',
  );

  late final Dio _dio = _buildDio();

  Dio _buildDio() {
    final dio = Dio(
      BaseOptions(
        baseUrl: _baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 90),
        headers: {'Content-Type': 'application/json'},
      ),
    );

    // ── Request interceptor — attach Firebase ID token ─────────────────────
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          try {
            final user = FirebaseAuth.instance.currentUser;
            if (user != null) {
              final token = await user.getIdToken();
              options.headers['Authorization'] = 'Bearer $token';
            }
          } catch (_) {}
          handler.next(options);
        },
        onError: (error, handler) {
          // Token refresh on 401
          if (error.response?.statusCode == 401) {
            // TODO: trigger sign-out or token refresh
          }
          handler.next(error);
        },
      ),
    );

    return dio;
  }

  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) => _dio.get(path, queryParameters: queryParameters);

  Future<Response<T>> post<T>(String path, {dynamic data}) =>
      _dio.post(path, data: data);

  Future<Response<T>> patch<T>(String path, {dynamic data}) =>
      _dio.patch(path, data: data);

  Future<Response<T>> delete<T>(String path) => _dio.delete(path);
}
