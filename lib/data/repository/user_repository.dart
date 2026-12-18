import 'dart:convert';

import 'package:dio/dio.dart';

import '../../network/api_client.dart';
import '../models/login_model.dart';
import '../../helpers/app_url.dart';

class UserRepository {
  final ApiClient _apiClient;

  UserRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  Future<LoginResponse> loginUser(String email, String password) async {
    final body = {
      "email": email,
      "password": password,
    };

    final data = await _apiClient.post(AppUrl.login, body, useToken: false);
    return LoginResponse.fromJson(_decodeMap(data));
  }

  /// Updates the customer's password via `POST /api/customer/change_password`.
  Future<ChangePasswordResponse> changePassword({
    required String customerId,
    required String password,
    required String confirmPassword,
  }) async {
    final response = await _apiClient.post(
      AppUrl.changePassword,
      {
        'customer_id': customerId.trim(),
        'password': password.trim(),
        'c_password': confirmPassword.trim(),
      },
      contentType: Headers.formUrlEncodedContentType,
    );
    return ChangePasswordResponse.fromJson(_decodeMap(response));
  }

  Map<String, dynamic> _decodeMap(dynamic response) {
    if (response is String) {
      final decoded = jsonDecode(response);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } else if (response is Map<String, dynamic>) {
      return response;
    } else if (response is Map) {
      return Map<String, dynamic>.from(response);
    }
    throw Exception('Unexpected response type: ${response.runtimeType}');
  }
}
