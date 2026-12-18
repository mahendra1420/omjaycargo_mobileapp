import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:omjaycargo/data/models/barcode_model.dart';
import '../../helpers/app_url.dart';
import '../../network/api_client.dart';

/// Repository for searching customer complaint barcodes via `/customer/barcode`.
class BarcodeRepository {
  final ApiClient _apiClient;

  BarcodeRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  /// Searches barcodes using `POST /api/customer/barcode?search=<query>` with an empty JSON body.
  Future<BarcodeResponse> searchBarcode(String search) async {
    final trimmed = search.trim();
    final response = await _apiClient.post(
      AppUrl.barcode,
      '',
      contentType: Headers.jsonContentType,
      queryParameters: trimmed.isNotEmpty ? {'search': trimmed} : null,
    );

    if (response is String) {
      try {
        final decoded = jsonDecode(response);
        if (decoded is Map<String, dynamic>) {
          return BarcodeResponse.fromJson(decoded);
        }
        if (decoded is Map) {
          return BarcodeResponse.fromJson(Map<String, dynamic>.from(decoded));
        }
      } catch (e) {
        throw Exception('Invalid JSON response: $response');
      }
    } else if (response is Map<String, dynamic>) {
      return BarcodeResponse.fromJson(response);
    } else if (response is Map) {
      return BarcodeResponse.fromJson(Map<String, dynamic>.from(response));
    }

    throw Exception('Unexpected response type: ${response.runtimeType}');
  }
}
