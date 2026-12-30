import 'package:intl/intl.dart';

import '../../data/shared_preference.dart';
import '../../helpers/app_url.dart';
import '../../network/api_client.dart';
import '../../network/api_exception.dart';
import '../models/clock_in_record.dart';
import '../models/employee.dart';
import '../models/location_history.dart';
import 'face_match_service.dart';
import 'storage_service.dart';

enum AttendanceSubmitStatus {
  recorded,
  alreadyCompleted,
  notClockedIn,
}

class AttendanceSubmitResult {
  final AttendanceSubmitStatus status;
  final ClockInRecord? record;
  final String? message;

  const AttendanceSubmitResult({
    required this.status,
    this.record,
    this.message,
  });
}

/// Staff data service bridging the OmJayCargo HRMS REST endpoints (`face-data`,
/// `attendance/clock-in`, `attendance/clock-out`, `attendance/location`,
/// `attendance/location-history`, `attendance/history`) with local
/// [StorageService] caching and login session metadata.
class FirestoreService {
  final ApiClient _apiClient;
  final StorageService _storage;
  final bool useRemoteApi;

  FirestoreService({
    ApiClient? apiClient,
    StorageService? storage,
    this.useRemoteApi = true,
  })  : _apiClient = apiClient ?? ApiClient(),
        _storage = storage ?? StorageService();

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

  static bool _isSessionUserUid(String uid) {
    if (!PreferenceManager.getIsUserLoggedIn()) return false;
    final cleanUid = uid.trim();
    if (cleanUid.isEmpty) return false;
    final hrmsId = PreferenceManager.getHrmsUserId();
    final loginId = PreferenceManager.getUserId();
    return (hrmsId > 0 && hrmsId.toString() == cleanUid) ||
        (loginId > 0 && loginId.toString() == cleanUid);
  }

  Employee _sessionSeedEmployee(
    String uid, {
    Map<String, List<double>>? embeddings,
  }) {
    final isSessionUser = _isSessionUserUid(uid);
    final name = isSessionUser ? PreferenceManager.getFirstName() : '';
    final email = isSessionUser ? PreferenceManager.getEmail() : '';
    final mobile = isSessionUser ? PreferenceManager.getPhoneNumber() : '';

    return Employee(
      uid: uid,
      id: uid,
      name: name.isNotEmpty ? name : 'Staff',
      email: email.isNotEmpty ? email : null,
      mobileNo: mobile.isNotEmpty ? mobile : null,
      embeddings: embeddings ?? const {},
      registeredAt: DateTime.now(),
    );
  }

  /// Fetches the employee profile and face embeddings for [uid].
  Future<Employee?> getEmployeeByUid(String uid) async {
    if (useRemoteApi) {
      try {
        final res = await _apiClient.get(
          AppUrl.faceDataByUser(_parseId(uid)),
          useToken: false,
        );
        if (_isApiSuccess(res) && res is Map && res['data'] is Map) {
          final parsed = Employee.fromJson(
            Map<String, dynamic>.from(res['data'] as Map),
            documentId: uid,
          );
          final sessionSeed = _sessionSeedEmployee(uid);
          final canonicalId = int.tryParse(uid.trim()) != null
              ? uid.trim()
              : (parsed.id.isNotEmpty ? parsed.id : uid);
          final merged = parsed.copyWith(
            uid: uid,
            id: canonicalId,
            name: (parsed.name == 'Staff' && sessionSeed.name != 'Staff')
                ? sessionSeed.name
                : parsed.name,
            email: parsed.email ?? sessionSeed.email,
            mobileNo: parsed.mobileNo ?? sessionSeed.mobileNo,
          );
          await _upsertLocalEmployee(merged);
          return merged;
        }
        if (res is Map && res['status'] == false) {
          final seed = _sessionSeedEmployee(uid);
          if (_isSessionUserUid(uid)) {
            await _upsertLocalEmployee(seed);
            return seed;
          }
        }
      } on ApiException catch (e) {
        if (e.statusCode == 404) {
          // HRMS returns 404 when the staff user has not enrolled face data yet.
          final local = await _findLocal(uid);
          if (_isSessionUserUid(uid)) {
            final emptyProfile =
                _sessionSeedEmployee(uid, embeddings: const {});
            await _upsertLocalEmployee(emptyProfile);
            return emptyProfile;
          }
          return local?.copyWith(embeddings: const {});
        }
        rethrow;
      }
    }

    final localEmployees = await _storage.loadEmployees();
    for (final emp in localEmployees) {
      if (emp.uid == uid || emp.id == uid) {
        return emp;
      }
    }

    if (_isSessionUserUid(uid)) {
      final seeded = _sessionSeedEmployee(uid);
      await _upsertLocalEmployee(seeded);
      return seeded;
    }

    return null;
  }

