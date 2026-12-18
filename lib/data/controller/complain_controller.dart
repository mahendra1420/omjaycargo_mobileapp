import 'dart:typed_data';

import 'package:get/get.dart';
import 'package:omjaycargo/data/models/barcode_model.dart';
import 'package:omjaycargo/data/models/complain_models.dart';
import 'package:omjaycargo/data/repository/barcode_repository.dart';
import 'package:omjaycargo/data/repository/complain_repository.dart';
import 'package:omjaycargo/data/shared_preference.dart';

/// Controller managing category, sub-category, barcode search, and submission for [ComplainScreen].
class ComplainController extends GetxController {
  final BarcodeRepository _barcodeRepository;
  final ComplainRepository _complainRepository;
  final String Function() _customerIdProvider;

  ComplainController({
    BarcodeRepository? barcodeRepository,
    ComplainRepository? complainRepository,
    String Function()? customerIdProvider,
  })  : _barcodeRepository = barcodeRepository ?? BarcodeRepository(),
        _complainRepository = complainRepository ?? ComplainRepository(),
        _customerIdProvider = customerIdProvider ??
            (() => PreferenceManager.getUserId().toString());

  final RxBool isCategoryLoading = false.obs;
  final RxList<ComplainCategoryItem> categoryResults =
      <ComplainCategoryItem>[].obs;
  final RxString categoryError = ''.obs;

  final RxBool isSubCategoryLoading = false.obs;
  final RxList<ComplainSubCategoryItem> subCategoryResults =
      <ComplainSubCategoryItem>[].obs;
  final RxString subCategoryError = ''.obs;

  final RxBool isBarcodeLoading = false.obs;
  final RxList<BarcodeItem> barcodeResults = <BarcodeItem>[].obs;
  final RxString barcodeError = ''.obs;

  final RxBool isSubmitting = false.obs;
  final RxBool isBulkSubmitting = false.obs;

  static const int maxCsvBytes = 10 * 1024 * 1024;

  static String? validateCsvMeta({
    required String fileName,
    required int byteLength,
  }) {
    if (byteLength <= 0) {
      return 'Selected CSV file is empty';
    }
    if (byteLength > maxCsvBytes) {
      return 'CSV file size must be 10MB or less';
    }
    final lower = fileName.trim().toLowerCase();
    if (!lower.endsWith('.csv')) {
      return 'Please select a valid .csv file';
    }
    return null;
  }

  final RxBool isHistoryLoading = false.obs;
  final RxList<ComplainHistoryItem> complainHistory =
      <ComplainHistoryItem>[].obs;
  final RxString historyError = ''.obs;

  final RxBool isChatLoading = false.obs;
  final RxBool isSendingMessage = false.obs;
  final RxList<ComplainMessageItem> chatMessages = <ComplainMessageItem>[].obs;
  final RxString chatError = ''.obs;

  String get currentCustomerId => _customerIdProvider();

  int _categoryToken = 0;
  int _subCategoryToken = 0;
  int _barcodeToken = 0;
  int _historyToken = 0;
  int _chatToken = 0;

  /// Fetches complaint history list for the logged-in customer.
  Future<void> fetchComplains() async {
    final token = ++_historyToken;
    try {
      isHistoryLoading.value = true;
      historyError.value = '';
      final response = await _complainRepository.getComplains(
        customerId: _customerIdProvider(),
      );
      if (token != _historyToken) return;

      if (response.result == true) {
        complainHistory.assignAll(response.data);
      } else {
        complainHistory.clear();
        historyError.value = response.message?.isNotEmpty == true
            ? response.message!
            : 'Unable to fetch complaint history';
      }
    } catch (e) {
      if (token != _historyToken) return;
      complainHistory.clear();
      historyError.value = e.toString();
    } finally {
      if (token == _historyToken) {
        isHistoryLoading.value = false;
      }
    }
  }

