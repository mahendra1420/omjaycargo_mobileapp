/// Staff personal expense entry returned by
/// `GET /api/personal-expenses/{employee_id}`.
class PersonalExpense {
  final int? id;
  final String employeeId;
  final double amount;
  final String expenseFor;
  final String expenseDate;
  final String? notes;
  final String? billImage;
  final String status;
  final String? remarks;
  final DateTime? createdAt;

  const PersonalExpense({
    this.id,
    required this.employeeId,
    required this.amount,
    required this.expenseFor,
    required this.expenseDate,
    this.notes,
    this.billImage,
    this.status = 'pending',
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

  DateTime? get expenseDateTime => parseCalendarDate(expenseDate);

  String? get resolvedBillImageUrl {
    final raw = billImage?.trim();
    if (raw == null || raw.isEmpty) return null;
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return raw;
    }
    if (raw.startsWith('/storage/')) {
      return 'https://hrms.luckyenterprise.co$raw';
    }
    if (raw.startsWith('storage/')) {
      return 'https://hrms.luckyenterprise.co/$raw';
    }
    if (raw.startsWith('/')) {
      return 'https://hrms.luckyenterprise.co$raw';
    }
    return 'https://hrms.luckyenterprise.co/storage/$raw';
  }

  String get formattedAmount {
    if (amount == amount.roundToDouble()) {
      return '₹${amount.toInt()}';
    }
    return '₹${amount.toStringAsFixed(2)}';
  }

  factory PersonalExpense.fromJson(Map<String, dynamic> json) {
    final rawDate = (json['expense_date'] ?? '').toString();
    final dt = parseCalendarDate(rawDate);
    final normalizedDate = dt == null
        ? rawDate
        : '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

    final rawNotes = json['notes']?.toString().trim();
    final rawBill = (json['bill_image_url'] ??
            json['bill_image'] ??
            json['receipt_url'] ??
            json['attachment'])
        ?.toString()
        .trim();
    final rawRemarks = (json['manager_comments'] ??
            json['remarks'] ??
            json['admin_remark'] ??
            json['rejection_reason'])
        ?.toString()
        .trim();

    return PersonalExpense(
      id: int.tryParse((json['id'] ?? '').toString()),
      employeeId: (json['employee_id'] ?? json['user_id'] ?? '').toString(),
      amount: double.tryParse(
            (json['personal_expenses'] ?? json['amount'] ?? 0).toString(),
          ) ??
          0,
      expenseFor: (json['expense_for'] ?? '').toString(),
      expenseDate: normalizedDate,
      notes: (rawNotes != null && rawNotes.isNotEmpty) ? rawNotes : null,
      billImage: (rawBill != null && rawBill.isNotEmpty) ? rawBill : null,
      status: (json['status'] ?? 'pending').toString(),
      remarks: (rawRemarks != null && rawRemarks.isNotEmpty) ? rawRemarks : null,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())?.toLocal()
          : null,
    );
  }
}
