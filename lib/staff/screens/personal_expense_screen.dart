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
import '../widgets/staff_drawer.dart';
import '../widgets/staff_ui.dart';
import 'employees_screen.dart';
import 'history_screen.dart';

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
  final bool embedded;
  final ScrollController? scrollController;
  final VoidCallback? onOpenDrawer;

  const PersonalExpenseScreen({
    super.key,
    this.employeeId,
    this.email,
    this.authService,
    this.expenseService,
    this.initialExpenses,
    this.initialTabIndex = 0,
    this.imagePickerOverride,
    this.embedded = false,
    this.scrollController,
    this.onOpenDrawer,
  });

  @override
  State<PersonalExpenseScreen> createState() => _PersonalExpenseScreenState();
}

class _PersonalExpenseScreenState extends State<PersonalExpenseScreen>
    with SingleTickerProviderStateMixin {
  static const Color _stitchDarkSheet = Color(0xFF1A222D);
  static const Color _stitchSurfaceContainer = Color(0xFFF4F6F5);
  static const Color _stitchNavyTint = Color(0xFFE9F1FF);
  static const Color _stitchOutlineVariant = Color(0xFFD9DDE2);
  static const Color _stitchTextMuted = Color(0xFF666666);

  late final AuthService _auth;
  late final HrmsExpenseService _expenseService;
  late final TabController _tabController;
  ScrollController? _ownedScrollController;
  ScrollController get _scrollController =>
      widget.scrollController ?? (_ownedScrollController ??= ScrollController());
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
    )..addListener(_onTabChanged);

    if (widget.initialExpenses != null) {
      _expenses = List<PersonalExpense>.from(widget.initialExpenses!);
      _loadingHistory = false;
    } else {
      _loadExpenses();
    }
  }

  void _onTabChanged() {
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _ownedScrollController?.dispose();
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

  String _formatAmount(double amount) {
    if (amount == amount.roundToDouble()) {
      return '₹${amount.toInt()}';
    }
    return '₹${amount.toStringAsFixed(2)}';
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
                              errorBuilder: (_, __, ___) =>
                                  const _BrokenImageView(),
                            ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openAttendanceScreen() {
    final empId = _resolvedEmployeeId;
    Navigator.pushReplacement(
      context,
      omJayNoTransitionRoute(
        (_) => HistoryScreen(
          employeeId: empId.isNotEmpty ? empId : null,
          authService: widget.authService,
        ),
      ),
    );
  }

  void _openProfileScreen() {
    Navigator.pushReplacement(
      context,
      omJayNoTransitionRoute(
        (_) => EmployeesScreen(
          authService: widget.authService,
        ),
      ),
    );
  }

  InputDecoration _stitchInputDecoration({
    String? hintText,
    IconData? prefixIcon,
    Color? fillColor,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: _stitchOutlineVariant),
    );
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(
        color: _stitchTextMuted,
        fontSize: 13.5,
      ),
      prefixIcon: prefixIcon != null
          ? Icon(prefixIcon, size: 20, color: AppColors.secoundPrimary)
          : null,
      filled: true,
      fillColor: fillColor ?? AppColors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      border: border,
      enabledBorder: border,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.secoundPrimary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.errorColor),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.errorColor, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAddTab = _tabController.index == 0;
    final Widget tabHeroBand = _buildStitchTabBand(isAddTab);

    final content = OmJayStitchFixedBody(
      header: OmJayStitchAppBar(
        title: 'Personal Expenses',
        subtitle: 'Claim & Reimbursement',
        leading: OmJayStitchMenuButton(onTap: widget.onOpenDrawer),
      ),
      child: isAddTab
          ? OmJayStitchScrollPane(
              key: const ValueKey('expense_add_scroll'),
              controller: _scrollController,
              onRefresh: _loadExpenses,
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  tabHeroBand,
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                    child: _buildAddExpenseTab(),
                  ),
                ],
              ),
            )
          : _buildHistoryContent(tabHeroBand: tabHeroBand),
    );

    if (widget.embedded) {
      return Container(
        color: _stitchSurfaceContainer,
        child: content,
      );
    }

    return Scaffold(
      backgroundColor: _stitchSurfaceContainer,
      drawer: OmJayStaffDrawer(
        activeTab: OmJayStaffNavTab.expenses,
        authService: _auth,
        staffId: _resolvedEmployeeId,
        email: widget.email,
      ),
      bottomNavigationBar: _buildStitchBottomNav(),
      body: content,
    );
  }

  Widget _buildStitchTabBand(bool isAddTab) {
    return OmJayStitchHeroBand(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: AppColors.white.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Expanded(
              child: _buildSegmentedTab(
                icon: Icons.add_card_outlined,
                label: 'Add Expense',
                selected: isAddTab,
                onTap: () => _tabController.animateTo(0),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: _buildSegmentedTab(
                icon: Icons.receipt_long_outlined,
                label: 'Expense History',
                selected: !isAddTab,
                onTap: () => _tabController.animateTo(1),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSegmentedTab({
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? AppColors.white : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      elevation: selected ? 1 : 0,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? AppColors.black : _stitchNavyTint,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? AppColors.black : _stitchNavyTint,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFieldTitle(String label, {bool required = false}) {
    return Text.rich(
      TextSpan(
        text: label,
        style: const TextStyle(
          color: AppColors.black,
          fontSize: 14.5,
          fontWeight: FontWeight.bold,
        ),
        children: required
            ? const [
                TextSpan(
                  text: ' *',
                  style: TextStyle(
                    color: AppColors.secoundPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ]
            : const [],
      ),
    );
  }

  Widget _buildAddExpenseTab() {
    final billFile = _selectedBillFile;
    final hasBill = billFile != null;

    return Form(
      key: _formKey,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _stitchOutlineVariant),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildFieldTitle('Expense For', required: true),
            const SizedBox(height: 6),
            TextFormField(
              controller: _expenseForCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: _stitchInputDecoration(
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
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildFieldTitle('Amount (₹)', required: true),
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
                        decoration: _stitchInputDecoration(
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
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildFieldTitle('Expense Date', required: true),
                      const SizedBox(height: 6),
                      InkWell(
                        onTap: _pickExpenseDate,
                        borderRadius: BorderRadius.circular(10),
                        child: InputDecorator(
                          decoration: _stitchInputDecoration(
                            prefixIcon: Icons.calendar_today,
                            fillColor: _stitchSurfaceContainer,
                          ),
                          child: Text(
                            _displayDateFormat.format(_expenseDate),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.black,
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _buildFieldTitle('Notes'),
            const SizedBox(height: 6),
            TextFormField(
              controller: _notesCtrl,
              minLines: 2,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: _stitchInputDecoration(
                hintText: 'Optional details or remarks',
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 2,
              children: [
                _buildFieldTitle('Bill Image (Optional)'),
                const Text(
                  'JPG, PNG, WEBP • Max 5 MB',
                  style: TextStyle(
                    color: _stitchTextMuted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (!hasBill)
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _stitchSurfaceContainer,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _stitchOutlineVariant),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _submitting
                            ? null
                            : () => _pickBillImage(ImageSource.camera),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: AppColors.white,
                          foregroundColor: AppColors.secoundPrimary,
                          side: const BorderSide(
                            color: AppColors.secoundPrimary,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.photo_camera_outlined, size: 18),
                        label: const Text(
                          'Camera',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _submitting
                            ? null
                            : () => _pickBillImage(ImageSource.gallery),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: AppColors.white,
                          foregroundColor: AppColors.black,
                          side: const BorderSide(color: _stitchDarkSheet),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon:
                            const Icon(Icons.photo_library_outlined, size: 18),
                        label: const Text(
                          'Gallery',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5,
                          ),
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
                  color: _stitchSurfaceContainer,
                  borderRadius: BorderRadius.circular(14),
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
                        borderRadius: BorderRadius.circular(10),
                        child: _selectedBillBytes != null
                            ? Image.memory(
                                _selectedBillBytes!,
                                width: 60,
                                height: 60,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    _buildBillFallbackBox(),
                              )
                            : Image.file(
                                File(billFile.path),
                                width: 60,
                                height: 60,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    _buildBillFallbackBox(),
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
                                color: _stitchTextMuted,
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
                                color: AppColors.secoundPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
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
            const SizedBox(height: 18),
            SizedBox(
              height: 48,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: _stitchDarkSheet,
                  foregroundColor: AppColors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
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
                    : const Icon(Icons.send, size: 18),
                label: Text(
                  _submitting ? 'Submitting…' : 'Submit Expense',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBillFallbackBox() {
    return Container(
      width: 60,
      height: 60,
      color: Colors.grey.shade200,
      child: const Icon(
        Icons.receipt_outlined,
        color: AppColors.secoundPrimary,
      ),
    );
  }

  Widget _buildExpensePinnedControls() {
    final pendingList = _expenses
        .where((e) => e.status.trim().toLowerCase() == 'pending')
        .toList(growable: false);
    final showPendingKpi =
        _statusFilter == 'all' || _statusFilter == 'pending';
    final kpiLabel = showPendingKpi
        ? 'Pending Approval'
        : 'Total ${_statusFilter[0].toUpperCase()}${_statusFilter.substring(1)}';
    final kpiAmount = (showPendingKpi ? pendingList : _expenses)
        .fold<double>(0, (sum, item) => sum + item.amount);
    final claimCount = _expenses.length;
    final claimPillText =
        '$claimCount ${claimCount == 1 ? 'Claim' : 'Claims'}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _statusFilters.map((filter) {
                final selected = _statusFilter == filter.value;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(filter.label),
                    selected: selected,
                    showCheckmark: false,
                    selectedColor: _stitchDarkSheet,
                    backgroundColor: AppColors.white,
                    side: BorderSide(
                      color:
                          selected ? _stitchDarkSheet : _stitchOutlineVariant,
                    ),
                    labelStyle: TextStyle(
                      color: selected ? AppColors.white : AppColors.black,
                      fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                      fontSize: 13,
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
          if (!_loadingHistory &&
              _historyError == null &&
              _expenses.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _stitchOutlineVariant),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          kpiLabel,
                          style: const TextStyle(
                            color: _stitchTextMuted,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _formatAmount(kpiAmount),
                          style: const TextStyle(
                            color: AppColors.secoundPrimary,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.2,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _stitchDarkSheet,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      claimPillText,
                      style: const TextStyle(
                        color: AppColors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHistoryContent({required Widget tabHeroBand}) {
    final Widget controlsSection = _buildExpensePinnedControls();

    Widget wrapState(Widget stateWidget) {
      return OmJayStitchCenteredPane(
        key: const ValueKey('expense_history_state_scroll'),
        controller: _scrollController,
        onRefresh: _loadExpenses,
        topHeader: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            tabHeroBand,
            controlsSection,
          ],
        ),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: stateWidget,
      );
    }

    if (_loadingHistory) {
      return wrapState(
        const CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (_historyError != null) {
      return wrapState(
        OmJayBottomAccentCard(
          accentColor: AppColors.errorColor,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off,
                size: 52,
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
      );
    }

    if (_expenses.isEmpty) {
      return wrapState(
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 20),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _stitchOutlineVariant),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.receipt_long_outlined,
                size: 56,
                color: AppColors.extraLightGrey,
              ),
              const SizedBox(height: 12),
              Text(
                _statusFilter == 'all'
                    ? 'No personal expenses yet.'
                    : 'No $_statusFilter expenses found.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _stitchTextMuted,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _loadExpenses,
      child: ListView.builder(
        key: const ValueKey('expense_history_list'),
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        itemCount: _expenses.length + 2,
        itemBuilder: (_, index) {
          if (index == 0) return tabHeroBand;
          if (index == 1) return controlsSection;
          final itemIdx = index - 2;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              itemIdx == _expenses.length - 1 ? 20 : 12,
            ),
            child: _buildStitchExpenseCard(_expenses[itemIdx]),
          );
        },
      ),
    );
  }

  Widget _buildStitchExpenseCard(PersonalExpense expense) {
    final statusLower = expense.status.trim().toLowerCase();
    final isApproved = statusLower == 'approved';
    final isRejected = statusLower == 'rejected';
    final statusText =
        expense.status.isEmpty ? 'PENDING' : expense.status.toUpperCase();

    final dt = expense.expenseDateTime;
    final dateLabel =
        dt != null ? _displayDateFormat.format(dt) : expense.expenseDate;
    final subtitleParts = <String>[
      dateLabel,
      if (expense.notes != null && expense.notes!.trim().isNotEmpty)
        expense.notes!.trim(),
    ];
    final billUrl = expense.resolvedBillImageUrl;

    final Color badgeBg = isApproved
        ? AppColors.secoundPrimary
        : isRejected
            ? AppColors.errorColor
            : AppColors.white;
    final Color badgeTextColor =
        (isApproved || isRejected) ? AppColors.white : AppColors.secoundPrimary;
    final Color? badgeBorderColor = (isApproved || isRejected)
        ? null
        : AppColors.secoundPrimary;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _stitchOutlineVariant),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      expense.expenseFor.isNotEmpty
                          ? expense.expenseFor
                          : 'Personal Expense',
                      style: const TextStyle(
                        color: AppColors.black,
                        fontSize: 16.5,
                        fontWeight: FontWeight.bold,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitleParts.join(' • '),
                      style: const TextStyle(
                        color: _stitchTextMuted,
                        fontSize: 12,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(999),
                  border: badgeBorderColor != null
                      ? Border.all(color: badgeBorderColor)
                      : null,
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    color: badgeTextColor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: _stitchOutlineVariant),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      expense.formattedAmount,
                      style: const TextStyle(
                        color: AppColors.black,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (billUrl != null)
                Flexible(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _showBillPreviewDialog(networkUrl: billUrl),
                    child: const Padding(
                      padding:
                          EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.image_outlined,
                            size: 16,
                            color: AppColors.secoundPrimary,
                          ),
                          SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'View Bill Image',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.secoundPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else if (expense.remarks != null)
                Flexible(
                  child: Text(
                    expense.remarks!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _stitchTextMuted,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
          if ((billUrl != null && expense.remarks != null) ||
              expense.createdAt != null) ...[
            const SizedBox(height: 8),
            if (expense.remarks != null)
              Text(
                'Remark: ${expense.remarks}',
                style: const TextStyle(
                  color: AppColors.darkBlack,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            if (expense.createdAt != null)
              Text(
                'Submitted ${DateFormat("d MMM y, h:mm a").format(expense.createdAt!)}',
                style: const TextStyle(
                  color: _stitchTextMuted,
                  fontSize: 11.5,
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildStitchBottomNav() {
    return OmJayStitchBottomNav(
      activeTab: OmJayStaffNavTab.expenses,
      onHomeTap: () => Navigator.of(context).popUntil((r) => r.isFirst),
      onAttendanceTap: _openAttendanceScreen,
      onExpensesTap: () => omJayScrollToTop(_scrollController),
      onProfileTap: _openProfileScreen,
    );
  }

  // ==================== OLD PERSONAL EXPENSE UI (COMMENTED) ====================
  // @override
  // Widget build(BuildContext context) {
  //   return Scaffold(
  //     backgroundColor: AppColors.allScreenBGColor,
  //     appBar: omJayStaffAppBar(
  //       context,
  //       title: 'Personal Expenses',
  //       actions: [
  //         OmJayIconBox(
  //           onTap: _loadExpenses,
  //           fallbackIcon: Icons.refresh,
  //           iconColor: AppColors.secoundPrimary,
  //           tooltip: 'Refresh',
  //           margin: const EdgeInsets.only(right: 12),
  //         ),
  //       ],
  //       bottom: TabBar(
  //         controller: _tabController,
  //         indicatorColor: AppColors.primary,
  //         indicatorWeight: 3,
  //         labelColor: AppColors.primary,
  //         unselectedLabelColor: AppColors.secoundPrimary,
  //         labelStyle: const TextStyle(fontWeight: FontWeight.bold),
  //         tabs: const [
  //           Tab(icon: Icon(Icons.add_card_outlined), text: 'Add Expense'),
  //           Tab(icon: Icon(Icons.receipt_long_outlined), text: 'Expense History'),
  //         ],
  //       ),
  //     ),
  //     body: TabBarView(
  //       controller: _tabController,
  //       children: [
  //         _buildAddExpenseTab(),
  //         _buildHistoryTab(),
  //       ],
  //     ),
  //   );
  // }
  //
  // Widget _buildAddExpenseTab() {
  //   final billFile = _selectedBillFile;
  //   final hasBill = billFile != null;
  //
  //   return SingleChildScrollView(
  //     padding: const EdgeInsets.all(18),
  //     child: Form(
  //       key: _formKey,
  //       child: OmJayBottomAccentCard(
  //         accentColor: AppColors.secoundPrimary,
  //         padding: const EdgeInsets.all(16),
  //         child: Column(
  //           crossAxisAlignment: CrossAxisAlignment.stretch,
  //           children: [
  //             omJayFieldLabel('Expense For', required: true),
  //             const SizedBox(height: 6),
  //             TextFormField(
  //               controller: _expenseForCtrl,
  //               textCapitalization: TextCapitalization.sentences,
  //               decoration: omJayInputDecoration(
  //                 hintText: 'e.g. Fuel, Toll, Travel, Lunch',
  //                 prefixIcon: Icons.shopping_bag_outlined,
  //               ),
  //               validator: (v) {
  //                 if (v == null || v.trim().isEmpty) {
  //                   return 'Please enter what the expense was for';
  //                 }
  //                 return null;
  //               },
  //             ),
  //             const SizedBox(height: 16),
  //             Row(
  //               crossAxisAlignment: CrossAxisAlignment.start,
  //               children: [
  //                 Expanded(
  //                   child: Column(
  //                     crossAxisAlignment: CrossAxisAlignment.start,
  //                     children: [
  //                       omJayFieldLabel('Amount (₹)', required: true),
  //                       const SizedBox(height: 6),
  //                       TextFormField(
  //                         controller: _amountCtrl,
  //                         keyboardType: const TextInputType.numberWithOptions(
  //                           decimal: true,
  //                         ),
  //                         inputFormatters: [
  //                           FilteringTextInputFormatter.allow(
  //                             RegExp(r'^\d*\.?\d{0,2}$'),
  //                           ),
  //                         ],
  //                         decoration: omJayInputDecoration(
  //                           hintText: 'e.g. 450',
  //                           prefixIcon: Icons.currency_rupee,
  //                         ),
  //                         validator: (v) {
  //                           final parsed = double.tryParse((v ?? '').trim());
  //                           if (parsed == null || parsed <= 0) {
  //                             return 'Enter valid amount';
  //                           }
  //                           return null;
  //                         },
  //                       ),
  //                     ],
  //                   ),
  //                 ),
  //                 const SizedBox(width: 12),
  //                 Expanded(
  //                   child: Column(
  //                     crossAxisAlignment: CrossAxisAlignment.start,
  //                     children: [
  //                       omJayFieldLabel('Expense Date', required: true),
  //                       const SizedBox(height: 6),
  //                       InkWell(
  //                         onTap: _pickExpenseDate,
  //                         borderRadius: BorderRadius.circular(10),
  //                         child: InputDecorator(
  //                           decoration: omJayInputDecoration(
  //                             prefixIcon: Icons.calendar_today,
  //                           ),
  //                           child: Text(
  //                             _displayDateFormat.format(_expenseDate),
  //                             style: const TextStyle(
  //                               color: AppColors.black,
  //                               fontWeight: FontWeight.w600,
  //                               fontSize: 13.5,
  //                             ),
  //                           ),
  //                         ),
  //                       ),
  //                     ],
  //                   ),
  //                 ),
  //               ],
  //             ),
  //             const SizedBox(height: 16),
  //             omJayFieldLabel('Notes', required: false),
  //             const SizedBox(height: 6),
  //             TextFormField(
  //               controller: _notesCtrl,
  //               maxLines: 3,
  //               textCapitalization: TextCapitalization.sentences,
  //               decoration: omJayInputDecoration(
  //                 hintText: 'Optional details or remarks',
  //               ),
  //             ),
  //             const SizedBox(height: 16),
  //             Row(
  //               mainAxisAlignment: MainAxisAlignment.spaceBetween,
  //               children: [
  //                 omJayFieldLabel('Bill Image (Optional)', required: false),
  //                 const Text(
  //                   'JPG, PNG, WEBP • Max 5 MB',
  //                   style: TextStyle(
  //                     color: AppColors.dullBlackColor,
  //                     fontSize: 11.5,
  //                     fontWeight: FontWeight.w600,
  //                   ),
  //                 ),
  //               ],
  //             ),
  //             const SizedBox(height: 8),
  //             if (!hasBill)
  //               Container(
  //                 padding: const EdgeInsets.all(12),
  //                 decoration: BoxDecoration(
  //                   color: AppColors.windowColor,
  //                   borderRadius: BorderRadius.circular(12),
  //                   border: Border.all(color: Colors.grey.shade300),
  //                 ),
  //                 child: Row(
  //                   children: [
  //                     Expanded(
  //                       child: OutlinedButton.icon(
  //                         onPressed: _submitting
  //                             ? null
  //                             : () => _pickBillImage(ImageSource.camera),
  //                         style: OutlinedButton.styleFrom(
  //                           foregroundColor: AppColors.secoundPrimary,
  //                           side: const BorderSide(
  //                             color: AppColors.secoundPrimary,
  //                           ),
  //                           padding: const EdgeInsets.symmetric(vertical: 12),
  //                           shape: RoundedRectangleBorder(
  //                             borderRadius: BorderRadius.circular(10),
  //                           ),
  //                         ),
  //                         icon: const Icon(Icons.camera_alt_outlined, size: 19),
  //                         label: const Text(
  //                           'Camera',
  //                           style: TextStyle(fontWeight: FontWeight.bold),
  //                         ),
  //                       ),
  //                     ),
  //                     const SizedBox(width: 10),
  //                     Expanded(
  //                       child: OutlinedButton.icon(
  //                         onPressed: _submitting
  //                             ? null
  //                             : () => _pickBillImage(ImageSource.gallery),
  //                         style: OutlinedButton.styleFrom(
  //                           foregroundColor: AppColors.primary,
  //                           side: const BorderSide(color: AppColors.primary),
  //                           padding: const EdgeInsets.symmetric(vertical: 12),
  //                           shape: RoundedRectangleBorder(
  //                             borderRadius: BorderRadius.circular(10),
  //                           ),
  //                         ),
  //                         icon: const Icon(
  //                           Icons.photo_library_outlined,
  //                           size: 19,
  //                         ),
  //                         label: const Text(
  //                           'Gallery',
  //                           style: TextStyle(fontWeight: FontWeight.bold),
  //                         ),
  //                       ),
  //                     ),
  //                   ],
  //                 ),
  //               )
  //             else
  //               Container(
  //                 padding: const EdgeInsets.all(10),
  //                 decoration: BoxDecoration(
  //                   color: AppColors.windowColor,
  //                   borderRadius: BorderRadius.circular(12),
  //                   border: Border.all(
  //                     color: AppColors.secoundPrimary.withValues(alpha: 0.4),
  //                   ),
  //                 ),
  //                 child: Row(
  //                   children: [
  //                     GestureDetector(
  //                       onTap: () => _showBillPreviewDialog(
  //                         localPath:
  //                             _selectedBillBytes == null ? billFile.path : null,
  //                         localBytes: _selectedBillBytes,
  //                       ),
  //                       child: ClipRRect(
  //                         borderRadius: BorderRadius.circular(8),
  //                         child: _selectedBillBytes != null
  //                             ? Image.memory(
  //                                 _selectedBillBytes!,
  //                                 width: 60,
  //                                 height: 60,
  //                                 fit: BoxFit.cover,
  //                                 errorBuilder: (_, __, ___) => Container(
  //                                   width: 60,
  //                                   height: 60,
  //                                   color: Colors.grey.shade200,
  //                                   child: const Icon(
  //                                     Icons.receipt_outlined,
  //                                     color: AppColors.secoundPrimary,
  //                                   ),
  //                                 ),
  //                               )
  //                             : Image.file(
  //                                 File(billFile.path),
  //                                 width: 60,
  //                                 height: 60,
  //                                 fit: BoxFit.cover,
  //                                 errorBuilder: (_, __, ___) => Container(
  //                                   width: 60,
  //                                   height: 60,
  //                                   color: Colors.grey.shade200,
  //                                   child: const Icon(
  //                                     Icons.receipt_outlined,
  //                                     color: AppColors.secoundPrimary,
  //                                   ),
  //                                 ),
  //                               ),
  //                       ),
  //                     ),
  //                     const SizedBox(width: 12),
  //                     Expanded(
  //                       child: Column(
  //                         crossAxisAlignment: CrossAxisAlignment.start,
  //                         children: [
  //                           Text(
  //                             billFile.name,
  //                             maxLines: 1,
  //                             overflow: TextOverflow.ellipsis,
  //                             style: const TextStyle(
  //                               color: AppColors.secoundPrimary,
  //                               fontWeight: FontWeight.bold,
  //                               fontSize: 13.5,
  //                             ),
  //                           ),
  //                           if (_selectedBillBytesLen != null) ...[
  //                             const SizedBox(height: 2),
  //                             Text(
  //                               _formatBytes(_selectedBillBytesLen!),
  //                               style: const TextStyle(
  //                                 color: AppColors.dullBlackColor,
  //                                 fontSize: 12,
  //                               ),
  //                             ),
  //                           ],
  //                           const SizedBox(height: 4),
  //                           GestureDetector(
  //                             onTap: () => _pickBillImage(ImageSource.gallery),
  //                             child: const Text(
  //                               'Change image',
  //                               style: TextStyle(
  //                                 color: AppColors.primary,
  //                                 fontSize: 12,
  //                                 fontWeight: FontWeight.w600,
  //                               ),
  //                             ),
  //                           ),
  //                         ],
  //                       ),
  //                     ),
  //                     IconButton(
  //                       onPressed: _submitting ? null : _clearBillImage,
  //                       tooltip: 'Remove Bill Image',
  //                       icon: const Icon(
  //                         Icons.close,
  //                         color: AppColors.errorColor,
  //                       ),
  //                     ),
  //                   ],
  //                 ),
  //               ),
  //             const SizedBox(height: 22),
  //             FilledButton.icon(
  //               style: omJayPrimaryButtonStyle(color: AppColors.primary),
  //               onPressed: _submitting ? null : _submitExpense,
  //               icon: _submitting
  //                   ? const SizedBox(
  //                       width: 18,
  //                       height: 18,
  //                       child: CircularProgressIndicator(
  //                         strokeWidth: 2,
  //                         color: Colors.white,
  //                       ),
  //                     )
  //                   : const Icon(Icons.send),
  //               label: Text(
  //                 _submitting ? 'Submitting…' : 'Submit Expense',
  //               ),
  //             ),
  //           ],
  //         ),
  //       ),
  //     ),
  //   );
  // }
  //
  // Widget _buildHistoryTab() {
  //   return Column(
  //     children: [
  //       Padding(
  //         padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
  //         child: SingleChildScrollView(
  //           scrollDirection: Axis.horizontal,
  //           child: Row(
  //             children: _statusFilters.map((filter) {
  //               final selected = _statusFilter == filter.value;
  //               return Padding(
  //                 padding: const EdgeInsets.only(right: 8),
  //                 child: ChoiceChip(
  //                   label: Text(filter.label),
  //                   selected: selected,
  //                   selectedColor:
  //                       AppColors.secoundPrimary.withValues(alpha: 0.14),
  //                   backgroundColor: AppColors.white,
  //                   side: BorderSide(
  //                     color: selected
  //                         ? AppColors.secoundPrimary
  //                         : Colors.grey.shade300,
  //                   ),
  //                   labelStyle: TextStyle(
  //                     color: selected
  //                         ? AppColors.secoundPrimary
  //                         : AppColors.darkBlack,
  //                     fontWeight:
  //                         selected ? FontWeight.bold : FontWeight.w500,
  //                   ),
  //                   onSelected: (isSelected) {
  //                     if (!isSelected || _statusFilter == filter.value) return;
  //                     setState(() => _statusFilter = filter.value);
  //                     _loadExpenses();
  //                   },
  //                 ),
  //               );
  //             }).toList(),
  //           ),
  //         ),
  //       ),
  //       Expanded(child: _buildHistoryContent()),
  //     ],
  //   );
  // }
  //
  // Widget _buildHistoryContent() {
  //   if (_loadingHistory) {
  //     return const Center(
  //       child: CircularProgressIndicator(color: AppColors.primary),
  //     );
  //   }
  //   if (_historyError != null) {
  //     return Center(
  //       child: Padding(
  //         padding: const EdgeInsets.all(24),
  //         child: OmJayBottomAccentCard(
  //           accentColor: AppColors.errorColor,
  //           child: Column(
  //             mainAxisSize: MainAxisSize.min,
  //             children: [
  //               const Icon(
  //                 Icons.cloud_off,
  //                 size: 56,
  //                 color: AppColors.errorColor,
  //               ),
  //               const SizedBox(height: 12),
  //               Text(_historyError!, textAlign: TextAlign.center),
  //               const SizedBox(height: 16),
  //               FilledButton.icon(
  //                 style: omJayPrimaryButtonStyle(),
  //                 onPressed: _loadExpenses,
  //                 icon: const Icon(Icons.refresh),
  //                 label: const Text('Retry'),
  //               ),
  //             ],
  //           ),
  //         ),
  //       ),
  //     );
  //   }
  //   if (_expenses.isEmpty) {
  //     return RefreshIndicator(
  //       color: AppColors.primary,
  //       onRefresh: _loadExpenses,
  //       child: ListView(
  //         children: [
  //           const SizedBox(height: 120),
  //           const Icon(
  //             Icons.receipt_long_outlined,
  //             size: 64,
  //             color: AppColors.extraLightGrey,
  //           ),
  //           const SizedBox(height: 12),
  //           Center(
  //             child: Text(
  //               _statusFilter == 'all'
  //                   ? 'No personal expenses yet.'
  //                   : 'No $_statusFilter expenses found.',
  //               style: const TextStyle(color: AppColors.dullBlackColor),
  //             ),
  //           ),
  //         ],
  //       ),
  //     );
  //   }
  //
  //   final totalAmount =
  //       _expenses.fold<double>(0, (sum, item) => sum + item.amount);
  //   final totalAmountLabel = totalAmount == totalAmount.roundToDouble()
  //       ? '₹${totalAmount.toInt()}'
  //       : '₹${totalAmount.toStringAsFixed(2)}';
  //   final pendingCount = _expenses
  //       .where((e) => e.status.trim().toLowerCase() == 'pending')
  //       .length;
  //   final approvedCount = _expenses
  //       .where((e) => e.status.trim().toLowerCase() == 'approved')
  //       .length;
  //
  //   return RefreshIndicator(
  //     color: AppColors.primary,
  //     onRefresh: _loadExpenses,
  //     child: ListView.separated(
  //       padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
  //       itemCount: _expenses.length + 1,
  //       separatorBuilder: (_, __) => const SizedBox(height: 10),
  //       itemBuilder: (context, index) {
  //         if (index == 0) {
  //           return Container(
  //             padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
  //             decoration: BoxDecoration(
  //               color: AppColors.windowColor,
  //               borderRadius: BorderRadius.circular(12),
  //               border: Border.all(color: Colors.grey.shade300),
  //             ),
  //             child: Row(
  //               children: [
  //                 _SummaryStat(
  //                   label: 'Total (${_expenses.length})',
  //                   value: totalAmountLabel,
  //                   color: AppColors.secoundPrimary,
  //                 ),
  //                 _VerticalDivider(),
  //                 _SummaryStat(
  //                   label: 'Pending',
  //                   value: '$pendingCount',
  //                   color: AppColors.bookingStatusApproved,
  //                 ),
  //                 _VerticalDivider(),
  //                 _SummaryStat(
  //                   label: 'Approved',
  //                   value: '$approvedCount',
  //                   color: AppColors.bookingStatusSettled,
  //                 ),
  //               ],
  //             ),
  //           );
  //         }
  //
  //         final expense = _expenses[index - 1];
  //         final statusLower = expense.status.trim().toLowerCase();
  //         final statusColor = statusLower == 'approved'
  //             ? AppColors.bookingStatusSettled
  //             : statusLower == 'rejected'
  //                 ? AppColors.errorColor
  //                 : AppColors.bookingStatusApproved;
  //         final statusIcon = statusLower == 'approved'
  //             ? Icons.check_circle_outline
  //             : statusLower == 'rejected'
  //                 ? Icons.cancel_outlined
  //                 : Icons.schedule;
  //
  //         final dt = expense.expenseDateTime;
  //         final dateLabel = dt != null
  //             ? _displayDateFormat.format(dt)
  //             : expense.expenseDate;
  //         final billUrl = expense.resolvedBillImageUrl;
  //
  //         return OmJayLeftAccentCard(
  //           accentColor: statusColor,
  //           child: Padding(
  //             padding: const EdgeInsets.all(14),
  //             child: Column(
  //               crossAxisAlignment: CrossAxisAlignment.start,
  //               children: [
  //                 Row(
  //                   crossAxisAlignment: CrossAxisAlignment.start,
  //                   children: [
  //                     Expanded(
  //                       child: Text(
  //                         expense.expenseFor.isNotEmpty
  //                             ? expense.expenseFor
  //                             : 'Personal Expense',
  //                         style: const TextStyle(
  //                           color: AppColors.secoundPrimary,
  //                           fontWeight: FontWeight.bold,
  //                           fontSize: 16,
  //                         ),
  //                       ),
  //                     ),
  //                     const SizedBox(width: 8),
  //                     Container(
  //                       padding: const EdgeInsets.symmetric(
  //                         horizontal: 9,
  //                         vertical: 4,
  //                       ),
  //                       decoration: BoxDecoration(
  //                         color: statusColor.withValues(alpha: 0.12),
  //                         borderRadius: BorderRadius.circular(12),
  //                         border: Border.all(
  //                           color: statusColor.withValues(alpha: 0.35),
  //                         ),
  //                       ),
  //                       child: Row(
  //                         mainAxisSize: MainAxisSize.min,
  //                         children: [
  //                           Icon(statusIcon, size: 13, color: statusColor),
  //                           const SizedBox(width: 4),
  //                           Text(
  //                             expense.status.isEmpty
  //                                 ? 'PENDING'
  //                                 : expense.status.toUpperCase(),
  //                             style: TextStyle(
  //                               color: statusColor,
  //                               fontWeight: FontWeight.bold,
  //                               fontSize: 11,
  //                             ),
  //                           ),
  //                         ],
  //                       ),
  //                     ),
  //                   ],
  //                 ),
  //                 const SizedBox(height: 10),
  //                 Container(
  //                   padding: const EdgeInsets.symmetric(
  //                     horizontal: 10,
  //                     vertical: 8,
  //                   ),
  //                   decoration: BoxDecoration(
  //                     color: AppColors.windowColor,
  //                     borderRadius: BorderRadius.circular(10),
  //                     border: Border.all(color: Colors.grey.shade200),
  //                   ),
  //                   child: Row(
  //                     children: [
  //                       const Icon(
  //                         Icons.calendar_month_outlined,
  //                         size: 17,
  //                         color: AppColors.primary,
  //                       ),
  //                       const SizedBox(width: 8),
  //                       Expanded(
  //                         child: Text(
  //                           dateLabel,
  //                           style: const TextStyle(
  //                             color: AppColors.black,
  //                             fontWeight: FontWeight.w600,
  //                             fontSize: 13.5,
  //                           ),
  //                         ),
  //                       ),
  //                       Container(
  //                         padding: const EdgeInsets.symmetric(
  //                           horizontal: 10,
  //                           vertical: 3,
  //                         ),
  //                         decoration: BoxDecoration(
  //                           color:
  //                               AppColors.secoundPrimary.withValues(alpha: 0.1),
  //                           borderRadius: BorderRadius.circular(8),
  //                         ),
  //                         child: Text(
  //                           expense.formattedAmount,
  //                           style: const TextStyle(
  //                             color: AppColors.secoundPrimary,
  //                             fontWeight: FontWeight.bold,
  //                             fontSize: 13.5,
  //                           ),
  //                         ),
  //                       ),
  //                     ],
  //                   ),
  //                 ),
  //                 if (expense.notes != null) ...[
  //                   const SizedBox(height: 10),
  //                   const Text(
  //                     'Notes',
  //                     style: TextStyle(
  //                       color: AppColors.dullBlackColor,
  //                       fontSize: 11.5,
  //                       fontWeight: FontWeight.w600,
  //                     ),
  //                   ),
  //                   const SizedBox(height: 2),
  //                   Text(
  //                     expense.notes!,
  //                     style: const TextStyle(
  //                       color: AppColors.black,
  //                       fontSize: 14,
  //                     ),
  //                   ),
  //                 ],
  //                 if (billUrl != null) ...[
  //                   const SizedBox(height: 10),
  //                   OutlinedButton.icon(
  //                     onPressed: () =>
  //                         _showBillPreviewDialog(networkUrl: billUrl),
  //                     style: OutlinedButton.styleFrom(
  //                       foregroundColor: AppColors.secoundPrimary,
  //                       side: BorderSide(
  //                         color:
  //                             AppColors.secoundPrimary.withValues(alpha: 0.4),
  //                       ),
  //                       padding: const EdgeInsets.symmetric(
  //                         horizontal: 12,
  //                         vertical: 8,
  //                       ),
  //                       shape: RoundedRectangleBorder(
  //                         borderRadius: BorderRadius.circular(8),
  //                       ),
  //                     ),
  //                     icon: const Icon(Icons.image_outlined, size: 17),
  //                     label: const Text(
  //                       'View Bill Image',
  //                       style: TextStyle(
  //                         fontSize: 12.5,
  //                         fontWeight: FontWeight.bold,
  //                       ),
  //                     ),
  //                   ),
  //                 ],
  //                 if (expense.remarks != null || expense.createdAt != null) ...[
  //                   Divider(height: 16, color: Colors.grey.shade200),
  //                   if (expense.remarks != null)
  //                     Padding(
  //                       padding: const EdgeInsets.only(bottom: 4),
  //                       child: Text(
  //                         'Remark: ${expense.remarks}',
  //                         style: const TextStyle(
  //                           color: AppColors.darkBlack,
  //                           fontSize: 12.5,
  //                           fontWeight: FontWeight.w500,
  //                         ),
  //                       ),
  //                     ),
  //                   if (expense.createdAt != null)
  //                     Text(
  //                       'Submitted ${DateFormat("d MMM y, h:mm a").format(expense.createdAt!)}',
  //                       style: const TextStyle(
  //                         color: AppColors.dullBlackColor,
  //                         fontSize: 11.5,
  //                       ),
  //                     ),
  //                 ],
  //               ],
  //             ),
  //           ),
  //         );
  //       },
  //     ),
  //   );
  // }
}

// class _SummaryStat extends StatelessWidget {
//   final String label;
//   final String value;
//   final Color color;
//
//   const _SummaryStat({
//     required this.label,
//     required this.value,
//     required this.color,
//   });
//
//   @override
//   Widget build(BuildContext context) {
//     return Expanded(
//       child: Column(
//         children: [
//           FittedBox(
//             fit: BoxFit.scaleDown,
//             child: Text(
//               value,
//               style: TextStyle(
//                 color: color,
//                 fontSize: 17,
//                 fontWeight: FontWeight.bold,
//               ),
//             ),
//           ),
//           Text(
//             label,
//             style: const TextStyle(
//               color: AppColors.dullBlackColor,
//               fontSize: 11.5,
//               fontWeight: FontWeight.w600,
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }
//
// class _VerticalDivider extends StatelessWidget {
//   @override
//   Widget build(BuildContext context) {
//     return Container(width: 1, height: 28, color: Colors.grey.shade300);
//   }
// }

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