  /// Fetches complaint chat messages for [complainId].
  Future<void> fetchMessages(String complainId) async {
    final trimmedId = complainId.trim();
    final token = ++_chatToken;
    if (trimmedId.isEmpty) {
      chatMessages.clear();
      chatError.value = 'Invalid complaint ID';
      isChatLoading.value = false;
      return;
    }

    try {
      isChatLoading.value = true;
      chatError.value = '';
      final response = await _complainRepository.getMessageChatList(
        complainId: trimmedId,
      );
      if (token != _chatToken) return;

      if (response.result == true) {
        chatMessages.assignAll(response.data);
      } else {
        final msg = (response.message ?? '').toLowerCase();
        chatMessages.clear();
        if (msg.contains('not found') ||
            msg.contains('no data') ||
            msg.contains('no message')) {
          chatError.value = '';
        } else {
          chatError.value = response.message?.isNotEmpty == true
              ? response.message!
              : 'Unable to load messages';
        }
      }
    } catch (e) {
      if (token != _chatToken) return;
      chatMessages.clear();
      chatError.value = e.toString();
    } finally {
      if (token == _chatToken) {
        isChatLoading.value = false;
      }
    }
  }

  /// Sends a chat message for [complainId] and refreshes the chat list on success.
  Future<({bool success, String message})> sendMessage({
    required String complainId,
    required String message,
  }) async {
    final trimmedMsg = message.trim();
    if (trimmedMsg.isEmpty) {
      return (success: false, message: 'Please enter a message');
    }

    try {
      isSendingMessage.value = true;
      final res = await _complainRepository.addMessage(
        message: trimmedMsg,
        complainId: complainId.trim(),
      );
      if (res.result == true) {
        await fetchMessages(complainId);
        return (
          success: true,
          message: res.message?.isNotEmpty == true
              ? res.message!
              : 'Message sent successfully',
        );
      }
      return (
        success: false,
        message: res.message?.isNotEmpty == true
            ? res.message!
            : 'Unable to send message',
      );
    } catch (e) {
      return (success: false, message: e.toString());
    } finally {
      isSendingMessage.value = false;
    }
  }

  /// Maps UI complain type labels to backend `type_id` values (`issue` -> `1`, `notify/modify` -> `2`).
  static String resolveTypeId(String selectedType) {
    final normalized = selectedType.trim().toLowerCase();
    if (normalized == 'issue') return '1';
    if (normalized == 'notify/modify') return '2';
    return normalized;
  }

  /// Searches all complaint categories returned by `/customer/complain_category`.
  Future<void> searchCategories(String query) async {
    final token = ++_categoryToken;

    try {
      isCategoryLoading.value = true;
      categoryError.value = '';
      final response = await _complainRepository.getCategories(
        customerId: _customerIdProvider(),
        search: query.trim(),
      );
      if (token != _categoryToken) return;

      if (response.result == true) {
        categoryResults.assignAll(response.data);
      } else {
        categoryResults.clear();
        categoryError.value = response.message?.isNotEmpty == true
            ? response.message!
            : 'Unable to fetch categories';
      }
    } catch (e) {
      if (token != _categoryToken) return;
      categoryResults.clear();
      categoryError.value = e.toString();
    } finally {
      if (token == _categoryToken) {
        isCategoryLoading.value = false;
      }
    }
  }

  void clearCategorySearch() {
    _categoryToken++;
    isCategoryLoading.value = false;
    categoryError.value = '';
    categoryResults.clear();
  }

  /// Searches complaint sub-categories for [categoryName].
  Future<void> searchSubCategories(
    String categoryName,
    String query,
  ) async {
    final trimmedCategory = categoryName.trim();
    final token = ++_subCategoryToken;

    if (trimmedCategory.isEmpty) {
      isSubCategoryLoading.value = false;
      subCategoryError.value = 'Please select Category first';
      subCategoryResults.clear();
      return;
    }

    try {
      isSubCategoryLoading.value = true;
      subCategoryError.value = '';
      final response = await _complainRepository.getSubCategories(
        customerId: _customerIdProvider(),
        categoryName: trimmedCategory,
        search: query.trim(),
      );
      if (token != _subCategoryToken) return;

      if (response.result == true) {
        subCategoryResults.assignAll(response.data);
      } else {
        subCategoryResults.clear();
        subCategoryError.value = response.message?.isNotEmpty == true
            ? response.message!
            : 'Unable to fetch sub-categories';
      }
    } catch (e) {
      if (token != _subCategoryToken) return;
      subCategoryResults.clear();
      subCategoryError.value = e.toString();
    } finally {
      if (token == _subCategoryToken) {
        isSubCategoryLoading.value = false;
      }
    }
  }