  /// Saves or overwrites the employee profile and normalized face embeddings.
  Future<void> saveEmployeeProfile({
    required String uid,
    required String employeeId,
    required String name,
    required Map<String, List<double>> embeddings,
  }) async {
    final normalizedEmbeddings = <String, List<double>>{
      for (final entry in embeddings.entries)
        entry.key: FaceMatchService.l2Normalize(entry.value),
    };

    if (useRemoteApi) {
      final res = await _apiClient.post(
        AppUrl.faceDataSave,
        {
          'user_id': _parseId(uid),
          'embeddings': normalizedEmbeddings,
        },
        useToken: false,
      );
      if (res is Map && (res['status'] == false || res['result'] == false)) {
        throw Exception(_apiMessage(res, 'Failed to save face data.'));
      }
    }

    final existing =
        await _findLocal(uid) ?? await _findLocal(employeeId.trim());
    final updated = Employee(
      uid: uid,
      id: employeeId.trim(),
      name: name.trim(),
      email: existing?.email ??
          (_isSessionUserUid(uid) ? PreferenceManager.getEmail() : null),
      mobileNo: existing?.mobileNo ??
          (_isSessionUserUid(uid) ? PreferenceManager.getPhoneNumber() : null),
      embeddings: normalizedEmbeddings,
      registeredAt: existing?.registeredAt ?? DateTime.now(),
    );
    await _upsertLocalEmployee(updated);
  }

  /// Updates only the face embeddings for an existing employee [uid].
  Future<void> updateEmployeeEmbeddings({
    required String uid,
    required Map<String, List<double>> embeddings,
  }) async {
    final existing = await getEmployeeByUid(uid);
    final normalizedEmbeddings = <String, List<double>>{
      for (final entry in embeddings.entries)
        entry.key: FaceMatchService.l2Normalize(entry.value),
    };

    if (useRemoteApi) {
      final res = await _apiClient.post(
        AppUrl.faceDataSave,
        {
          'user_id': _parseId(uid),
          'embeddings': normalizedEmbeddings,
        },
        useToken: false,
      );
      if (res is Map && (res['status'] == false || res['result'] == false)) {
        throw Exception(_apiMessage(res, 'Failed to update face embeddings.'));
      }
    }

    if (existing != null) {
      await _upsertLocalEmployee(
        existing.copyWith(embeddings: normalizedEmbeddings),
      );
    }
  }

  /// Deletes the employee's local cached profile and embeddings for [uid].
  Future<void> deleteEmployeeProfile(String uid) async {
    final employees = await _storage.loadEmployees();
    employees.removeWhere((e) => e.uid == uid || e.id == uid);
    await _storage.saveEmployees(employees);
  }

  /// Formats a calendar date key (`yyyy-MM-dd`).
  static String formatDateKey(DateTime dateTime) =>
      DateFormat('yyyy-MM-dd').format(dateTime);

