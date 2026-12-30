import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../helpers/app_url.dart';
import '../../network/api_client.dart';
import '../models/payslip_models.dart';

class PayslipPdfDownloadResult {
  final Uint8List bytes;
  final String fileName;
  final String sourceUrl;

  const PayslipPdfDownloadResult({
    required this.bytes,
    required this.fileName,
    required this.sourceUrl,
  });
}

class PayslipSaveOutcome {
  final bool saved;
  final bool opened;
  final String? locationLabel;

  const PayslipSaveOutcome({
    required this.saved,
    required this.opened,
    this.locationLabel,
  });
}

/// Service integrating the HRMS Payroll Payslip endpoints:
/// - `GET /api/payroll/payslips/{employee_id}`
/// - `GET /api/payroll/payslips/{id}/detail`
/// - `GET /api/payroll/payslips/{id}/pdf` (or `pdf_url` / `file_path`)
class HrmsPayslipService {
  static const MethodChannel _appActionsChannel =
      MethodChannel('com.omjaycargo.android/app_actions');

  final ApiClient _apiClient;

  HrmsPayslipService({ApiClient? apiClient})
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

  /// Fetches all generated payslips for [employeeId], sorted newest first.
  Future<List<PayslipRecord>> getPayslips(String employeeId) async {
    final targetId = employeeId.trim();
    if (targetId.isEmpty) {
      throw Exception('Missing employee ID.');
    }

    final res = await _apiClient.get(
      AppUrl.payrollPayslips(_parseId(targetId)),
      useToken: false,
    );

    if (res is Map && (res['status'] == false || res['result'] == false)) {
      throw Exception(_apiMessage(res, 'Failed to load payslips.'));
    }

    final rawData = res is Map ? res['data'] : null;
    final List<dynamic>? rawList = rawData is List
        ? rawData
        : (rawData is Map && rawData['data'] is List
            ? rawData['data'] as List
            : null);

    if (_isApiSuccess(res) && rawList != null) {
      final list = rawList
          .whereType<Map>()
          .map((e) => PayslipRecord.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      list.sort((a, b) {
        final aDate = a.payPeriodStartDate ?? a.payDateValue ?? DateTime(0);
        final bDate = b.payPeriodStartDate ?? b.payDateValue ?? DateTime(0);
        final cmp = bDate.compareTo(aDate);
        if (cmp != 0) return cmp;
        return b.id.compareTo(a.id);
      });
      return list;
    }

    return [];
  }

  /// Fetches full salary slip details (including `payroll_run`) for [payslipId].
  Future<PayslipRecord> getPayslipDetail(int payslipId) async {
    final res = await _apiClient.get(
      AppUrl.payrollPayslipDetail(payslipId),
      useToken: false,
    );

    if (res is Map && (res['status'] == false || res['result'] == false)) {
      throw Exception(_apiMessage(res, 'Failed to load payslip details.'));
    }

    final rawData = res is Map ? res['data'] : null;
    if (_isApiSuccess(res) && rawData is Map) {
      return PayslipRecord.fromJson(Map<String, dynamic>.from(rawData));
    }

    throw Exception('Unexpected payslip detail response.');
  }

  /// Downloads raw PDF bytes from `slip.downloadPdfUrl`.
  Future<PayslipPdfDownloadResult> downloadPayslipPdf(PayslipRecord slip) async {
    final url = slip.downloadPdfUrl;
    final response = await _apiClient.rawDio.get<List<int>>(
      url,
      options: Options(
        responseType: ResponseType.bytes,
        headers: const {'Accept': 'application/pdf, */*'},
        followRedirects: true,
        receiveTimeout: const Duration(seconds: 60),
        validateStatus: (status) => status != null && status < 500,
      ),
    );

    final statusCode = response.statusCode ?? 0;
    final bytes = Uint8List.fromList(response.data ?? const <int>[]);

    if (statusCode < 200 || statusCode >= 300) {
      String errMsg = 'Failed to download PDF (HTTP $statusCode).';
      try {
        final decoded = jsonDecode(utf8.decode(bytes));
        if (decoded is Map && decoded['message'] != null) {
          errMsg = decoded['message'].toString();
        }
      } catch (_) {}
      throw Exception(errMsg);
    }

    if (bytes.isEmpty) {
      throw Exception('Downloaded payslip PDF is empty.');
    }

    final contentType =
        (response.headers.value(Headers.contentTypeHeader) ?? '').toLowerCase();
    if (contentType.contains('application/json')) {
      try {
        final decoded = jsonDecode(utf8.decode(bytes));
        if (decoded is Map && decoded['message'] != null) {
          throw Exception(decoded['message'].toString());
        }
      } catch (e) {
        if (e is Exception) rethrow;
      }
      throw Exception('Server returned JSON instead of a PDF document.');
    }

    // Verify PDF header (%PDF-) when content-type is ambiguous (e.g. HTML login redirect).
    final isPdfMagic = bytes.length >= 4 &&
        bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46;
    if (!isPdfMagic && !contentType.contains('pdf')) {
      throw Exception('Payslip PDF could not be retrieved directly.');
    }

    final disposition = response.headers.value('content-disposition');
    final fileName =
        extractFileNameFromDisposition(disposition) ?? slip.suggestedPdfFileName;

    return PayslipPdfDownloadResult(
      bytes: bytes,
      fileName: fileName,
      sourceUrl: url,
    );
  }

  /// Saves downloaded PDF bytes to device Downloads and opens it natively on
  /// Android; returns `saved: false` on platforms where browser fallback should
  /// handle viewing/saving.
  Future<PayslipSaveOutcome> saveAndOpenPdf({
    required String fileName,
    required Uint8List bytes,
  }) async {
    if (!kIsWeb && Platform.isAndroid) {
      try {
        final raw = await _appActionsChannel.invokeMapMethod<dynamic, dynamic>(
          'saveAndOpenPdf',
          {
            'fileName': fileName,
            'bytes': bytes,
          },
        );
        if (raw != null) {
          return PayslipSaveOutcome(
            saved: raw['saved'] == true,
            opened: raw['opened'] == true,
            locationLabel: raw['label']?.toString(),
          );
        }
      } catch (e) {
        debugPrint('saveAndOpenPdf native call failed: $e');
      }
    }
    return const PayslipSaveOutcome(saved: false, opened: false);
  }

  static String? extractFileNameFromDisposition(String? header) {
    if (header == null || header.trim().isEmpty) return null;
    final match = RegExp(
      r'''filename\*?=(?:UTF-8'')?["']?([^"';\r\n]+)["']?''',
      caseSensitive: false,
    ).firstMatch(header);
    final raw = match?.group(1)?.trim();
    if (raw == null || raw.isEmpty) return null;
    final cleaned = raw.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    if (cleaned.isEmpty) return null;
    return cleaned.toLowerCase().endsWith('.pdf') ? cleaned : '$cleaned.pdf';
  }
}
