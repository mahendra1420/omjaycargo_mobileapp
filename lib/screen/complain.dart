import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/data/controller/complain_controller.dart';
import 'package:omjaycargo/data/models/barcode_model.dart';
import 'package:omjaycargo/data/models/complain_models.dart';
import 'package:omjaycargo/helpers/helper.dart';
import 'package:omjaycargo/helpers/screen_constant.dart';
import 'package:omjaycargo/staff/services/hrms_expense_service.dart';

import '../assets/app_assets.dart';
import '../generated/l10n.dart';

class ComplainScreen extends StatefulWidget {
  final ComplainController? controller;
  final Future<XFile?> Function(ImageSource source)? imagePickerOverride;
  final Future<({String name, Uint8List bytes})?> Function()? csvPickerOverride;

  const ComplainScreen({
    super.key,
    this.controller,
    this.imagePickerOverride,
    this.csvPickerOverride,
  });

  @override
  State<ComplainScreen> createState() => _ComplainScreenState();
}

class _ComplainScreenState extends State<ComplainScreen> {
  static const List<String> _complainTypes = ['issue', 'notify/modify'];
  static const MethodChannel _filePickerChannel =
      MethodChannel('com.omjaycargo.android/file_picker');

  late final ComplainController _complainController;
  final ImagePicker _picker = ImagePicker();
  final TextEditingController descriptionController = TextEditingController();
  final TextEditingController categoryCtrl = TextEditingController();
  final TextEditingController subCategoryCtrl = TextEditingController();
  final TextEditingController barcodeCtrl = TextEditingController();

  String? selectedType;
  String? selectedCategory;
  ComplainCategoryItem? selectedCategoryItem;
  String? selectedSubCategory;
  ComplainSubCategoryItem? selectedSubCategoryItem;
  String? selectedBarcode;
  BarcodeItem? selectedBarcodeItem;
  XFile? _selectedImageFile;
  Uint8List? _selectedImageBytes;
  String? _selectedImageName;
  Uint8List? _selectedCsvBytes;
  String? _selectedCsvName;

  @override
  void initState() {
    super.initState();
    _complainController = widget.controller ?? Get.put(ComplainController());
  }

  @override
  void dispose() {
    descriptionController.dispose();
    categoryCtrl.dispose();
    subCategoryCtrl.dispose();
    barcodeCtrl.dispose();
    super.dispose();
  }

  Widget _requiredLabel(String label, {bool required = true}) {
    return Text(
      required ? '$label*' : label,
      style: const TextStyle(
        color: AppColors.secoundPrimary,
        fontSize: 15,
        fontWeight: FontWeight.bold,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  InputDecoration _fieldDecoration({
    required String hintText,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(
        color: Colors.black54,
        fontSize: 13.5,
      ),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 10,
      ),
      suffixIcon: suffixIcon,
      suffixIconConstraints: const BoxConstraints(
        minHeight: 34,
        minWidth: 32,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: Colors.black),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: Colors.black, width: 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: Colors.black, width: 1.2),
      ),
    );
  }

