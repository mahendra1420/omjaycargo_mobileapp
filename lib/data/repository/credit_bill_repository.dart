import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:omjaycargo/data/models/credit_bill_model.dart';
import '../../network/api_client.dart';
import '../../helpers/app_url.dart';

class CreditBillRepository {
  final ApiClient _apiClient;

  CreditBillRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  /// Fetches customer credit bills using `application/x-www-form-urlencoded`
  /// matching the backend endpoint contract.
  Future<CreditBillListResponse> creditBillList(
    String customerId, {
    String? startDate,
    String? fromDate,
    String? billNo,
    String? pageNo,
  }) async {
    final resolvedPage =
        (pageNo != null && pageNo.trim().isNotEmpty) ? pageNo.trim() : '1';
    final body = {
      'customer_id': customerId.trim(),
      'start_date': startDate?.trim() ?? '',
      'from_date': fromDate?.trim() ?? '',
      'bill_no': billNo?.trim() ?? '',
      'page_no': resolvedPage,
    };

    final data = await _apiClient.post(
      AppUrl.creditBillList,
      body,
      contentType: Headers.formUrlEncodedContentType,
    );
    return CreditBillListResponse.fromJson(_decodeMap(data));
  }

  /// Generates and fetches the full invoice PDF URL via `POST /api/customer/credit_bill_invoice/{id}`.
  Future<CreditBillInvoiceResponse> getCreditBillInvoice(int billId) async {
    final data = await _apiClient.post(
      '${AppUrl.creditBillInvoice}/$billId',
      null,
      contentType: Headers.formUrlEncodedContentType,
    );
    return CreditBillInvoiceResponse.fromJson(_decodeMap(data));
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
