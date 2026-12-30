import 'package:intl/intl.dart';

import '../../helpers/app_url.dart';

double? _toDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim());
  return null;
}

int? _toInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

String? _cleanOpt(dynamic value) {
  final s = value?.toString().trim();
  return (s != null && s.isNotEmpty && s.toLowerCase() != 'null') ? s : null;
}

DateTime? _parseCalendarDate(dynamic value) {
  final raw = _cleanOpt(value);
  if (raw == null) return null;
  final datePart = raw.split('T').first.split(' ').first;
  final match = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(datePart);
  if (match != null) {
    return DateTime(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    );
  }
  return DateTime.tryParse(raw)?.toLocal();
}

DateTime? _parseDateTime(dynamic value) {
  final raw = _cleanOpt(value);
  if (raw == null) return null;
  final parsed = DateTime.tryParse(raw);
  return parsed?.toLocal();
}

/// Line item inside `earnings_breakdown` or `deductions_breakdown`.
class PayslipBreakdownItem {
  final String label;
  final double amount;

  const PayslipBreakdownItem({
    required this.label,
    required this.amount,
  });

  /// Handles both JSON objects (`{"Basic Salary": 54000, "PETROL": "0.00"}`)
  /// and PHP empty arrays (`[]`) or list-of-maps payloads.
  static List<PayslipBreakdownItem> parseList(dynamic raw) {
    if (raw == null) return const [];
    if (raw is Map) {
      return raw.entries
          .map(
            (e) => PayslipBreakdownItem(
              label: e.key.toString().trim(),
              amount: _toDouble(e.value) ?? 0.0,
            ),
          )
          .where((item) => item.label.isNotEmpty)
          .toList(growable: false);
    }
    if (raw is List) {
      final items = <PayslipBreakdownItem>[];
      for (final entry in raw) {
        if (entry is Map) {
          final label = _cleanOpt(
                entry['label'] ??
                    entry['name'] ??
                    entry['title'] ??
                    entry['component'] ??
                    entry['key'],
              ) ??
              '';
          final amount =
              _toDouble(entry['amount'] ?? entry['value'] ?? entry['total']) ??
                  0.0;
          if (label.isNotEmpty) {
            items.add(PayslipBreakdownItem(label: label, amount: amount));
          }
        }
      }
      return items;
    }
    return const [];
  }
}

/// Payroll run metadata returned inside `payroll_entry.payroll_run` on detail.
class PayrollRunSummary {
  final int? id;
  final String title;
  final String? payrollFrequency;
  final String? payPeriodStart;
  final String? payPeriodEnd;
  final String? payDate;
  final String? status;

  const PayrollRunSummary({
    this.id,
    required this.title,
    this.payrollFrequency,
    this.payPeriodStart,
    this.payPeriodEnd,
    this.payDate,
    this.status,
  });

  factory PayrollRunSummary.fromJson(Map<String, dynamic> json) {
    return PayrollRunSummary(
      id: _toInt(json['id']),
      title: _cleanOpt(json['title']) ?? '',
      payrollFrequency: _cleanOpt(json['payroll_frequency']),
      payPeriodStart: _cleanOpt(json['pay_period_start']),
      payPeriodEnd: _cleanOpt(json['pay_period_end']),
      payDate: _cleanOpt(json['pay_date']),
      status: _cleanOpt(json['status']),
    );
  }
}

/// Salary & attendance computation returned inside `payroll_entry`.
class PayrollEntry {
  final int? id;
  final int? payrollRunId;
  final int? employeeId;
  final double basicSalary;
  final double componentEarnings;
  final double personalExpenses;
  final double totalEarnings;
  final double totalDeductions;
  final double grossPay;
  final double netPay;
  final double overtimeAmount;
  final double perDaySalary;
  final double unpaidLeaveDeduction;
  final double workingDays;
  final double presentDays;
  final double fullPresentDays;
  final double halfDays;
  final double holidayDays;
  final double paidLeaveDays;
  final double unpaidLeaveDays;
  final double absentDays;
  final double lopDays;
  final double lopDeduction;
  final double effectivePaidDays;
  final double overtimeHours;
  final List<PayslipBreakdownItem> earningsBreakdown;
  final List<PayslipBreakdownItem> deductionsBreakdown;
  final String? notes;
  final PayrollRunSummary? payrollRun;

  const PayrollEntry({
    this.id,
    this.payrollRunId,
    this.employeeId,
    this.basicSalary = 0.0,
    this.componentEarnings = 0.0,
    this.personalExpenses = 0.0,
    this.totalEarnings = 0.0,
    this.totalDeductions = 0.0,
    this.grossPay = 0.0,
    this.netPay = 0.0,
    this.overtimeAmount = 0.0,
    this.perDaySalary = 0.0,
    this.unpaidLeaveDeduction = 0.0,
    this.workingDays = 0.0,
    this.presentDays = 0.0,
    this.fullPresentDays = 0.0,
    this.halfDays = 0.0,
    this.holidayDays = 0.0,
    this.paidLeaveDays = 0.0,
    this.unpaidLeaveDays = 0.0,
    this.absentDays = 0.0,
    this.lopDays = 0.0,
    this.lopDeduction = 0.0,
    this.effectivePaidDays = 0.0,
    this.overtimeHours = 0.0,
    this.earningsBreakdown = const [],
    this.deductionsBreakdown = const [],
    this.notes,
    this.payrollRun,
  });

