import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import '../../data/shared_preference.dart';
import '../../helpers/app_url.dart';
import '../../network/api_client.dart';
import '../models/personal_expense_models.dart';

/// Service integrating the HRMS Personal Expenses endpoints:
/// - `POST /api/personal-expenses` (multipart/form-data when uploading `bill_image`)
/// - `GET /api/personal-expenses/{employee_id}?email=...&status=...`
class HrmsExpenseService {
  static const int maxBillImageBytes = 5 * 1024 * 1024;
  // Keep uploads safely below nginx's default 1 MB client_max_body_size limit.
  static const int targetUploadBytes = 800 * 1024;
  static const Set<String> allowedImageExtensions = {
    'jpeg',
    'png',
    'jpg',
    'webp',
  };

  final ApiClient _apiClient;

  HrmsExpenseService({ApiClient? apiClient})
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

  static String _extractExtension(String fileName) {
    final ext = p.extension(fileName.trim()).toLowerCase();
    return ext.startsWith('.') ? ext.substring(1) : ext;
  }

  static DioMediaType? mediaTypeForExtension(String ext) {
    switch (ext.toLowerCase()) {
      case 'jpg':
      case 'jpeg':
        return DioMediaType('image', 'jpeg');
      case 'png':
        return DioMediaType('image', 'png');
      case 'webp':
        return DioMediaType('image', 'webp');
      default:
        return null;
    }
  }

  /// Validates bill image format (`jpeg, png, jpg, webp`) and max size (5 MB).
  /// Returns a human-readable error message or `null` when valid.
  static String? validateBillImageMeta({
    required String fileName,
    required int byteLength,
  }) {
    final ext = _extractExtension(fileName);
    if (!allowedImageExtensions.contains(ext)) {
      return 'Only JPEG, JPG, PNG, or WEBP images are allowed.';
    }
    if (byteLength <= 0) {
      return 'Selected bill image is empty.';
    }
    if (byteLength > maxBillImageBytes) {
      final mb = (byteLength / (1024 * 1024)).toStringAsFixed(2);
      return 'Bill image is $mb MB. Maximum allowed size is 5 MB.';
    }
    return null;
  }

  /// Downscales and JPEG-compresses [bytes] in a background isolate when larger
  /// than [maxBytes], preventing HTTP 413 rejections from reverse proxies.
  static Future<({Uint8List bytes, String fileName})> compressBillImageIfNeeded({
    required Uint8List bytes,
    required String fileName,
    int maxBytes = targetUploadBytes,
  }) async {
    if (bytes.length <= maxBytes) {
      return (bytes: bytes, fileName: fileName);
    }
    return Isolate.run(() => _compressSync(bytes, fileName, maxBytes));
  }