  /// Records a clock-in via `POST /api/attendance/clock-in` including current
  /// GPS coordinates and resolved address when provided.
  Future<AttendanceSubmitResult> submitClockIn({
    required String uid,
    required String employeeId,
    required String employeeName,
    double? latitude,
    double? longitude,
    String? address,
    DateTime? now,
  }) async {
    final currentTime = now ?? DateTime.now();
    final dateKey = formatDateKey(currentTime);
    final targetId = employeeId.trim().isNotEmpty ? employeeId.trim() : uid;

    if (useRemoteApi) {
      try {
        final payload = <String, dynamic>{
          'employee_id': _parseId(targetId),
          if (latitude != null) 'latitude': latitude,
          if (longitude != null) 'longitude': longitude,
          if (address != null && address.trim().isNotEmpty)
            'address': address.trim(),
        };
        final res = await _apiClient.post(
          AppUrl.attendanceClockIn,
          payload,
          useToken: false,
        );
        final msg = _apiMessage(res, 'Clocked in successfully.');
        if (_isApiSuccess(res)) {
          final data = (res is Map) ? res['data'] : null;
          final record = data is Map
              ? ClockInRecord.fromJson({
                  ...Map<String, dynamic>.from(data),
                  'uid': uid,
                  if (!data.containsKey('employee_id')) 'employee_id': targetId,
                  if (!data.containsKey('employee_name'))
                    'employee_name': employeeName,
                })
              : ClockInRecord(
                  uid: uid,
                  employeeId: targetId,
                  employeeName: employeeName,
                  clockedAt: currentTime,
                  dateKey: dateKey,
                  clockInLatitude: latitude,
                  clockInLongitude: longitude,
                  clockInAddress: address,
                );
          if (res is Map && res['already_clocked_in'] == true) {
            return AttendanceSubmitResult(
              status: AttendanceSubmitStatus.alreadyCompleted,
              record: record,
              message: msg,
            );
          }
          await _storage
              .saveClockIns([record, ...await _storage.loadClockIns()]);
          return AttendanceSubmitResult(
            status: AttendanceSubmitStatus.recorded,
            record: record,
            message: msg,
          );
        }

        if (msg.toLowerCase().contains('already')) {
          return AttendanceSubmitResult(
            status: AttendanceSubmitStatus.alreadyCompleted,
            record: ClockInRecord(
              uid: uid,
              employeeId: targetId,
              employeeName: employeeName,
              clockedAt: currentTime,
              dateKey: dateKey,
            ),
            message: msg,
          );
        }
        throw Exception(msg);
      } on ApiException catch (e) {
        if (e.message.toLowerCase().contains('already')) {
          return AttendanceSubmitResult(
            status: AttendanceSubmitStatus.alreadyCompleted,
            record: ClockInRecord(
              uid: uid,
              employeeId: targetId,
              employeeName: employeeName,
              clockedAt: currentTime,
              dateKey: dateKey,
            ),
            message: e.message,
          );
        }
        rethrow;
      }
    }

    final existing = await _storage.tryClockIn(
      uid: uid,
      employeeId: targetId,
      employeeName: employeeName,
      now: currentTime,
    );
    if (existing != null) {
      return AttendanceSubmitResult(
        status: AttendanceSubmitStatus.alreadyCompleted,
        record: existing,
      );
    }
    return AttendanceSubmitResult(
      status: AttendanceSubmitStatus.recorded,
      record: ClockInRecord(
        uid: uid,
        employeeId: targetId,
        employeeName: employeeName,
        clockedAt: currentTime,
        dateKey: dateKey,
        clockInLatitude: latitude,
        clockInLongitude: longitude,
        clockInAddress: address,
      ),
    );
  }

  /// Legacy compatibility wrapper returning `null` on new clock-in or the
  /// existing [ClockInRecord] if already clocked in today.
  Future<ClockInRecord?> tryClockIn({
    required String uid,
    required String employeeId,
    required String employeeName,
    DateTime? now,
  }) async {
    final result = await submitClockIn(
      uid: uid,
      employeeId: employeeId,
      employeeName: employeeName,
      now: now,
    );
    if (result.status == AttendanceSubmitStatus.alreadyCompleted) {
      return result.record;
    }
    return null;
  }