  factory PayrollEntry.fromJson(Map<String, dynamic> json) {
    final rawRun = json['payroll_run'];
    return PayrollEntry(
      id: _toInt(json['id']),
      payrollRunId: _toInt(json['payroll_run_id']),
      employeeId: _toInt(json['employee_id']),
      basicSalary: _toDouble(json['basic_salary']) ?? 0.0,
      componentEarnings: _toDouble(json['component_earnings']) ?? 0.0,
      personalExpenses: _toDouble(json['personal_expenses']) ?? 0.0,
      totalEarnings: _toDouble(json['total_earnings']) ?? 0.0,
      totalDeductions: _toDouble(json['total_deductions']) ?? 0.0,
      grossPay: _toDouble(json['gross_pay']) ?? 0.0,
      netPay: _toDouble(json['net_pay']) ?? 0.0,
      overtimeAmount: _toDouble(json['overtime_amount']) ?? 0.0,
      perDaySalary: _toDouble(json['per_day_salary']) ?? 0.0,
      unpaidLeaveDeduction: _toDouble(json['unpaid_leave_deduction']) ?? 0.0,
      workingDays: _toDouble(json['working_days']) ?? 0.0,
      presentDays: _toDouble(json['present_days']) ?? 0.0,
      fullPresentDays: _toDouble(json['full_present_days']) ?? 0.0,
      halfDays: _toDouble(json['half_days']) ?? 0.0,
      holidayDays: _toDouble(json['holiday_days']) ?? 0.0,
      paidLeaveDays: _toDouble(json['paid_leave_days']) ?? 0.0,
      unpaidLeaveDays: _toDouble(json['unpaid_leave_days']) ?? 0.0,
      absentDays: _toDouble(json['absent_days']) ?? 0.0,
      lopDays: _toDouble(json['lop_days']) ?? 0.0,
      lopDeduction: _toDouble(json['lop_deduction']) ?? 0.0,
      effectivePaidDays: _toDouble(json['effective_paid_days']) ?? 0.0,
      overtimeHours: _toDouble(json['overtime_hours']) ?? 0.0,
      earningsBreakdown:
          PayslipBreakdownItem.parseList(json['earnings_breakdown']),
      deductionsBreakdown:
          PayslipBreakdownItem.parseList(json['deductions_breakdown']),
      notes: _cleanOpt(json['notes']),
      payrollRun: rawRun is Map
          ? PayrollRunSummary.fromJson(Map<String, dynamic>.from(rawRun))
          : null,
    );
  }
}

/// Basic employee info nested inside a payslip record.
class PayslipEmployee {
  final int? id;
  final String name;
  final String? email;

  const PayslipEmployee({
    this.id,
    required this.name,
    this.email,
  });

  factory PayslipEmployee.fromJson(Map<String, dynamic> json) {
    return PayslipEmployee(
      id: _toInt(json['id']),
      name: _cleanOpt(json['name']) ?? '',
      email: _cleanOpt(json['email']),
    );
  }
}

