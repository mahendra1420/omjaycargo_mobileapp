import 'package:dio/dio.dart';
import '../data/shared_preference.dart';
import '../helpers/app_url.dart';
import 'api_exception.dart';

class ApiClient {
  final Dio _dio;

  ApiClient({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: AppUrl.baseURL,
                connectTimeout: const Duration(seconds: 15),
                sendTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 60), // ⏳ increased timeout
                headers: {
                  'Content-Type': 'application/json',
                  'Accept': 'application/json',
                },
              ),
            );

  Future<Map<String, dynamic>> _buildHeaders(bool useToken) async {
    final requestHeaders = Map<String, dynamic>.from(_dio.options.headers);
    if (useToken) {
      final token = await PreferenceManager.getAccessToken();
      if (token.isNotEmpty) {
        requestHeaders['Authorization'] = 'Bearer $token';
      } else {
        print('⚠️ No token found in SharedPreferences');
      }
    }
    return requestHeaders;
  }

  String _resolveUrl(String endpoint) => endpoint.startsWith('http')
      ? endpoint
      : '${_dio.options.baseUrl}$endpoint';

  Future<dynamic> get(
    String endpoint, {
    bool useToken = true,
    Map<String, dynamic>? queryParameters,
    int retries = 2,
    Duration? sendTimeout,
    Duration? receiveTimeout,
  }) async {
    try {
      final requestHeaders = await _buildHeaders(useToken);
      final requestUrl = _resolveUrl(endpoint);
      final loggedUrl = (queryParameters != null && queryParameters.isNotEmpty)
          ? Uri.parse(requestUrl)
              .replace(
                queryParameters: queryParameters.map(
                  (k, v) => MapEntry(k, v.toString()),
                ),
              )
              .toString()
          : requestUrl;

      print('🟦 [API REQUEST]');
      print('➡️ GET URL: $loggedUrl');
      print('🧾 Headers: $requestHeaders');

      final Response response = await _sendWithRetry(
        endpoint,
        method: 'GET',
        queryParameters: queryParameters,
        retries: retries,
        options: Options(
          headers: requestHeaders,
          sendTimeout: sendTimeout,
          receiveTimeout: receiveTimeout,
        ),
      );

      print('🟩 [API RESPONSE]');
      print('✅ Status Code: ${response.statusCode}');
      print('📥 Data: ${response.data}');

      return response.data;
    } on DioException catch (e) {
      print('🟥 [API ERROR]');
      print('❌ Type: ${e.type}');
      print('📄 Message: ${e.message}');
      print('📤 Request URL: ${e.requestOptions.uri}');
      if (e.response != null) {
        print('📥 Response: ${e.response?.data}');
      }

      throw ApiException.fromDioError(e);
    }
  }

  Future<dynamic> post(String endpoint, dynamic data, {bool useToken = true}) async {
    try {
      final requestHeaders = await _buildHeaders(useToken);
      final requestUrl = _resolveUrl(endpoint);

      print('🟦 [API REQUEST]');
      print('➡️ URL: $requestUrl');
      print('🧾 Headers: $requestHeaders');
      print('📦 Body: $data');

      Response response = await _sendWithRetry(
        endpoint,
        method: 'POST',
        data: data,
        options: Options(headers: requestHeaders),
      );

      print('🟩 [API RESPONSE]');
      print('✅ Status Code: ${response.statusCode}');
      print('📥 Data: ${response.data}');

      return response.data;
    } on DioException catch (e) {
      print('🟥 [API ERROR]');
      print('❌ Type: ${e.type}');
      print('📄 Message: ${e.message}');
      print('📤 Request URL: ${e.requestOptions.uri}');
      if (e.response != null) {
        print('📥 Response: ${e.response?.data}');
      }

      throw ApiException.fromDioError(e);
    }
  }

  Future<Response> _sendWithRetry(
    String endpoint, {
    required String method,
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    int retries = 2,
  }) async {
    int attempt = 0;
    while (true) {
      try {
        if (method == 'GET') {
          return await _dio.get(
            endpoint,
            queryParameters: queryParameters,
            options: options,
          );
        }
        return await _dio.post(endpoint, data: data, options: options);
      } on DioException catch (e) {
        if (e.type == DioExceptionType.receiveTimeout ||
            e.type == DioExceptionType.connectionTimeout) {
          attempt++;
          if (attempt <= retries) {
            print('⚠️ Timeout occurred. Retrying... ($attempt/$retries)');
            await Future.delayed(const Duration(seconds: 2)); // wait before retry
            continue;
          }
        }
        rethrow;
      }
    }
  }
}
