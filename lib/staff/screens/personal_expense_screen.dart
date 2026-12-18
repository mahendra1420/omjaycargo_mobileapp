import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:omjaycargo/assets/app_colors.dart';

import '../../data/shared_preference.dart';
import '../models/personal_expense_models.dart';
import '../services/auth_service.dart';
import '../services/hrms_expense_service.dart';
import '../widgets/staff_ui.dart';

/// Staff Personal Expenses screen integrating:
/// - `POST /api/personal-expenses` (multipart/form-data when uploading `bill_image`)
/// - `GET /api/personal-expenses/{employee_id}?email=...&status=...`
class PersonalExpenseScreen extends StatefulWidget {
  final String? employeeId;
  final String? email;
  final AuthService? authService;
  final HrmsExpenseService? expenseService;
  final List<PersonalExpense>? initialExpenses;
  final int initialTabIndex;
  final Future<XFile?> Function(ImageSource source)? imagePickerOverride;

  const PersonalExpenseScreen({
    super.key,
    this.employeeId,
    this.email,
    this.authService,
    this.expenseService,
    this.initialExpenses,
    this.initialTabIndex = 0,
    this.imagePickerOverride,
  });

  @override
  State<PersonalExpenseScreen> createState() => _PersonalExpenseScreenState();
}