  static ({Uint8List bytes, String fileName}) _compressSync(
    Uint8List bytes,
    String fileName,
    int maxBytes,
  ) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      return (bytes: bytes, fileName: fileName);
    }

    final oriented = img.bakeOrientation(decoded);
    final baseName = p.basenameWithoutExtension(fileName.trim());
    final jpgName = '${baseName.isEmpty ? 'bill_image' : baseName}.jpg';

    Uint8List? best;
    for (final maxDim in const [1600, 1200, 960, 720]) {
      final img.Image resized;
      if (oriented.width > maxDim || oriented.height > maxDim) {
        if (oriented.width >= oriented.height) {
          resized = img.copyResize(oriented, width: maxDim);
        } else {
          resized = img.copyResize(oriented, height: maxDim);
        }
      } else {
        resized = oriented;
      }

      for (final quality in const [80, 68, 55, 42]) {
        final encoded = img.encodeJpg(resized, quality: quality);
        if (best == null || encoded.length < best.length) {
          best = encoded;
        }
        if (encoded.length <= maxBytes) {
          return (bytes: encoded, fileName: jpgName);
        }
      }
    }

    return (bytes: best ?? bytes, fileName: jpgName);
  }

  Future<String> submitPersonalExpense({
    required String employeeId,
    String? email,
    required double personalExpenses,
    required String expenseFor,
    required String expenseDate,
    String? notes,
    String? billImagePath,
    String? billImageName,
    Uint8List? billImageBytes,
  }) async {
    final parsedId = int.tryParse(employeeId.trim());
    if (parsedId == null) {
      throw Exception('Employee ID must be a valid integer.');
    }
    if (personalExpenses <= 0) {
      throw Exception('Expense amount must be greater than 0.');
    }
    final cleanFor = expenseFor.trim();
    if (cleanFor.isEmpty) {
      throw Exception('Please enter what the expense was for.');
    }
    final cleanDate = expenseDate.trim();
    if (cleanDate.isEmpty) {
      throw Exception('Please select an expense date.');
    }

    final resolvedEmail = _resolveEmail(email);
    final cleanNotes = notes?.trim() ?? '';

    MultipartFile? billFile;
    if (billImageBytes != null) {
      final name = (billImageName?.trim().isNotEmpty ?? false)
          ? billImageName!.trim()
          : 'bill_image.jpg';
      final validationError = validateBillImageMeta(
        fileName: name,
        byteLength: billImageBytes.length,
      );
      if (validationError != null) {
        throw Exception(validationError);
      }
      final prepared = await compressBillImageIfNeeded(
        bytes: billImageBytes,
        fileName: name,
      );
      billFile = MultipartFile.fromBytes(
        prepared.bytes,
        filename: prepared.fileName,
        contentType: mediaTypeForExtension(_extractExtension(prepared.fileName)),
      );
    } else if (billImagePath != null && billImagePath.trim().isNotEmpty) {
      final file = File(billImagePath.trim());
      if (!await file.exists()) {
        throw Exception('Selected bill image file no longer exists.');
      }
      final name = (billImageName?.trim().isNotEmpty ?? false)
          ? billImageName!.trim()
          : p.basename(file.path);
      final length = await file.length();
      final validationError = validateBillImageMeta(
        fileName: name,
        byteLength: length,
      );
      if (validationError != null) {
        throw Exception(validationError);
      }
      if (length > targetUploadBytes) {
        final rawBytes = await file.readAsBytes();
        final prepared = await compressBillImageIfNeeded(
          bytes: rawBytes,
          fileName: name,
        );
        billFile = MultipartFile.fromBytes(
          prepared.bytes,
          filename: prepared.fileName,
          contentType:
              mediaTypeForExtension(_extractExtension(prepared.fileName)),
        );
      } else {
        billFile = await MultipartFile.fromFile(
          file.path,
          filename: name,
          contentType: mediaTypeForExtension(_extractExtension(name)),
        );
      }
    }

    final fields = <String, dynamic>{
      'employee_id': parsedId,
      if (resolvedEmail.isNotEmpty) 'email': resolvedEmail,
      'personal_expenses': personalExpenses,
      'expense_for': cleanFor,
      'expense_date': cleanDate,
      if (cleanNotes.isNotEmpty) 'notes': cleanNotes,
    };

    final dynamic res;
    if (billFile != null) {
      final formData = FormData.fromMap({
        ...fields,
        'bill_image': billFile,
      });
      res = await _apiClient.post(
        AppUrl.personalExpenses,
        formData,
        useToken: false,
        sendTimeout: const Duration(seconds: 60),
        receiveTimeout: const Duration(seconds: 60),
      );
    } else {
      res = await _apiClient.post(
        AppUrl.personalExpenses,
        fields,
        useToken: false,
      );
    }

    if (res is Map && (res['status'] == false || res['result'] == false)) {
      throw Exception(_apiMessage(res, 'Failed to submit personal expense.'));
    }
    return _apiMessage(res, 'Personal expense submitted successfully.');
  }

  Future<List<PersonalExpense>> getPersonalExpenses(
    String employeeId, {
    String? email,
    String? status,
  }) async {
    final resolvedEmail = _resolveEmail(email);
    final cleanStatus = status?.trim().toLowerCase() ?? '';
    final query = <String, dynamic>{
      if (resolvedEmail.isNotEmpty) 'email': resolvedEmail,
      if (cleanStatus.isNotEmpty && cleanStatus != 'all') 'status': cleanStatus,
    };

    final res = await _apiClient.get(
      AppUrl.personalExpensesByEmployee(_parseId(employeeId)),
      useToken: false,
      queryParameters: query.isEmpty ? null : query,
    );

    if (res is Map && (res['status'] == false || res['result'] == false)) {
      throw Exception(_apiMessage(res, 'Failed to load personal expenses.'));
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
          .map((e) => PersonalExpense.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      list.sort((a, b) {
        final aDate = a.createdAt ?? a.expenseDateTime ?? DateTime(0);
        final bDate = b.createdAt ?? b.expenseDateTime ?? DateTime(0);
        final cmp = bDate.compareTo(aDate);
        if (cmp != 0) return cmp;
        return (b.id ?? 0).compareTo(a.id ?? 0);
      });
      return list;
    }

    return [];
  }
}
