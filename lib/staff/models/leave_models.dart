/// Leave type definition returned by `GET /api/leave-types`.
class LeaveType {
  final int id;
  final String name;
  final String description;
  final int maxDaysPerYear;
  final bool isPaid;
  final String color;
  final String status;

  const LeaveType({
    required this.id,
    required this.name,
    this.description = '',
    required this.maxDaysPerYear,
    this.isPaid = true,
    this.color = '#3B82F6',
    this.status = 'active',
  });

  bool get isActive => status.trim().toLowerCase() == 'active';

  factory LeaveType.fromJson(Map<String, dynamic> json) {
    final rawPaid = json['is_paid'];
    final isPaid = rawPaid is bool
        ? rawPaid
        : (rawPaid?.toString() == '1' ||
            rawPaid?.toString().toLowerCase() == 'true');

    return LeaveType(
      id: int.tryParse((json['id'] ?? 0).toString()) ?? 0,
      name: (json['name'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      maxDaysPerYear:
          int.tryParse((json['max_days_per_year'] ?? 0).toString()) ?? 0,
      isPaid: isPaid,
      color: (json['color'] ?? '#3B82F6').toString(),
      status: (json['status'] ?? 'active').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'max_days_per_year': maxDaysPerYear,
        'is_paid': isPaid,
        'color': color,
        'status': status,
      };
}

/// Staff leave application entry returned by `GET /api/leave-applications/{id}`.
class LeaveApplication {
  final int? id;
  final String employeeId;
  final int leaveTypeId;
  final String? leaveTypeName;
  final String? leaveTypeColor;
  final bool? isPaid;
  final String startDate;
  final String endDate;
  final String reason;
  final String status;
  final int? daysCount;
  final String? remarks;
  final DateTime? createdAt;

  const LeaveApplication({
    this.id,
    required this.employeeId,
    required this.leaveTypeId,
    this.leaveTypeName,
    this.leaveTypeColor,
    this.isPaid,
    required this.startDate,
    required this.endDate,
    required this.reason,
    this.status = 'pending',
    this.daysCount,
    this.remarks,
    this.createdAt,
  });

  /// Parses calendar date (`yyyy-MM-dd`) without timezone shifting midnight-UTC strings.
  static DateTime? parseCalendarDate(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final datePart = trimmed.split('T').first.split(' ').first;
    final match = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(datePart);
    if (match != null) {
      return DateTime(
        int.parse(match.group(1)!),
        int.parse(match.group(2)!),
        int.parse(match.group(3)!),
      );
    }
    return DateTime.tryParse(trimmed);
  }

  DateTime? get startDateTime => parseCalendarDate(startDate);
  DateTime? get endDateTime => parseCalendarDate(endDate);

  factory LeaveApplication.fromJson(Map<String, dynamic> json) {
    String? typeName = (json['leave_type_name'] ?? json['type_name'])?.toString();
    String? typeColor = json['leave_type_color']?.toString();
    bool? isPaid;
    final leaveTypeObj = json['leave_type'];
    if (leaveTypeObj is Map) {
      typeName ??= leaveTypeObj['name']?.toString();
      typeColor ??= leaveTypeObj['color']?.toString();
      final rawPaid = leaveTypeObj['is_paid'];
      if (rawPaid is bool) {
        isPaid = rawPaid;
      } else if (rawPaid != null) {
        isPaid = rawPaid.toString() == '1' ||
            rawPaid.toString().toLowerCase() == 'true';
      }
    }

    final rawStart = (json['start_date'] ?? '').toString();
    final rawEnd = (json['end_date'] ?? '').toString();
    final startDt = parseCalendarDate(rawStart);
    final endDt = parseCalendarDate(rawEnd);

    String normalizeDate(String raw, DateTime? dt) {
      if (dt == null) return raw;
      final m = dt.month.toString().padLeft(2, '0');
      final d = dt.day.toString().padLeft(2, '0');
      return '${dt.year}-$m-$d';
    }

    int? days =
        int.tryParse((json['days'] ?? json['total_days'] ?? '').toString());
    if (days == null &&
        startDt != null &&
        endDt != null &&
        !endDt.isBefore(startDt)) {
      days = endDt.difference(startDt).inDays + 1;
    }

    return LeaveApplication(
      id: int.tryParse((json['id'] ?? '').toString()),
      employeeId: (json['employee_id'] ?? '').toString(),
      leaveTypeId: int.tryParse((json['leave_type_id'] ?? 0).toString()) ?? 0,
      leaveTypeName: typeName,
      leaveTypeColor: typeColor,
      isPaid: isPaid,
      startDate: normalizeDate(rawStart, startDt),
      endDate: normalizeDate(rawEnd, endDt),
      reason: (json['reason'] ?? '').toString(),
      status: (json['status'] ?? 'pending').toString(),
      daysCount: days,
      remarks: (json['manager_comments'] ??
              json['remarks'] ??
              json['admin_remark'])
          ?.toString(),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())?.toLocal()
          : null,
    );
  }
}