  /// Records a clock-out via `POST /api/attendance/clock-out` including current
  /// GPS coordinates and resolved address when provided.
  Future<AttendanceSubmitResult> submitClockOut({
    required String uid,
    required String employeeId,
    required String employeeName,
    double? latitude,
    double? longitude,
    String? address,
    DateTime? now,
  }) async {
    final currentTime = now ?? DateTime.now();
    final dateKey = formatDateKey(currentTime);
    final targetId = employeeId.trim().isNotEmpty ? employeeId.trim() : uid;

    if (useRemoteApi) {
      try {
        final payload = <String, dynamic>{
          'employee_id': _parseId(targetId),
          if (latitude != null) 'latitude': latitude,
          if (longitude != null) 'longitude': longitude,
          if (address != null && address.trim().isNotEmpty)
            'address': address.trim(),
        };
        final res = await _apiClient.post(
          AppUrl.attendanceClockOut,
          payload,
          useToken: false,
        );
        final msg = _apiMessage(res, 'Clocked out successfully.');
        if (_isApiSuccess(res)) {
          final data = (res is Map) ? res['data'] : null;
          final parsed = data is Map
              ? ClockInRecord.fromJson({
                  ...Map<String, dynamic>.from(data),
                  'uid': uid,
                  if (!data.containsKey('employee_id')) 'employee_id': targetId,
                  if (!data.containsKey('employee_name'))
                    'employee_name': employeeName,
                })
              : null;
          final record = parsed == null
              ? ClockInRecord(
                  uid: uid,
                  employeeId: targetId,
                  employeeName: employeeName,
                  clockedAt: currentTime,
                  clockOutAt: currentTime,
                  dateKey: dateKey,
                  clockOutLatitude: latitude,
                  clockOutLongitude: longitude,
                  clockOutAddress: address,
                )
              : ClockInRecord(
                  uid: parsed.uid,
                  employeeId: parsed.employeeId,
                  employeeName: parsed.employeeName.isNotEmpty
                      ? parsed.employeeName
                      : employeeName,
                  clockedAt: parsed.clockedAt,
                  clockOutAt: parsed.clockOutAt ?? currentTime,
                  hasClockIn: parsed.hasClockIn,
                  dateKey: parsed.dateKey ?? dateKey,
                  status: parsed.status,
                  workingHours: parsed.workingHours,
                  totalDistanceKm: parsed.totalDistanceKm,
                  notes: parsed.notes,
                  clockInLatitude: parsed.clockInLatitude,
                  clockInLongitude: parsed.clockInLongitude,
                  clockInAddress: parsed.clockInAddress,
                  clockOutLatitude: parsed.clockOutLatitude ?? latitude,
                  clockOutLongitude: parsed.clockOutLongitude ?? longitude,
                  clockOutAddress: parsed.clockOutAddress ?? address,
                );
          return AttendanceSubmitResult(
            status: AttendanceSubmitStatus.recorded,
            record: record,
            message: msg,
          );
        }

        final lower = msg.toLowerCase();
        if (lower.contains('already')) {
          return AttendanceSubmitResult(
            status: AttendanceSubmitStatus.alreadyCompleted,
            message: msg,
          );
        }
        if (lower.contains('not clock') ||
            lower.contains('no clock') ||
            lower.contains('clock in first') ||
            lower.contains('not found')) {
          return AttendanceSubmitResult(
            status: AttendanceSubmitStatus.notClockedIn,
            message: msg,
          );
        }
        throw Exception(msg);
      } on ApiException catch (e) {
        final lower = e.message.toLowerCase();
        if (lower.contains('already')) {
          return AttendanceSubmitResult(
            status: AttendanceSubmitStatus.alreadyCompleted,
            message: e.message,
          );
        }
        if (lower.contains('not clock') ||
            lower.contains('no clock') ||
            lower.contains('clock in first') ||
            lower.contains('not found')) {
          return AttendanceSubmitResult(
            status: AttendanceSubmitStatus.notClockedIn,
            message: e.message,
          );
        }
        rethrow;
      }
    }

    return AttendanceSubmitResult(
      status: AttendanceSubmitStatus.recorded,
      record: ClockInRecord(
        uid: uid,
        employeeId: targetId,
        employeeName: employeeName,
        clockedAt: currentTime,
        clockOutAt: currentTime,
        dateKey: dateKey,
        clockOutLatitude: latitude,
        clockOutLongitude: longitude,
        clockOutAddress: address,
      ),
    );
  }

  /// Sends a GPS breadcrumb via `POST /api/attendance/location`.
  Future<void> submitLocationUpdate({
    required String employeeId,
    required double latitude,
    required double longitude,
    required String address,
    DateTime? recordedAt,
  }) async {
    final targetId = employeeId.trim();
    if (targetId.isEmpty) {
      throw Exception('Missing employee ID for location update.');
    }
    final cleanAddress = address.trim().isNotEmpty
        ? address.trim()
        : '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';
    final timestamp =
        DateFormat('yyyy-MM-dd HH:mm:ss').format(recordedAt ?? DateTime.now());
    final res = await _apiClient.post(
      AppUrl.attendanceLocation,
      {
        'employee_id': _parseId(targetId),
        'latitude': latitude,
        'longitude': longitude,
        'address': cleanAddress,
        'recorded_at': timestamp,
      },
      useToken: false,
    );
    if (res is Map && (res['status'] == false || res['result'] == false)) {
      throw Exception(_apiMessage(res, 'Failed to send location update.'));
    }
  }

