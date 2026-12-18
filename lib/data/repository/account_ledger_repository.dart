import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:omjaycargo/data/models/account_ledger_model.dart';
import '../../network/api_client.dart';
import '../../helpers/app_url.dart';

class AccountLedgerRepository {
  final ApiClient _apiClient;

  AccountLedgerRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  /// Converts `dd-MM-yyyy` (UI display format) to `yyyy-MM-dd` expected by the API.
  static String formatApiDate(String input) {
    final trimmed = input.trim();
    final dmyMatch = RegExp(r'^(\d{2})-(\d{2})-(\d{4})$').firstMatch(trimmed);
    if (dmyMatch != null) {
      return '${dmyMatch.group(3)}-${dmyMatch.group(2)}-${dmyMatch.group(1)}';
    }
    return trimmed;
  }

  /// Requests the customer account ledger PDF using `application/x-www-form-urlencoded`
  /// and `yyyy-MM-dd` dates matching the backend endpoint contract.
  Future<AccountLedgerResponse> accountLedger(
    String customerId,
    String fromDate,
    String toDate,
  ) async {
    final body = {
      "customer_id": customerId,
      "from_date": formatApiDate(fromDate),
      "to_date": formatApiDate(toDate),
    };

    final response = await _apiClient.post(
      AppUrl.accountLedger,
      body,
      contentType: Headers.formUrlEncodedContentType,
    );

    // ✅ Some APIs return a string — handle that safely
    if (response is String) {
      try {
        final decoded = jsonDecode(response);
        return AccountLedgerResponse.fromJson(decoded);
      } catch (e) {
        throw Exception("Invalid JSON response: $response");
      }
    } else if (response is Map<String, dynamic>) {
      return AccountLedgerResponse.fromJson(response);
    } else {
      throw Exception("Unexpected response type: ${response.runtimeType}");
    }
  }
}