/// Staff salary slip returned by `GET /api/payroll/payslips/{employee_id}`
/// and `GET /api/payroll/payslips/{id}/detail`.
class PayslipRecord {
  static final NumberFormat _inrFormat = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );
  static final DateFormat _shortDateFormat = DateFormat('dd MMM yyyy');

  final int id;
  final int? payrollEntryId;
  final int? employeeId;
  final int? branchId;
  final String? officeAddress;
  final String? officePhone;
  final String payslipNumber;
  final String? payPeriodStart;
  final String? payPeriodEnd;
  final String? payDate;
  final String? filePath;
  final String? pdfUrl;
  final String status;
  final String? paymentMode;
  final DateTime? sentAt;
  final DateTime? downloadedAt;
  final DateTime? createdAt;
  final PayrollEntry? payrollEntry;
  final PayslipEmployee? employee;

  const PayslipRecord({
    required this.id,
    this.payrollEntryId,
    this.employeeId,
    this.branchId,
    this.officeAddress,
    this.officePhone,
    required this.payslipNumber,
    this.payPeriodStart,
    this.payPeriodEnd,
    this.payDate,
    this.filePath,
    this.pdfUrl,
    this.status = 'generated',
    this.paymentMode,
    this.sentAt,
    this.downloadedAt,
    this.createdAt,
    this.payrollEntry,
    this.employee,
  });

  DateTime? get payPeriodStartDate => _parseCalendarDate(payPeriodStart);
  DateTime? get payPeriodEndDate => _parseCalendarDate(payPeriodEnd);
  DateTime? get payDateValue => _parseCalendarDate(payDate);

  String get displayMonthTitle {
    final runTitle = payrollEntry?.payrollRun?.title.trim() ?? '';
    final start = payPeriodStartDate;
    if (runTitle.isNotEmpty) {
      if (start != null && !runTitle.contains('${start.year}')) {
        return '$runTitle ${start.year}';
      }
      return runTitle;
    }
    if (start != null) {
      return DateFormat('MMMM yyyy').format(start).toUpperCase();
    }
    return payslipNumber.isNotEmpty ? payslipNumber : 'Payslip #$id';
  }

  String get shortMonthRibbon {
    final start = payPeriodStartDate ?? payDateValue;
    if (start != null) {
      return DateFormat('MMM yyyy').format(start);
    }
    final runTitle = payrollEntry?.payrollRun?.title.trim() ?? '';
    if (runTitle.isNotEmpty) return runTitle;
    return '#$id';
  }

  String get formattedPayPeriod {
    final start = payPeriodStartDate;
    final end = payPeriodEndDate;
    if (start != null && end != null) {
      return '${_shortDateFormat.format(start)} - ${_shortDateFormat.format(end)}';
    }
    if (start != null) return _shortDateFormat.format(start);
    return '—';
  }

  String get formattedPayDate {
    final dt = payDateValue;
    if (dt != null) return _shortDateFormat.format(dt);
    return payDate ?? '—';
  }

  static String? _resolveUrl(String? rawValue, {bool storagePrefix = false}) {
    final raw = _cleanOpt(rawValue);
    if (raw == null) return null;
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
    if (storagePrefix) {
      return 'https://hrms.luckyenterprise.co/storage/$raw';
    }
    return 'https://hrms.luckyenterprise.co/$raw';
  }

  String? get resolvedFileUrl =>
      _resolveUrl(pdfUrl, storagePrefix: false) ??
      _resolveUrl(filePath, storagePrefix: true);

  String get downloadPdfUrl =>
      resolvedFileUrl ?? AppUrl.payrollPayslipPdf(id);

  String get suggestedPdfFileName {
    final cleanNum = payslipNumber.trim().replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    if (cleanNum.isNotEmpty) return 'payslip-$cleanNum.pdf';
    return 'payslip-$id.pdf';
  }

  PayslipRecord copyWith({
    String? filePath,
    String? pdfUrl,
    String? status,
  }) {
    return PayslipRecord(
      id: id,
      payrollEntryId: payrollEntryId,
      employeeId: employeeId,
      branchId: branchId,
      officeAddress: officeAddress,
      officePhone: officePhone,
      payslipNumber: payslipNumber,
      payPeriodStart: payPeriodStart,
      payPeriodEnd: payPeriodEnd,
      payDate: payDate,
      filePath: filePath ?? this.filePath,
      pdfUrl: pdfUrl ?? this.pdfUrl,
      status: status ?? this.status,
      paymentMode: paymentMode,
      sentAt: sentAt,
      downloadedAt: downloadedAt,
      createdAt: createdAt,
      payrollEntry: payrollEntry,
      employee: employee,
    );
  }

  static String formatAmount(double amount) => _inrFormat.format(amount);

  static String formatDays(double days) {
    if (days == days.roundToDouble()) {
      return days.toInt().toString();
    }
    return days.toStringAsFixed(1);
  }

  factory PayslipRecord.fromJson(Map<String, dynamic> json) {
    final rawEntry = json['payroll_entry'];
    final rawEmployee = json['employee'];

    return PayslipRecord(
      id: _toInt(json['id']) ?? 0,
      payrollEntryId: _toInt(json['payroll_entry_id']),
      employeeId: _toInt(json['employee_id']),
      branchId: _toInt(json['branch_id']),
      officeAddress: _cleanOpt(json['office_address']),
      officePhone: _cleanOpt(json['office_phone']),
      payslipNumber: _cleanOpt(json['payslip_number']) ?? '',
      payPeriodStart: _cleanOpt(json['pay_period_start']),
      payPeriodEnd: _cleanOpt(json['pay_period_end']),
      payDate: _cleanOpt(json['pay_date']),
      filePath: _cleanOpt(json['file_path']),
      pdfUrl: _cleanOpt(json['pdf_url']),
      status: _cleanOpt(json['status']) ?? 'generated',
      paymentMode: _cleanOpt(json['payment_mode']),
      sentAt: _parseDateTime(json['sent_at']),
      downloadedAt: _parseDateTime(json['downloaded_at']),
      createdAt: _parseDateTime(json['created_at']),
      payrollEntry: rawEntry is Map
          ? PayrollEntry.fromJson(Map<String, dynamic>.from(rawEntry))
          : null,
      employee: rawEmployee is Map
          ? PayslipEmployee.fromJson(Map<String, dynamic>.from(rawEmployee))
          : null,
    );
  }
}
