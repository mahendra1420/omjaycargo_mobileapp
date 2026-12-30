import '../../data/shared_preference.dart';
import '../../helpers/app_url.dart';
import '../../network/api_client.dart';
import '../models/hrms_profile.dart';

/// Service integrating `GET /api/profile?email=...` from HRMS.
class HrmsProfileService {
  final ApiClient _apiClient;

  ApiClient get apiClient => _apiClient;

  HrmsProfileService({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  static bool _isApiSuccess(dynamic res) =>
      res is Map && (res['status'] == true || res['result'] == true);

  static String _apiMessage(dynamic res, String fallback) {
    if (res is Map && res['message'] != null) {
      final msg = res['message'].toString().trim();
      if (msg.isNotEmpty) return msg;
    }
    return fallback;
  }

  Future<HrmsProfile?> getProfile({String? email}) async {
    final resolvedEmail = (email ?? PreferenceManager.getEmail()).trim();
    if (resolvedEmail.isEmpty) return null;

    final res = await _apiClient.get(
      AppUrl.hrmsProfile,
      useToken: false,
      queryParameters: {'email': resolvedEmail},
    );

    if (res is Map && (res['status'] == false || res['result'] == false)) {
      throw Exception(_apiMessage(res, 'Failed to load profile.'));
    }

    if (_isApiSuccess(res) && res is Map && res['data'] is Map) {
      return HrmsProfile.fromJson(
        Map<String, dynamic>.from(res['data'] as Map),
      );
    }
    return null;
  }

  /// Fetches the HRMS profile for [email] and stores `data.user.id` when
  /// [persist] is true so staff HRMS APIs use the HRMS user ID instead of the
  /// login `source_staff_id`.
  Future<HrmsProfile?> resolveAndPersistHrmsUserId({
    String? email,
    bool persist = true,
  }) async {
    try {
      final profile = await getProfile(email: email);
      if (persist && profile != null && profile.user.id > 0) {
        await PreferenceManager.setHrmsUserId(profile.user.id);
      }
      return profile;
    } catch (_) {
      return null;
    }
  }
}
