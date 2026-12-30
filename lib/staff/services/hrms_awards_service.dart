import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../data/models/awards_model.dart';
import '../../helpers/app_url.dart';
import '../../network/api_client.dart';

/// Service integrating `GET https://hrms.luckyenterprise.co/api/awards` for the Staff module.
class HrmsAwardsService {
  static const Duration requestTimeout = Duration(seconds: 10);

  final ApiClient _apiClient;

  HrmsAwardsService({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  /// Fetches award banners and returns only items with a valid non-null
  /// `certificate_url`. Fails softly with an empty list if unavailable.
  Future<List<AwardItem>> fetchVisibleAwards() async {
    try {
      final raw = await _apiClient.get(
        AppUrl.awards,
        useToken: false,
        retries: 0,
        sendTimeout: requestTimeout,
        receiveTimeout: requestTimeout,
      );

      final Map<String, dynamic>? decoded;
      if (raw is String) {
        final parsed = jsonDecode(raw);
        decoded = parsed is Map<String, dynamic>
            ? parsed
            : (parsed is Map ? Map<String, dynamic>.from(parsed) : null);
      } else if (raw is Map<String, dynamic>) {
        decoded = raw;
      } else if (raw is Map) {
        decoded = Map<String, dynamic>.from(raw);
      } else {
        decoded = null;
      }

      if (decoded == null) return const [];
      final response = AwardsResponse.fromJson(decoded);
      if (response.status != true) return const [];
      return response.visibleAwards;
    } catch (e) {
      debugPrint('Failed to load staff award banners: $e');
      return const [];
    }
  }
}