class _PersonalExpenseScreenState extends State<PersonalExpenseScreen>
    with SingleTickerProviderStateMixin {
  late final AuthService _auth;
  late final HrmsExpenseService _expenseService;
  late final TabController _tabController;
  final ImagePicker _picker = ImagePicker();

  final _formKey = GlobalKey<FormState>();
  final _expenseForCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  DateTime _expenseDate = DateTime.now();
  XFile? _selectedBillFile;
  int? _selectedBillBytesLen;
  Uint8List? _selectedBillBytes;

  List<PersonalExpense> _expenses = [];
  String _statusFilter = 'all';
  bool _loadingHistory = true;
  bool _submitting = false;
  String? _historyError;

  static final DateFormat _apiDateFormat = DateFormat('yyyy-MM-dd');
  static final DateFormat _displayDateFormat = DateFormat('d MMM y');

  static const List<({String value, String label})> _statusFilters = [
    (value: 'all', label: 'All'),
    (value: 'pending', label: 'Pending'),
    (value: 'approved', label: 'Approved'),
    (value: 'rejected', label: 'Rejected'),
  ];

  @override
  void initState() {
    super.initState();
    _auth = widget.authService ?? AuthService();
    _expenseService = widget.expenseService ?? HrmsExpenseService();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 1),
    );

    if (widget.initialExpenses != null) {
      _expenses = List<PersonalExpense>.from(widget.initialExpenses!);
      _loadingHistory = false;
    } else {
      _loadExpenses();
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _expenseForCtrl.dispose();
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  String get _resolvedEmployeeId {
    final widgetId = widget.employeeId?.trim() ?? '';
    if (int.tryParse(widgetId) != null) return widgetId;
    final authUid = _auth.currentUser?.uid.trim() ?? '';
    if (authUid.isNotEmpty) return authUid;
    return widgetId;
  }

  String get _resolvedEmail {
    final raw =
        widget.email ?? _auth.currentUser?.email ?? PreferenceManager.getEmail();
    return raw.trim();
  }

  Future<void> _loadExpenses() async {
    final empId = _resolvedEmployeeId;
    if (empId.isEmpty) {
      setState(() {
        _loadingHistory = false;
        _historyError = 'Not signed in.';
      });
      return;
    }

    setState(() {
      _loadingHistory = true;
      _historyError = null;
    });

    try {
      final list = await _expenseService.getPersonalExpenses(
        empId,
        email: _resolvedEmail,
        status: _statusFilter == 'all' ? null : _statusFilter,
      );
      if (!mounted) return;
      setState(() {
        _expenses = list;
        _loadingHistory = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingHistory = false;
        _historyError = 'Failed to load expenses: $e';
      });
    }
  }

  Future<void> _pickExpenseDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _expenseDate,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (picked == null || !mounted) return;
    setState(() => _expenseDate = picked);
  }

  Future<void> _pickBillImage(ImageSource source) async {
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
          ? file.name
          : file.path.split(RegExp(r'[\\/]')).last;

      final error = HrmsExpenseService.validateBillImageMeta(
        fileName: name,
        byteLength: size,
      );
      if (error != null) {
        if (!mounted) return;
        _showSnack(error, isError: true);
        return;
      }

      if (!mounted) return;
      setState(() {
        _selectedBillFile = file;
        _selectedBillBytesLen = size;
        _selectedBillBytes = inlineBytes;
      });
    } catch (e) {
      if (!mounted) return;
      _showSnack('Failed to pick bill image: $e', isError: true);
    }
  }

  void _clearBillImage() {
    setState(() {
      _selectedBillFile = null;
      _selectedBillBytesLen = null;
      _selectedBillBytes = null;
    });
  }

  Future<void> _submitExpense() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final empId = _resolvedEmployeeId;
    if (empId.isEmpty) {
      _showSnack('Missing employee session.', isError: true);
      return;
    }

    final amount = double.tryParse(_amountCtrl.text.trim());
    if (amount == null || amount <= 0) {
      _showSnack('Please enter a valid expense amount.', isError: true);
      return;
    }

    setState(() => _submitting = true);
    try {
      final billFile = _selectedBillFile;
      final inlineBytes = _selectedBillBytes;
      final message = await _expenseService.submitPersonalExpense(
        employeeId: empId,
        email: _resolvedEmail,
        personalExpenses: amount,
        expenseFor: _expenseForCtrl.text,
        expenseDate: _apiDateFormat.format(_expenseDate),
        notes: _notesCtrl.text,
        billImagePath: inlineBytes == null ? billFile?.path : null,
        billImageName: billFile?.name,
        billImageBytes: inlineBytes,
      );
      if (!mounted) return;
      _expenseForCtrl.clear();
      _amountCtrl.clear();
      _notesCtrl.clear();
      setState(() {
        _expenseDate = DateTime.now();
        _selectedBillFile = null;
        _selectedBillBytesLen = null;
        _selectedBillBytes = null;
        _submitting = false;
      });
      _showSnack(message, isError: false);
      await _loadExpenses();
      if (mounted) {
        _tabController.animateTo(1);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _showSnack('$e', isError: true);
    }
  }

  void _showSnack(String message, {required bool isError}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
      ),
    );
  }

  String _formatBytes(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    }
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }

  void _showBillPreviewDialog({
    String? localPath,
    Uint8List? localBytes,
    String? networkUrl,
  }) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppColors.white,
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Bill Image',
                      style: TextStyle(
                        color: AppColors.secoundPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close, color: AppColors.primary),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.65,
              ),
              child: InteractiveViewer(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: localBytes != null
                      ? Image.memory(
                          localBytes,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const _BrokenImageView(),
                        )
                      : localPath != null
                          ? Image.file(
                              File(localPath),
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) =>
                                  const _BrokenImageView(),
                            )
                          : Image.network(
                          networkUrl ?? '',
                          fit: BoxFit.contain,
                          loadingBuilder: (context, child, progress) {
                            if (progress == null) return child;
                            return const Padding(
                              padding: EdgeInsets.all(40),
                              child: CircularProgressIndicator(
                                color: AppColors.primary,
                              ),
                            );
                          },
                          errorBuilder: (_, __, ___) => const _BrokenImageView(),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.allScreenBGColor,
      appBar: omJayStaffAppBar(
        context,
        title: 'Personal Expenses',
        actions: [
          OmJayIconBox(
            onTap: _loadExpenses,
            fallbackIcon: Icons.refresh,
            iconColor: AppColors.secoundPrimary,
            tooltip: 'Refresh',
            margin: const EdgeInsets.only(right: 12),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.primary,
          indicatorWeight: 3,
          labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.secoundPrimary,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold),
          tabs: const [
            Tab(icon: Icon(Icons.add_card_outlined), text: 'Add Expense'),
            Tab(icon: Icon(Icons.receipt_long_outlined), text: 'Expense History'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildAddExpenseTab(),
          _buildHistoryTab(),
        ],
      ),
    );
  }

  Widget _buildAddExpenseTab() {
    final billFile = _selectedBillFile;
    final hasBill = billFile != null;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Form(
        key: _formKey,
        child: OmJayBottomAccentCard(
          accentColor: AppColors.secoundPrimary,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              omJayFieldLabel('Expense For', required: true),
              const SizedBox(height: 6),
              TextFormField(
                controller: _expenseForCtrl,
                textCapitalization: TextCapitalization.sentences,
                decoration: omJayInputDecoration(
                  hintText: 'e.g. Fuel, Toll, Travel, Lunch',
                  prefixIcon: Icons.shopping_bag_outlined,
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'Please enter what the expense was for';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        omJayFieldLabel('Amount (₹)', required: true),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: _amountCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'^\d*\.?\d{0,2}$'),
                            ),
                          ],
                          decoration: omJayInputDecoration(
                            hintText: 'e.g. 450',
                            prefixIcon: Icons.currency_rupee,
                          ),
                          validator: (v) {
                            final parsed = double.tryParse((v ?? '').trim());
                            if (parsed == null || parsed <= 0) {
                              return 'Enter valid amount';
                            }
                            return null;
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        omJayFieldLabel('Expense Date', required: true),
                        const SizedBox(height: 6),
                        InkWell(
                          onTap: _pickExpenseDate,
                          borderRadius: BorderRadius.circular(10),
                          child: InputDecorator(
                            decoration: omJayInputDecoration(
                              prefixIcon: Icons.calendar_today,
                            ),
                            child: Text(
                              _displayDateFormat.format(_expenseDate),
                              style: const TextStyle(
                                color: AppColors.black,
                                fontWeight: FontWeight.w600,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              omJayFieldLabel('Notes', required: false),
              const SizedBox(height: 6),
              TextFormField(
                controller: _notesCtrl,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: omJayInputDecoration(
                  hintText: 'Optional details or remarks',
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  omJayFieldLabel('Bill Image (Optional)', required: false),
                  const Text(
                    'JPG, PNG, WEBP • Max 5 MB',
                    style: TextStyle(
                      color: AppColors.dullBlackColor,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (!hasBill)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.windowColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _submitting
                              ? null
                              : () => _pickBillImage(ImageSource.camera),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.secoundPrimary,
                            side: const BorderSide(
                              color: AppColors.secoundPrimary,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(Icons.camera_alt_outlined, size: 19),
                          label: const Text(
                            'Camera',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _submitting
                              ? null
                              : () => _pickBillImage(ImageSource.gallery),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            side: const BorderSide(color: AppColors.primary),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(
                            Icons.photo_library_outlined,
                            size: 19,
                          ),
                          label: const Text(
                            'Gallery',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.windowColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.secoundPrimary.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => _showBillPreviewDialog(
                          localPath:
                              _selectedBillBytes == null ? billFile.path : null,
                          localBytes: _selectedBillBytes,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: _selectedBillBytes != null
                              ? Image.memory(
                                  _selectedBillBytes!,
                                  width: 60,
                                  height: 60,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    width: 60,
                                    height: 60,
                                    color: Colors.grey.shade200,
                                    child: const Icon(
                                      Icons.receipt_outlined,
                                      color: AppColors.secoundPrimary,
                                    ),
                                  ),
                                )
                              : Image.file(
                                  File(billFile.path),
                                  width: 60,
                                  height: 60,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    width: 60,
                                    height: 60,
                                    color: Colors.grey.shade200,
                                    child: const Icon(
                                      Icons.receipt_outlined,
                                      color: AppColors.secoundPrimary,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              billFile.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.secoundPrimary,
                                fontWeight: FontWeight.bold,
                                fontSize: 13.5,
                              ),
                            ),
                            if (_selectedBillBytesLen != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                _formatBytes(_selectedBillBytesLen!),
                                style: const TextStyle(
                                  color: AppColors.dullBlackColor,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                            const SizedBox(height: 4),
                            GestureDetector(
                              onTap: () => _pickBillImage(ImageSource.gallery),
                              child: const Text(
                                'Change image',
                                style: TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: _submitting ? null : _clearBillImage,
                        tooltip: 'Remove Bill Image',
                        icon: const Icon(
                          Icons.close,
                          color: AppColors.errorColor,
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 22),
              FilledButton.icon(
                style: omJayPrimaryButtonStyle(color: AppColors.primary),
                onPressed: _submitting ? null : _submitExpense,
                icon: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send),
                label: Text(
                  _submitting ? 'Submitting…' : 'Submit Expense',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHistoryTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _statusFilters.map((filter) {
                final selected = _statusFilter == filter.value;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(filter.label),
                    selected: selected,
                    selectedColor:
                        AppColors.secoundPrimary.withValues(alpha: 0.14),
                    backgroundColor: AppColors.white,
                    side: BorderSide(
                      color: selected
                          ? AppColors.secoundPrimary
                          : Colors.grey.shade300,
                    ),
                    labelStyle: TextStyle(
                      color: selected
                          ? AppColors.secoundPrimary
                          : AppColors.darkBlack,
                      fontWeight:
                          selected ? FontWeight.bold : FontWeight.w500,
                    ),
                    onSelected: (isSelected) {
                      if (!isSelected || _statusFilter == filter.value) return;
                      setState(() => _statusFilter = filter.value);
                      _loadExpenses();
                    },
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        Expanded(child: _buildHistoryContent()),
      ],
    );
  }

  Widget _buildHistoryContent() {
    if (_loadingHistory) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }
    if (_historyError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: OmJayBottomAccentCard(
            accentColor: AppColors.errorColor,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_off,
                  size: 56,
                  color: AppColors.errorColor,
                ),
                const SizedBox(height: 12),
                Text(_historyError!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton.icon(
                  style: omJayPrimaryButtonStyle(),
                  onPressed: _loadExpenses,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (_expenses.isEmpty) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _loadExpenses,
        child: ListView(
          children: [
            const SizedBox(height: 120),
            const Icon(
              Icons.receipt_long_outlined,
              size: 64,
              color: AppColors.extraLightGrey,
            ),
            const SizedBox(height: 12),
            Center(
              child: Text(
                _statusFilter == 'all'
                    ? 'No personal expenses yet.'
                    : 'No $_statusFilter expenses found.',
                style: const TextStyle(color: AppColors.dullBlackColor),
              ),
            ),
          ],
        ),
      );
    }

    final totalAmount =
        _expenses.fold<double>(0, (sum, item) => sum + item.amount);
    final totalAmountLabel = totalAmount == totalAmount.roundToDouble()
        ? '₹${totalAmount.toInt()}'
        : '₹${totalAmount.toStringAsFixed(2)}';
    final pendingCount = _expenses
        .where((e) => e.status.trim().toLowerCase() == 'pending')
        .length;
    final approvedCount = _expenses
        .where((e) => e.status.trim().toLowerCase() == 'approved')
        .length;

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _loadExpenses,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
        itemCount: _expenses.length + 1,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          if (index == 0) {
            return Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
              decoration: BoxDecoration(
                color: AppColors.windowColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Row(
                children: [
                  _SummaryStat(
                    label: 'Total (${_expenses.length})',
                    value: totalAmountLabel,
                    color: AppColors.secoundPrimary,
                  ),
                  _VerticalDivider(),
                  _SummaryStat(
                    label: 'Pending',
                    value: '$pendingCount',
                    color: AppColors.bookingStatusApproved,
                  ),
                  _VerticalDivider(),
                  _SummaryStat(
                    label: 'Approved',
                    value: '$approvedCount',
                    color: AppColors.bookingStatusSettled,
                  ),
                ],
              ),
            );
          }

          final expense = _expenses[index - 1];
          final statusLower = expense.status.trim().toLowerCase();
          final statusColor = statusLower == 'approved'
              ? AppColors.bookingStatusSettled
              : statusLower == 'rejected'
                  ? AppColors.errorColor
                  : AppColors.bookingStatusApproved;
          final statusIcon = statusLower == 'approved'
              ? Icons.check_circle_outline
              : statusLower == 'rejected'
                  ? Icons.cancel_outlined
                  : Icons.schedule;

          final dt = expense.expenseDateTime;
          final dateLabel = dt != null
              ? _displayDateFormat.format(dt)
              : expense.expenseDate;
          final billUrl = expense.resolvedBillImageUrl;

          return OmJayLeftAccentCard(
            accentColor: statusColor,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          expense.expenseFor.isNotEmpty
                              ? expense.expenseFor
                              : 'Personal Expense',
                          style: const TextStyle(
                            color: AppColors.secoundPrimary,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: statusColor.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(statusIcon, size: 13, color: statusColor),
                            const SizedBox(width: 4),
                            Text(
                              expense.status.isEmpty
                                  ? 'PENDING'
                                  : expense.status.toUpperCase(),
                              style: TextStyle(
                                color: statusColor,
                                fontWeight: FontWeight.bold,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.windowColor,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.calendar_month_outlined,
                          size: 17,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            dateLabel,
                            style: const TextStyle(
                              color: AppColors.black,
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color:
                                AppColors.secoundPrimary.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            expense.formattedAmount,
                            style: const TextStyle(
                              color: AppColors.secoundPrimary,
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (expense.notes != null) ...[
                    const SizedBox(height: 10),
                    const Text(
                      'Notes',
                      style: TextStyle(
                        color: AppColors.dullBlackColor,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      expense.notes!,
                      style: const TextStyle(
                        color: AppColors.black,
                        fontSize: 14,
                      ),
                    ),
                  ],
                  if (billUrl != null) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () =>
                          _showBillPreviewDialog(networkUrl: billUrl),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.secoundPrimary,
                        side: BorderSide(
                          color:
                              AppColors.secoundPrimary.withValues(alpha: 0.4),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      icon: const Icon(Icons.image_outlined, size: 17),
                      label: const Text(
                        'View Bill Image',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                  if (expense.remarks != null || expense.createdAt != null) ...[
                    Divider(height: 16, color: Colors.grey.shade200),
                    if (expense.remarks != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          'Remark: ${expense.remarks}',
                          style: const TextStyle(
                            color: AppColors.darkBlack,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    if (expense.createdAt != null)
                      Text(
                        'Submitted ${DateFormat("d MMM y, h:mm a").format(expense.createdAt!)}',
                        style: const TextStyle(
                          color: AppColors.dullBlackColor,
                          fontSize: 11.5,
                        ),
                      ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _SummaryStat({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.dullBlackColor,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _VerticalDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 28, color: Colors.grey.shade300);
  }
}

class _BrokenImageView extends StatelessWidget {
  const _BrokenImageView();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.broken_image_outlined,
            size: 48,
            color: AppColors.extraLightGrey,
          ),
          SizedBox(height: 8),
          Text(
            'Unable to load bill image.',
            style: TextStyle(color: AppColors.dullBlackColor),
          ),
        ],
      ),
    );
  }
}
