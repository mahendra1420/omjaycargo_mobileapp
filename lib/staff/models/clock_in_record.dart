import 'dart:convert';

/// Staff attendance clock-in / clock-out entry.
class ClockInRecord {
  final String uid;
  final String employeeId;
  final String employeeName;
  final DateTime clockedAt;
  final DateTime? clockOutAt;
  final bool hasClockIn;
  final String? dateKey;
  final String? status;
  final String? workingHours;
  final String? notes;

  const ClockInRecord({
    this.uid = '',
    required this.employeeId,
    required this.employeeName,
    required this.clockedAt,
    this.clockOutAt,
    this.hasClockIn = true,
    this.dateKey,
    this.status,
    this.workingHours,
    this.notes,
  });

  /// Calendar date associated with this attendance row (`dateKey` if valid,
  /// otherwise `clockedAt`).
  DateTime get displayDate {
    if (dateKey != null && dateKey!.trim().isNotEmpty) {
      final datePart = dateKey!.trim().split('T').first.split(' ').first;
      final match =
          RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(datePart);
      if (match != null) {
        return DateTime(
          int.parse(match.group(1)!),
          int.parse(match.group(2)!),
          int.parse(match.group(3)!),
        );
      }
    }
    return DateTime(clockedAt.year, clockedAt.month, clockedAt.day);
  }

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'employeeId': employeeId,
        'employeeName': employeeName,
        'clockedAt': clockedAt.toIso8601String(),
        if (clockOutAt != null) 'clockOutAt': clockOutAt!.toIso8601String(),
        'hasClockIn': hasClockIn,
        if (dateKey != null) 'dateKey': dateKey,
        if (status != null) 'status': status,
        if (workingHours != null) 'workingHours': workingHours,
        if (notes != null) 'notes': notes,
      };

  factory ClockInRecord.fromJson(Map<String, dynamic> json) {
    final rawDateKey = (json['dateKey'] ??
            json['date_key'] ??
            json['date'] ??
            json['attendance_date'])
        ?.toString();

    String? nestedName;
    final employeeObj = json['employee'] ?? json['user'];
    if (employeeObj is Map) {
      nestedName = (employeeObj['name'] ?? employeeObj['customer_name'])?.toString();
    }

    final rawName = (json['employeeName'] ??
            json['employee_name'] ??
            nestedName ??
            json['name'] ??
            '')
        .toString();

    final explicitClockIn = json['clockedAt'] ??
        json['clocked_at'] ??
        json['clock_in_at'] ??
        json['clock_in'] ??
        json['clock_in_time'] ??
        json['check_in_at'] ??
        json['check_in'] ??
        json['check_in_time'] ??
        json['in_time'];

    final parsedExplicitIn =
        _parseDateTime(explicitClockIn, dateHint: rawDateKey);
    final rawHasClockIn = json['hasClockIn'];
    final hasClockIn = rawHasClockIn is bool
        ? rawHasClockIn
        : parsedExplicitIn != null;

    final fallbackDate = _parseCalendarDate(rawDateKey) ??
        _parseDateTime(json['created_at'], dateHint: rawDateKey) ??
        DateTime.now();

    final rawClockOut = json['clockOutAt'] ??
        json['clock_out_at'] ??
        json['clock_out'] ??
        json['clock_out_time'] ??
        json['check_out_at'] ??
        json['check_out'] ??
        json['check_out_time'] ??
        json['out_time'];

    return ClockInRecord(
      uid: (json['uid'] ?? json['user_id'] ?? json['staff_id'] ?? '').toString(),
      employeeId: (json['employeeId'] ??
              json['employee_id'] ??
              json['user_id'] ??
              json['staff_id'] ??
              '')
          .toString(),
      employeeName: rawName,
      clockedAt: parsedExplicitIn ?? fallbackDate,
      clockOutAt: _parseDateTime(rawClockOut, dateHint: rawDateKey),
      hasClockIn: hasClockIn,
      dateKey: rawDateKey,
      status: json['status']?.toString(),
      workingHours:
          (json['working_hours'] ?? json['total_hours'] ?? json['workingHours'])
              ?.toString(),
      notes: json['notes']?.toString(),
    );
  }

  static DateTime? _parseCalendarDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final datePart = raw.trim().split('T').first.split(' ').first;
    final match = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(datePart);
    if (match != null) {
      return DateTime(
        int.parse(match.group(1)!),
        int.parse(match.group(2)!),
        int.parse(match.group(3)!),
      );
    }
    return DateTime.tryParse(raw.trim());
  }

  factory ClockInRecord.fromFirestoreMap(Map<String, dynamic> map) =>
      ClockInRecord.fromJson(map);

  static DateTime? _parseDateTime(dynamic value, {String? dateHint}) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
    if (value is! String) return null;

    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;

    final parsed = DateTime.tryParse(trimmed);
    if (parsed != null) return parsed.isUtc ? parsed.toLocal() : parsed;

    // Combine standalone wall-clock times (e.g. "10:48", "09:30:00",
    // "1:21 PM") with the record's calendar date, including ISO date strings
    // such as "2026-12-16T00:00:00.000000Z".
    final baseDate = _parseCalendarDate(dateHint) ?? DateTime.now();

    final m24 = RegExp(r'^(\d{1,2}):(\d{2})(?::(\d{2})(?:\.\d+)?)?$')
        .firstMatch(trimmed);
    if (m24 != null) {
      final hour = int.parse(m24.group(1)!);
      final minute = int.parse(m24.group(2)!);
      final second = m24.group(3) != null ? int.parse(m24.group(3)!) : 0;
      if (hour >= 0 &&
          hour <= 23 &&
          minute >= 0 &&
          minute <= 59 &&
          second >= 0 &&
          second <= 59) {
        return DateTime(
          baseDate.year,
          baseDate.month,
          baseDate.day,
          hour,
          minute,
          second,
        );
      }
    }

    final m12 = RegExp(r'^(\d{1,2}):(\d{2})(?::(\d{2}))?\s*([AaPp][Mm])$')
        .firstMatch(trimmed);
    if (m12 != null) {
      var hour = int.parse(m12.group(1)!);
      final minute = int.parse(m12.group(2)!);
      final second = m12.group(3) != null ? int.parse(m12.group(3)!) : 0;
      final isPm = m12.group(4)!.toUpperCase() == 'PM';
      if (hour >= 1 &&
          hour <= 12 &&
          minute >= 0 &&
          minute <= 59 &&
          second >= 0 &&
          second <= 59) {
        if (isPm && hour != 12) {
          hour += 12;
        } else if (!isPm && hour == 12) {
          hour = 0;
        }
        return DateTime(
          baseDate.year,
          baseDate.month,
          baseDate.day,
          hour,
          minute,
          second,
        );
      }
    }

    return null;
  }

  static List<ClockInRecord> listFromJson(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return [];
    return decoded
        .whereType<Map>()
        .map((e) => ClockInRecord.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  static String listToJson(List<ClockInRecord> records) =>
      jsonEncode(records.map((r) => r.toJson()).toList());
}
