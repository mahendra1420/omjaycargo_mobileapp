import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:omjaycargo/data/models/complain_models.dart';
import 'package:omjaycargo/staff/services/hrms_expense_service.dart';
import 'package:path/path.dart' as p;
import '../../helpers/app_url.dart';
import '../../network/api_client.dart';

/// Repository for Customer Complain category, sub-category, and submission endpoints.
class ComplainRepository {
  final ApiClient _apiClient;

  ComplainRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  /// Fetches complaint history via `POST /api/customer/complains`.
  Future<ComplainHistoryResponse> getComplains({
    required String customerId,
  }) async {
    final response = await _apiClient.post(
      AppUrl.complains,
      {
        'customer_id': customerId.trim(),
      },
      contentType: Headers.formUrlEncodedContentType,
    );
    return ComplainHistoryResponse.fromJson(_decodeMap(response));
  }

  /// Fetches complaint chat messages via `POST /api/customer/message_chat_list`.
  Future<ComplainMessageListResponse> getMessageChatList({
    required String complainId,
  }) async {
    final response = await _apiClient.post(
      AppUrl.messageChatList,
      {
        'complain_id': complainId.trim(),
      },
      contentType: Headers.formUrlEncodedContentType,
    );
    return ComplainMessageListResponse.fromJson(_decodeMap(response));
  }

  /// Sends a complaint message via `POST /api/customer/add_message`.
  Future<AddComplainResponse> addMessage({
    required String message,
    required String complainId,
  }) async {
    final response = await _apiClient.post(
      AppUrl.addMessage,
      {
        'message': message.trim(),
        'complain_id': complainId.trim(),
      },
      contentType: Headers.formUrlEncodedContentType,
    );
    return AddComplainResponse.fromJson(_decodeMap(response));
  }

  /// Fetches complaint categories via `POST /api/customer/complain_category`.
  Future<ComplainCategoryResponse> getCategories({
    required String customerId,
    String search = '',
  }) async {
    final response = await _apiClient.post(
      AppUrl.complainCategory,
      {
        'customer_id': customerId,
        'search': search.trim(),
      },
      contentType: Headers.formUrlEncodedContentType,
    );
    return ComplainCategoryResponse.fromJson(_decodeMap(response));
  }

  /// Fetches complaint sub-categories via `POST /api/customer/complain_sub_category`.
  Future<ComplainSubCategoryResponse> getSubCategories({
    required String customerId,
    required String categoryName,
    String search = '',
  }) async {
    final response = await _apiClient.post(
      AppUrl.complainSubCategory,
      {
        'customer_id': customerId,
        'category_name': categoryName.trim(),
        'search': search.trim(),
      },
      contentType: Headers.formUrlEncodedContentType,
    );
    return ComplainSubCategoryResponse.fromJson(_decodeMap(response));
  }

  /// Submits a complaint via `POST /api/customer/add_complain` (`multipart/form-data`).
  Future<AddComplainResponse> addComplain({
    required String typeId,
    required String categoryId,
    required String subCategoryId,
    required String barcode,
    required String description,
    String? imagePath,
    String? imageName,
    Uint8List? imageBytes,
  }) async {
    Uint8List? rawBytes = imageBytes;
    String resolvedName = (imageName?.trim().isNotEmpty == true)
        ? imageName!.trim()
        : (imagePath != null ? p.basename(imagePath.trim()) : '');

    if (rawBytes == null &&
        imagePath != null &&
        imagePath.trim().isNotEmpty) {
      final file = File(imagePath.trim());
      if (await file.exists()) {
        rawBytes = await file.readAsBytes();
      }
    }

    MultipartFile? imageFile;
    if (rawBytes != null && rawBytes.isNotEmpty) {
      if (resolvedName.isEmpty) resolvedName = 'complaint_image.jpg';
      final compressed = await HrmsExpenseService.compressBillImageIfNeeded(
        bytes: rawBytes,
        fileName: resolvedName,
      );
      final ext = p.extension(compressed.fileName).replaceFirst('.', '');
      imageFile = MultipartFile.fromBytes(
        compressed.bytes,
        filename: compressed.fileName,
        contentType: HrmsExpenseService.mediaTypeForExtension(ext),
      );
    }

    final formData = FormData.fromMap({
      'type_id': typeId.trim(),
      'category_id': categoryId.trim(),
      'sub_category_id': subCategoryId.trim(),
      'barcode': barcode.trim(),
      'description': description.trim(),
      if (imageFile != null) 'image': imageFile,
    });

    final response = await _apiClient.post(
      AppUrl.addComplain,
      formData,
    );
    return AddComplainResponse.fromJson(_decodeMap(response));
  }

  /// Uploads a bulk complaint CSV via `POST /api/customer/bulk_complain`.
  Future<AddComplainResponse> bulkComplain({
    required Uint8List csvBytes,
    required String fileName,
  }) async {
    final trimmedName = fileName.trim();
    final resolvedName = trimmedName.isEmpty ? 'complains.csv' : trimmedName;

    final formData = FormData.fromMap({
      'complain_csv': MultipartFile.fromBytes(
        csvBytes,
        filename: resolvedName,
        contentType: DioMediaType('text', 'csv'),
      ),
    });

    final response = await _apiClient.post(
      AppUrl.bulkComplain,
      formData,
    );
    return AddComplainResponse.fromJson(_decodeMap(response));
  }

  Map<String, dynamic> _decodeMap(dynamic response) {
    if (response is String) {
      final decoded = jsonDecode(response);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } else if (response is Map<String, dynamic>) {
      return response;
    } else if (response is Map) {
      return Map<String, dynamic>.from(response);
    }
    throw Exception('Unexpected response type: ${response.runtimeType}');
  }
}
