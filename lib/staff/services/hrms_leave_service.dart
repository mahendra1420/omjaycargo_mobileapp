import '../../data/shared_preference.dart';
import '../../helpers/app_url.dart';
import '../../network/api_client.dart';
import '../models/leave_models.dart';

/// Service integrating the HRMS Leave endpoints:
/// - `GET /api/leave-types`
/// - `POST /api/leave-types`
/// - `POST /api/leave-applications`
/// - `GET /api/leave-applications/{employee_id}`
class HrmsLeaveService {
  final ApiClient _apiClient;

  HrmsLeaveService({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  static dynamic _parseId(String raw) {
    final trimmed = raw.trim();
    return int.tryParse(trimmed) ?? trimmed;
  }

  static bool _isApiSuccess(dynamic res) =>
      res is Map && (res['status'] == true || res['result'] == true);

  static String _apiMessage(dynamic res, String fallback) {
    if (res is Map && res['message'] != null) {
      final msg = res['message'].toString().trim();
      if (msg.isNotEmpty) return msg;
    }
    return fallback;
  }

  static String _resolveEmail([String? explicit]) =>
      (explicit ?? PreferenceManager.getEmail()).trim();

  static Map<String, dynamic>? _emailQuery([String? explicit]) {
    final email = _resolveEmail(explicit);
    return email.isNotEmpty ? <String, dynamic>{'email': email} : null;
  }

  Future<List<LeaveType>> getLeaveTypes({String? email}) async {
    final res = await _apiClient.get(
      AppUrl.leaveTypes,
      useToken: false,
      queryParameters: _emailQuery(email),
    );
    if (_isApiSuccess(res) && res is Map && res['data'] is List) {
      return (res['data'] as List)
          .whereType<Map>()
          .map((e) => LeaveType.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    if (res is Map && res['status'] == false) {
      throw Exception(_apiMessage(res, 'Failed to load leave types.'));
    }
    return [];
  }

  Future<LeaveType?> createLeaveType({
    required String name,
    String description = '',
    required int maxDaysPerYear,
    required bool isPaid,
    String color = '#3B82F6',
    String status = 'active',
    String? email,
  }) async {
    final resolvedEmail = _resolveEmail(email);
    final res = await _apiClient.post(
      AppUrl.leaveTypes,
      {
        'name': name.trim(),
        'description': description.trim(),
        'max_days_per_year': maxDaysPerYear,
        'is_paid': isPaid,
        'color': color,
        'status': status,
        if (resolvedEmail.isNotEmpty) 'email': resolvedEmail,
      },
      useToken: false,
    );
    if (res is Map && (res['status'] == false || res['result'] == false)) {
      throw Exception(_apiMessage(res, 'Failed to create leave type.'));
    }
    if (res is Map && res['data'] is Map) {
      return LeaveType.fromJson(Map<String, dynamic>.from(res['data'] as Map));
    }
    return null;
  }

  Future<String> applyLeave({
    required String employeeId,
    String? email,
    required int leaveTypeId,
    required String startDate,
    required String endDate,
    required String reason,
  }) async {
    final resolvedEmail = (email ?? PreferenceManager.getEmail()).trim();
    final res = await _apiClient.post(
      AppUrl.leaveApplications,
      {
        'employee_id': _parseId(employeeId),
        'email': resolvedEmail,
        'leave_type_id': leaveTypeId,
        'start_date': startDate.trim(),
        'end_date': endDate.trim(),
        'reason': reason.trim(),
      },
      useToken: false,
    );
    if (res is Map && (res['status'] == false || res['result'] == false)) {
      throw Exception(_apiMessage(res, 'Failed to submit leave application.'));
    }
    return _apiMessage(res, 'Leave application submitted successfully.');
  }

  Future<List<LeaveApplication>> getLeaveApplications(
    String employeeId, {
    String? email,
  }) async {
    final res = await _apiClient.get(
      AppUrl.leaveApplicationsByEmployee(_parseId(employeeId)),
      useToken: false,
      queryParameters: _emailQuery(email),
    );
    if (_isApiSuccess(res) && res is Map && res['data'] is List) {
      final list = (res['data'] as List)
          .whereType<Map>()
          .map((e) => LeaveApplication.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      list.sort((a, b) {
        final aDate = a.createdAt ?? DateTime.tryParse(a.startDate) ?? DateTime(0);
        final bDate = b.createdAt ?? DateTime.tryParse(b.startDate) ?? DateTime(0);
        return bDate.compareTo(aDate);
      });
      return list;
    }
    if (res is Map && res['status'] == false) {
      throw Exception(_apiMessage(res, 'Failed to load leave applications.'));
    }
    return [];
  }
}