  Widget _buildPickerField({
    required String label,
    required TextEditingController controller,
    required String hintText,
    required String? selectedValue,
    required VoidCallback onTap,
    required VoidCallback onClear,
    String? clearTooltip,
    String? helperDetails,
  }) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _requiredLabel(label),
          const SizedBox(height: 6),
          TextFormField(
            controller: controller,
            readOnly: true,
            onTap: onTap,
            style: const TextStyle(
              color: Colors.black,
              fontSize: 13.5,
            ),
            decoration: _fieldDecoration(
              hintText: hintText,
              suffixIcon: selectedValue != null
                  ? IconButton(
                      tooltip: clearTooltip ?? 'Clear',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minHeight: 32,
                        minWidth: 32,
                      ),
                      icon: const Icon(
                        Icons.close,
                        size: 18,
                        color: Colors.black54,
                      ),
                      onPressed: onClear,
                    )
                  : const Icon(
                      Icons.arrow_drop_down,
                      color: Colors.black87,
                    ),
            ),
          ),
          if (helperDetails != null && helperDetails.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                helperDetails,
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.grey.shade700,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _openCategorySearchDialog() async {
    final selected = await showDialog<ComplainCategoryItem>(
      context: context,
      builder: (_) => _SearchablePickerDialog<ComplainCategoryItem>(
        title: 'Category',
        emptyPrompt: 'Enter category name to search',
        emptyResultText: 'No categories found',
        initialQuery: selectedCategory,
        minSearchLength: 1,
        searchOnOpen: true,
        items: _complainController.categoryResults,
        isLoading: _complainController.isCategoryLoading,
        error: _complainController.categoryError,
        onSearch: _complainController.searchCategories,
        onClear: _complainController.clearCategorySearch,
        itemTitle: (item) => item.title ?? '-',
      ),
    );
    _complainController.clearCategorySearch();

    if (selected != null && mounted) {
      setState(() {
        final changed = selected.title != selectedCategory;
        selectedCategoryItem = selected;
        selectedCategory = selected.title;
        categoryCtrl.text = selected.title ?? '';
        if (changed) {
          selectedSubCategory = null;
          selectedSubCategoryItem = null;
          subCategoryCtrl.clear();
        }
      });
    }
  }

  Future<void> _openSubCategorySearchDialog() async {
    if (selectedCategory == null || selectedCategory!.isEmpty) {
      _showSnack('Please select Category first');
      return;
    }

    final selected = await showDialog<ComplainSubCategoryItem>(
      context: context,
      builder: (_) => _SearchablePickerDialog<ComplainSubCategoryItem>(
        title: 'Sub Category',
        emptyPrompt: 'Enter sub category name to search',
        emptyResultText: 'No sub categories found',
        initialQuery: selectedSubCategory,
        minSearchLength: 1,
        searchOnOpen: true,
        items: _complainController.subCategoryResults,
        isLoading: _complainController.isSubCategoryLoading,
        error: _complainController.subCategoryError,
        onSearch: (q) => _complainController.searchSubCategories(
          selectedCategory!,
          q,
        ),
        onClear: _complainController.clearSubCategorySearch,
        itemTitle: (item) => item.subCategoryName ?? '-',
      ),
    );
    _complainController.clearSubCategorySearch();

    if (selected != null && mounted) {
      setState(() {
        selectedSubCategoryItem = selected;
        selectedSubCategory = selected.subCategoryName;
        subCategoryCtrl.text = selected.subCategoryName ?? '';
      });
    }
  }

  Future<void> _openBarcodeSearchDialog() async {
    final selected = await showDialog<BarcodeItem>(
      context: context,
      builder: (_) => _SearchablePickerDialog<BarcodeItem>(
        title: 'Barcode',
        emptyPrompt: 'Enter barcode to search',
        emptyResultText: 'No barcodes found',
        initialQuery: selectedBarcode,
        minSearchLength: 2,
        searchOnOpen: false,
        items: _complainController.barcodeResults,
        isLoading: _complainController.isBarcodeLoading,
        error: _complainController.barcodeError,
        onSearch: _complainController.searchBarcodes,
        onClear: _complainController.clearBarcodeSearch,
        itemTitle: (item) => item.barcode ?? '-',
      ),
    );
    _complainController.clearBarcodeSearch();

    if (selected != null && mounted) {
      setState(() {
        selectedBarcodeItem = selected;
        selectedBarcode = selected.barcode;
        barcodeCtrl.text = selected.barcode ?? '';
      });
    }
  }

  Future<void> _pickComplaintImage(ImageSource source) async {
    try {
      final XFile? file = widget.imagePickerOverride != null
          ? await widget.imagePickerOverride!(source)
          : await _picker.pickImage(
              source: source,
              maxWidth: 1600,
              maxHeight: 1600,
              imageQuality: 80,
            );
      if (file == null || !mounted) return;

      final inlineBytes =
          widget.imagePickerOverride != null ? await file.readAsBytes() : null;
      final size = inlineBytes?.length ?? await file.length();
      final name = file.name.trim().isNotEmpty
          ? file.name.trim()
          : file.path.split(RegExp(r'[\\/]')).last;

      final validationError = HrmsExpenseService.validateBillImageMeta(
        fileName: name,
        byteLength: size,
      );
      if (validationError != null) {
        if (!mounted) return;
        _showSnack(validationError);
        return;
      }

      if (!mounted) return;
      setState(() {
        _selectedImageFile = file;
        _selectedImageBytes = inlineBytes;
        _selectedImageName = name;
      });
    } catch (e) {
      if (!mounted) return;
      _showSnack('Failed to pick image: $e');
    }
  }

  void _showImageSourceSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Gallery'),
              onTap: () {
                Navigator.pop(sheetContext);
                _pickComplaintImage(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Camera'),
              onTap: () {
                Navigator.pop(sheetContext);
                _pickComplaintImage(ImageSource.camera);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleSubmit() async {
    if (selectedType == null ||
        selectedCategoryItem?.id == null ||
        selectedSubCategoryItem?.id == null ||
        selectedBarcode == null ||
        descriptionController.text.trim().isEmpty) {
      _showSnack('Please fill all required fields');
      return;
    }

    final outcome = await _complainController.submitComplain(
      type: selectedType!,
      categoryId: selectedCategoryItem!.id!,
      subCategoryId: selectedSubCategoryItem!.id!,
      barcode: selectedBarcode!,
      description: descriptionController.text.trim(),
      imagePath: _selectedImageFile?.path,
      imageName: _selectedImageName,
      imageBytes: _selectedImageBytes,
    );

    if (!mounted) return;
    _showSnack(outcome.message);
    if (outcome.success) {
      Navigator.of(context).pushNamedAndRemoveUntil(
        AppScreen.complainHistory,
        (route) =>
            route.settings.name != AppScreen.complainHistory &&
            route.settings.name != AppScreen.complainScreen,
      );
    }
  }

  Future<void> _pickCsvFile() async {
    try {
      String? fileName;
      Uint8List? bytes;

      if (widget.csvPickerOverride != null) {
        final picked = await widget.csvPickerOverride!();
        if (picked == null || !mounted) return;
        fileName = picked.name;
        bytes = picked.bytes;
      } else {
        final picked = await _filePickerChannel
            .invokeMapMethod<String, dynamic>('pickCsvFile');
        if (picked == null || !mounted) return;
        fileName = picked['name']?.toString();
        final rawBytes = picked['bytes'];
        if (rawBytes is Uint8List) {
          bytes = rawBytes;
        } else if (rawBytes is List<int>) {
          bytes = Uint8List.fromList(rawBytes);
        }
      }

      if (bytes == null || fileName == null || fileName.trim().isEmpty) {
        if (!mounted) return;
        _showSnack('Unable to read selected CSV file');
        return;
      }

      final validationError = ComplainController.validateCsvMeta(
        fileName: fileName,
        byteLength: bytes.length,
      );
      if (validationError != null) {
        if (!mounted) return;
        _showSnack(validationError);
        return;
      }

      if (!mounted) return;
      setState(() {
        _selectedCsvBytes = bytes;
        _selectedCsvName = fileName!.trim();
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      _showSnack(e.message ?? 'Failed to pick CSV file');
    } on MissingPluginException {
      if (!mounted) return;
      _showSnack('CSV picker is not supported on this platform');
    } catch (e) {
      if (!mounted) return;
      _showSnack('Failed to pick CSV file: $e');
    }
  }

  Future<void> _handleBulkSubmit() async {
    if (_selectedCsvBytes == null || _selectedCsvName == null) {
      _showSnack('Please select a CSV file');
      return;
    }

    final outcome = await _complainController.submitBulkComplain(
      csvBytes: _selectedCsvBytes!,
      fileName: _selectedCsvName!,
    );
    if (!mounted) return;

    _showSnack(outcome.message);
    if (outcome.success) {
      setState(() {
        _selectedCsvBytes = null;
        _selectedCsvName = null;
      });
      Navigator.of(context).pushNamedAndRemoveUntil(
        AppScreen.complainHistory,
        (route) =>
            route.settings.name != AppScreen.complainHistory &&
            route.settings.name != AppScreen.complainScreen,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final barcodeDetails = selectedBarcodeItem == null
        ? null
        : [
            selectedBarcodeItem!.cityName,
            selectedBarcodeItem!.stateName,
            selectedBarcodeItem!.status,
          ]
            .where((part) => part != null && part.trim().isNotEmpty)
            .join(' • ');

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        backgroundColor: AppColors.allScreenBGColor,
        automaticallyImplyLeading: false,
        leading: GestureDetector(
          onTap: () => Navigator.pop(context),
          child: Container(
            margin: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppColors.bookingStatusCompleted,
                width: 2,
              ),
            ),
            padding: const EdgeInsets.all(5),
            child: Image.asset(AppAssets.icBackIcon, height: 10, width: 10),
          ),
        ),
        title: Text(
          S.current.complain,
          style: const TextStyle(
            color: AppColors.bookingStatusCompleted,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(vertical: 18, horizontal: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.pink.shade50,
                      blurRadius: 14,
                      spreadRadius: 4,
                      offset: const Offset(0, 4),
                    ),
                  ],
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _requiredLabel(S.current.type),
                              const SizedBox(height: 6),
                              DropdownButtonFormField<String>(
                                isExpanded: true,
                                initialValue: selectedType,
                                items: _complainTypes
                                    .map(
                                      (e) => DropdownMenuItem<String>(
                                        value: e,
                                        child: Text(
                                          e,
                                          style: const TextStyle(
                                            color: Colors.black,
                                            fontSize: 13.5,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                          maxLines: 1,
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) {
                                  if (v == selectedType) return;
                                  setState(() => selectedType = v);
                                },
                                style: const TextStyle(
                                  color: Colors.black,
                                  fontSize: 13.5,
                                ),
                                decoration: _fieldDecoration(
                                  hintText: 'Select Type',
                                ),
                                hint: const Text(
                                  'Select Type',
                                  style: TextStyle(
                                    color: Colors.black54,
                                    fontSize: 13.5,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                ),
                                dropdownColor: Colors.white,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        _buildPickerField(
                          label: S.current.category,
                          controller: categoryCtrl,
                          hintText: 'Select Category',
                          selectedValue: selectedCategory,
                          clearTooltip: 'Clear category',
                          onTap: _openCategorySearchDialog,
                          onClear: () {
                            setState(() {
                              selectedCategory = null;
                              selectedCategoryItem = null;
                              categoryCtrl.clear();
                              selectedSubCategory = null;
                              selectedSubCategoryItem = null;
                              subCategoryCtrl.clear();
                            });
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildPickerField(
                          label: 'Sub Category',
                          controller: subCategoryCtrl,
                          hintText: 'Select Sub Category',
                          selectedValue: selectedSubCategory,
                          clearTooltip: 'Clear sub category',
                          onTap: _openSubCategorySearchDialog,
                          onClear: () {
                            setState(() {
                              selectedSubCategory = null;
                              selectedSubCategoryItem = null;
                              subCategoryCtrl.clear();
                            });
                          },
                        ),
                        const SizedBox(width: 12),
                        _buildPickerField(
                          label: S.current.barcode,
                          controller: barcodeCtrl,
                          hintText: 'Select Barcode',
                          selectedValue: selectedBarcode,
                          clearTooltip: 'Clear barcode',
                          helperDetails: barcodeDetails,
                          onTap: _openBarcodeSearchDialog,
                          onClear: () {
                            setState(() {
                              selectedBarcode = null;
                              selectedBarcodeItem = null;
                              barcodeCtrl.clear();
                            });
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _requiredLabel(S.current.description),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: descriptionController,
                      minLines: 3,
                      maxLines: 4,
                      decoration: InputDecoration(
                        hintText: S.current.description,
                        hintStyle: const TextStyle(
                          color: Colors.black54,
                          fontSize: 15,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(
                            color: Colors.black,
                            width: 1.2,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(
                            color: Colors.black,
                            width: 1.5,
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                      ),
                      style: const TextStyle(fontSize: 14),
                    ),
                    Helper.verticalSpace(16),
                    Center(
                      child: Column(
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: _showImageSourceSheet,
                            child: Container(
                              width: 78,
                              height: 78,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: AppColors.secoundPrimary,
                                  width: 2,
                                ),
                              ),
                              padding: const EdgeInsets.all(6),
                              child: _selectedImageBytes != null
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: Image.memory(
                                        _selectedImageBytes!,
                                        fit: BoxFit.cover,
                                      ),
                                    )
                                  : _selectedImageFile != null &&
                                          _selectedImageFile!.path.isNotEmpty
                                      ? ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          child: Image.file(
                                            File(_selectedImageFile!.path),
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, __, ___) =>
                                                const Icon(
                                              Icons.image_outlined,
                                              color: AppColors.primary,
                                              size: 46,
                                            ),
                                          ),
                                        )
                                      : const Icon(
                                          Icons.image_outlined,
                                          color: AppColors.primary,
                                          size: 52,
                                        ),
                            ),
                          ),
                          if (_selectedImageName != null) ...[
                            const SizedBox(height: 6),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    _selectedImageName!,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey.shade700,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Clear image',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.close,
                                    size: 16,
                                    color: Colors.black54,
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      _selectedImageFile = null;
                                      _selectedImageBytes = null;
                                      _selectedImageName = null;
                                    });
                                  },
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    Helper.verticalSpace(16),
                    Center(
                      child: Obx(() {
                        final submitting = _complainController.isSubmitting.value;
                        return ElevatedButton(
                          onPressed: submitting ? null : _handleSubmit,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red.shade600,
                            padding: const EdgeInsets.symmetric(horizontal: 36),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          child: submitting
                              ? const SizedBox(
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.white,
                                  ),
                                )
                              : const Text(
                                  'SUBMIT',
                                  style: TextStyle(color: AppColors.white),
                                ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
              Helper.verticalSpace(12),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.pink.shade50,
                      blurRadius: 14,
                      spreadRadius: 4,
                      offset: const Offset(0, 4),
                    ),
                  ],
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      color: Colors.grey.shade50,
                      alignment: Alignment.center,
                      child: Text(
                        S.current.bulk_complain,
                        style: const TextStyle(
                          color: AppColors.secoundPrimary,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Helper.verticalSpace(8),
                    Text(
                      S.current.upload_csv_file,
                      style: const TextStyle(
                        color: AppColors.secoundPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Helper.verticalSpace(16),
                    Center(
                      child: Column(
                        children: [
                          Tooltip(
                            message: 'Upload CSV File',
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: _pickCsvFile,
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: AppColors.secoundPrimary,
                                    width: 2,
                                  ),
                                ),
                                padding: const EdgeInsets.all(10),
                                child: Icon(
                                  _selectedCsvBytes != null
                                      ? Icons.task_outlined
                                      : Icons.edit_document,
                                  color: _selectedCsvBytes != null
                                      ? AppColors.secoundPrimary
                                      : AppColors.primary,
                                  size: 52,
                                ),
                              ),
                            ),
                          ),
                          if (_selectedCsvName != null) ...[
                            const SizedBox(height: 6),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    _selectedCsvName!,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey.shade700,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Clear CSV',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.close,
                                    size: 16,
                                    color: Colors.black54,
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      _selectedCsvBytes = null;
                                      _selectedCsvName = null;
                                    });
                                  },
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    Helper.verticalSpace(16),
                    Center(
                      child: Obx(() {
                        final bulkSubmitting =
                            _complainController.isBulkSubmitting.value;
                        return ElevatedButton(
                          onPressed: bulkSubmitting ? null : _handleBulkSubmit,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red.shade600,
                            padding: const EdgeInsets.symmetric(horizontal: 36),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          child: bulkSubmitting
                              ? const SizedBox(
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.white,
                                  ),
                                )
                              : const Text(
                                  'SUBMIT',
                                  style: TextStyle(color: AppColors.white),
                                ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchablePickerDialog<T> extends StatefulWidget {
  final String title;
  final String emptyPrompt;
  final String emptyResultText;
  final String? initialQuery;
  final int minSearchLength;
  final bool searchOnOpen;
  final RxList<T> items;
  final RxBool isLoading;
  final RxString error;
  final Future<void> Function(String query) onSearch;
  final VoidCallback onClear;
  final String Function(T item) itemTitle;

  const _SearchablePickerDialog({
    required this.title,
    required this.emptyPrompt,
    required this.emptyResultText,
    this.initialQuery,
    this.minSearchLength = 1,
    this.searchOnOpen = false,
    required this.items,
    required this.isLoading,
    required this.error,
    required this.onSearch,
    required this.onClear,
    required this.itemTitle,
  });

  @override
  State<_SearchablePickerDialog<T>> createState() =>
      _SearchablePickerDialogState<T>();
}

class _SearchablePickerDialogState<T>
    extends State<_SearchablePickerDialog<T>> {
  late final TextEditingController _searchCtrl;
  Timer? _debounce;
  String _queryText = '';

  @override
  void initState() {
    super.initState();
    final initial = widget.initialQuery?.trim() ?? '';
    _searchCtrl = TextEditingController(text: initial);
    _queryText = initial;
    if (widget.searchOnOpen || initial.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onSearch(initial);
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _triggerSearch(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (!widget.searchOnOpen && trimmed.isEmpty) {
      widget.onClear();
      return;
    }
    widget.onSearch(trimmed);
  }

  void _onSearchChanged(String value) {
    setState(() => _queryText = value.trim());
    _debounce?.cancel();
    if (!widget.searchOnOpen && _queryText.isEmpty) {
      widget.onClear();
      return;
    }
    if (_queryText.isNotEmpty && _queryText.length < widget.minSearchLength) {
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) {
        widget.onSearch(_queryText);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final maxDialogHeight = MediaQuery.of(context).size.height * 0.72;

    return Dialog(
      backgroundColor: AppColors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: maxDialogHeight,
          minHeight: 240,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 14, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.title,
                style: const TextStyle(
                  fontWeight: FontWeight.w500,
                  fontSize: 18,
                  color: AppColors.black,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      autofocus: true,
                      textInputAction: TextInputAction.search,
                      onChanged: _onSearchChanged,
                      onSubmitted: _triggerSearch,
                      style: const TextStyle(
                        fontSize: 16,
                        color: AppColors.black,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Search',
                        hintStyle: const TextStyle(
                          color: Colors.grey,
                          fontSize: 16,
                        ),
                        border: UnderlineInputBorder(
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        enabledBorder: UnderlineInputBorder(
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        focusedBorder: const UnderlineInputBorder(
                          borderSide: BorderSide(
                            color: Colors.black87,
                            width: 1.2,
                          ),
                        ),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(
                      Icons.close,
                      size: 28,
                      color: Colors.black,
                    ),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Flexible(
                child: Obx(() {
                  final items = widget.items;
                  final isLoading = widget.isLoading.value;
                  final error = widget.error.value;

                  if (isLoading) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: CircularProgressIndicator(),
                      ),
                    );
                  }
                  if (error.isNotEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          error,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.errorColor),
                        ),
                      ),
                    );
                  }
                  if (!widget.searchOnOpen && _queryText.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          widget.emptyPrompt,
                          style: const TextStyle(color: Colors.grey),
                        ),
                      ),
                    );
                  }
                  if (items.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          widget.emptyResultText,
                          style: const TextStyle(color: Colors.grey),
                        ),
                      ),
                    );
                  }

                  return ListView.builder(
                    shrinkWrap: true,
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return InkWell(
                        onTap: () => Navigator.pop(context, item),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 14,
                          ),
                          child: Text(
                            widget.itemTitle(item),
                            style: const TextStyle(
                              fontSize: 14.5,
                              color: Colors.black87,
                            ),
                          ),
                        ),
                      );
                    },
                  );
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