  void clearSubCategorySearch() {
    _subCategoryToken++;
    isSubCategoryLoading.value = false;
    subCategoryError.value = '';
    subCategoryResults.clear();
  }

  /// Fetches barcodes matching [query], discarding out-of-order responses.
  Future<void> searchBarcodes(String query) async {
    final trimmed = query.trim();
    final token = ++_barcodeToken;

    if (trimmed.isEmpty) {
      isBarcodeLoading.value = false;
      barcodeError.value = '';
      barcodeResults.clear();
      return;
    }

    try {
      isBarcodeLoading.value = true;
      barcodeError.value = '';
      final response = await _barcodeRepository.searchBarcode(trimmed);
      if (token != _barcodeToken) return;

      if (response.result == true) {
        barcodeResults.assignAll(response.data);
      } else {
        barcodeResults.clear();
        barcodeError.value = response.message?.isNotEmpty == true
            ? response.message!
            : 'No barcodes found';
      }
    } catch (e) {
      if (token != _barcodeToken) return;
      barcodeResults.clear();
      barcodeError.value = e.toString();
    } finally {
      if (token == _barcodeToken) {
        isBarcodeLoading.value = false;
      }
    }
  }

  /// Clears cached barcode search state when closing or resetting the picker.
  void clearBarcodeSearch() {
    _barcodeToken++;
    isBarcodeLoading.value = false;
    barcodeError.value = '';
    barcodeResults.clear();
  }

  /// Submits the complaint via `POST /api/customer/add_complain`.
  Future<({bool success, String message})> submitComplain({
    required String type,
    required int categoryId,
    required int subCategoryId,
    required String barcode,
    required String description,
    String? imagePath,
    String? imageName,
    Uint8List? imageBytes,
  }) async {
    try {
      isSubmitting.value = true;
      final res = await _complainRepository.addComplain(
        typeId: resolveTypeId(type),
        categoryId: categoryId.toString(),
        subCategoryId: subCategoryId.toString(),
        barcode: barcode,
        description: description,
        imagePath: imagePath,
        imageName: imageName,
        imageBytes: imageBytes,
      );
      if (res.result == true) {
        return (
          success: true,
          message: res.message?.isNotEmpty == true
              ? res.message!
              : 'Complain submitted successfully',
        );
      }
      return (
        success: false,
        message: res.message?.isNotEmpty == true
            ? res.message!
            : 'Unable to submit complain',
      );
    } catch (e) {
      return (success: false, message: e.toString());
    } finally {
      isSubmitting.value = false;
    }
  }

  /// Submits bulk complaints from a CSV file via `POST /api/customer/bulk_complain`.
  Future<({bool success, String message})> submitBulkComplain({
    required Uint8List csvBytes,
    required String fileName,
  }) async {
    final validationError = validateCsvMeta(
      fileName: fileName,
      byteLength: csvBytes.length,
    );
    if (validationError != null) {
      return (success: false, message: validationError);
    }

    try {
      isBulkSubmitting.value = true;
      final res = await _complainRepository.bulkComplain(
        csvBytes: csvBytes,
        fileName: fileName,
      );
      if (res.result == true) {
        return (
          success: true,
          message: res.message?.isNotEmpty == true
              ? res.message!
              : 'Bulk complain uploaded successfully',
        );
      }
      return (
        success: false,
        message: res.message?.isNotEmpty == true
            ? res.message!
            : 'Unable to upload bulk complain CSV',
      );
    } catch (e) {
      return (success: false, message: e.toString());
    } finally {
      isBulkSubmitting.value = false;
    }
  }
}