  /// Loads daily GPS route & total distance covered from
  /// `GET /api/attendance/location-history/{employeeId}?date=YYYY-MM-DD`.
  Future<DailyLocationHistory> loadDailyLocationHistory(
    String employeeId, {
    required String date,
  }) async {
    final targetId = employeeId.trim();
    if (targetId.isEmpty) {
      throw Exception('Missing employee ID for location history.');
    }
    final res = await _apiClient.get(
      AppUrl.attendanceLocationHistory(_parseId(targetId)),
      useToken: false,
      queryParameters: {'date': date},
    );
    if (res is Map && (res['status'] == false || res['result'] == false)) {
      throw Exception(
        _apiMessage(res, 'Failed to load daily location history.'),
      );
    }
    if (res is Map) {
      return DailyLocationHistory.fromJson(
        Map<String, dynamic>.from(res),
        fallbackDate: date,
      );
    }
    return DailyLocationHistory.empty(date);
  }

  /// Loads all attendance records for [uid] from `GET /api/attendance/history/{id}`,
  /// sorted newest first.
  Future<List<ClockInRecord>> loadClockInsNewestFirst(String uid) async {
    if (useRemoteApi) {
      final res = await _apiClient.get(
        AppUrl.attendanceHistory(_parseId(uid)),
        useToken: false,
      );
      if (res is Map && (res['status'] == true || res['result'] == true)) {
        final rawData = res['data'];
        if (rawData is List) {
          final fallbackName = _isSessionUserUid(uid) &&
                  PreferenceManager.getFirstName().isNotEmpty
              ? PreferenceManager.getFirstName()
              : 'Staff';
          final records = rawData.whereType<Map>().map((e) {
            final map = Map<String, dynamic>.from(e);
            final parsed = ClockInRecord.fromJson(map);
            if (parsed.employeeName.isNotEmpty) return parsed;
            return ClockInRecord(
              uid: parsed.uid.isNotEmpty ? parsed.uid : uid,
              employeeId:
                  parsed.employeeId.isNotEmpty ? parsed.employeeId : uid,
              employeeName: fallbackName,
              clockedAt: parsed.clockedAt,
              clockOutAt: parsed.clockOutAt,
              hasClockIn: parsed.hasClockIn,
              dateKey: parsed.dateKey,
              status: parsed.status,
              workingHours: parsed.workingHours,
              totalDistanceKm: parsed.totalDistanceKm,
              notes: parsed.notes,
              clockInLatitude: parsed.clockInLatitude,
              clockInLongitude: parsed.clockInLongitude,
              clockInAddress: parsed.clockInAddress,
              clockOutLatitude: parsed.clockOutLatitude,
              clockOutLongitude: parsed.clockOutLongitude,
              clockOutAddress: parsed.clockOutAddress,
            );
          }).toList();
          records.sort((a, b) {
            final dateCmp = b.displayDate.compareTo(a.displayDate);
            return dateCmp != 0 ? dateCmp : b.clockedAt.compareTo(a.clockedAt);
          });
          return records;
        }
        return [];
      }
      if (res is Map && res['status'] == false) {
        throw Exception(_apiMessage(res, 'Failed to load attendance history.'));
      }
    }

    final all = await _storage.loadClockInsNewestFirst();
    return all.where((r) => r.uid == uid || r.employeeId == uid).toList();
  }

  Future<Employee?> _findLocal(String uidOrId) async {
    final employees = await _storage.loadEmployees();
    for (final emp in employees) {
      if (emp.uid == uidOrId || emp.id == uidOrId) return emp;
    }
    return null;
  }

  Future<void> _upsertLocalEmployee(Employee employee) async {
    final employees = await _storage.loadEmployees();
    final idx = employees.indexWhere(
      (e) => e.uid == employee.uid || e.id == employee.id,
    );
    if (idx >= 0) {
      employees[idx] = employee;
    } else {
      employees.add(employee);
    }
    await _storage.saveEmployees(employees);
  }
}
