import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:omjaycargo/assets/app_colors.dart';

import '../../data/shared_preference.dart';
import '../models/leave_models.dart';
import '../services/auth_service.dart';
import '../services/hrms_leave_service.dart';
import '../widgets/staff_ui.dart';
import 'employees_screen.dart';
import 'history_screen.dart';
import 'personal_expense_screen.dart';

/// Staff Leave screen integrating:
/// - `GET /api/leave-types` & `POST /api/leave-types`
/// - `POST /api/leave-applications`
/// - `GET /api/leave-applications/{employee_id}`
class LeaveScreen extends StatefulWidget {
  final String? employeeId;
  final String? email;
  final AuthService? authService;
  final HrmsLeaveService? leaveService;
  final List<LeaveType>? initialLeaveTypes;
  final List<LeaveApplication>? initialApplications;
  final int initialTabIndex;
  final ValueChanged<OmJayStaffNavTab>? onSelectShellTab;

  const LeaveScreen({
    super.key,
    this.employeeId,
    this.email,
    this.authService,
    this.leaveService,
    this.initialLeaveTypes,
    this.initialApplications,
    this.initialTabIndex = 0,
    this.onSelectShellTab,
  });

  @override
  State<LeaveScreen> createState() => _LeaveScreenState();
}

class _LeaveScreenState extends State<LeaveScreen>
    with SingleTickerProviderStateMixin {
  static const Color _stitchDarkSheet = Color(0xFF1A222D);
  static const Color _stitchSurfaceContainer = Color(0xFFF4F6F5);
  static const Color _stitchNavyTint = Color(0xFFE9F1FF);
  static const Color _stitchOutlineVariant = Color(0xFFD9DDE2);
  static const Color _stitchTextMuted = Color(0xFF666666);

  late final AuthService _auth;
  late final HrmsLeaveService _leaveService;
  late final TabController _tabController;
  final ScrollController _scrollController = ScrollController();

  final _formKey = GlobalKey<FormState>();
  final _reasonCtrl = TextEditingController();

  List<LeaveType> _leaveTypes = [];
  List<LeaveApplication> _applications = [];
  int? _selectedLeaveTypeId;
  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now();

  bool _loadingTypes = true;
  bool _loadingHistory = true;
  bool _submitting = false;
  String? _typesError;
  String? _historyError;

  static final DateFormat _apiDateFormat = DateFormat('yyyy-MM-dd');
  static final DateFormat _displayDateFormat = DateFormat('d MMM y');

  @override
  void initState() {
    super.initState();
    _auth = widget.authService ?? AuthService();
    _leaveService = widget.leaveService ?? HrmsLeaveService();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 1),
    )..addListener(_onTabChanged);

    if (widget.initialLeaveTypes != null) {
      _leaveTypes = List<LeaveType>.from(widget.initialLeaveTypes!);
      _selectDefaultLeaveType();
      _loadingTypes = false;
    } else {
      _loadLeaveTypes();
    }

    if (widget.initialApplications != null) {
      _applications = List<LeaveApplication>.from(widget.initialApplications!);
      _loadingHistory = false;
    } else {
      _loadApplications();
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
    _scrollController.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  String get _resolvedEmployeeId =>
      widget.employeeId ?? _auth.currentUser?.uid ?? '';

  String get _resolvedEmail {
    final raw =
        widget.email ?? _auth.currentUser?.email ?? PreferenceManager.getEmail();
    return raw.trim();
  }

  List<LeaveType> get _selectableLeaveTypes {
    final active = _leaveTypes.where((t) => t.isActive).toList();
    return active.isNotEmpty ? active : _leaveTypes;
  }

  void _selectDefaultLeaveType() {
    final choices = _selectableLeaveTypes;
    if (choices.isEmpty) {
      _selectedLeaveTypeId = null;
      return;
    }
    if (_selectedLeaveTypeId == null ||
        !choices.any((t) => t.id == _selectedLeaveTypeId)) {
      _selectedLeaveTypeId = choices.first.id;
    }
  }

  Future<void> _loadLeaveTypes() async {
    setState(() {
      _loadingTypes = true;
      _typesError = null;
    });
    try {
      final types = await _leaveService.getLeaveTypes(email: _resolvedEmail);
      if (!mounted) return;
      setState(() {
        _leaveTypes = types;
        _selectDefaultLeaveType();
        _loadingTypes = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingTypes = false;
        _typesError = 'Failed to load leave types: $e';
      });
    }
  }

  Future<void> _loadApplications() async {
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
      final apps = await _leaveService.getLeaveApplications(
        empId,
        email: _resolvedEmail,
      );
      if (!mounted) return;
      setState(() {
        _applications = apps;
        _loadingHistory = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingHistory = false;
        _historyError = 'Failed to load leave history: $e';
      });
    }
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initial = isStart ? _startDate : _endDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_endDate.isBefore(_startDate)) {
          _endDate = _startDate;
        }
      } else {
        _endDate = picked;
      }
    });
  }

  int get _selectedDayCount {
    final s = DateTime(_startDate.year, _startDate.month, _startDate.day);
    final e = DateTime(_endDate.year, _endDate.month, _endDate.day);
    if (e.isBefore(s)) return 0;
    return e.difference(s).inDays + 1;
  }

  String get _headerSubtitle {
    final casualMatches = _selectableLeaveTypes.where(
      (t) => t.name.toLowerCase().contains('casual'),
    );
    if (casualMatches.isNotEmpty) {
      final casual = casualMatches.first;
      final used = _applications
          .where(
            (a) =>
                a.leaveTypeId == casual.id &&
                a.status.trim().toLowerCase() != 'rejected',
          )
          .fold<int>(0, (sum, a) => sum + (a.daysCount ?? 0));
      final available = (casual.maxDaysPerYear - used).clamp(0, casual.maxDaysPerYear);
      return '$available Casual ${available == 1 ? 'Leave' : 'Leaves'} Available';
    }
    if (_applications.isNotEmpty) {
      final n = _applications.length;
      return '$n Leave ${n == 1 ? 'Request' : 'Requests'}';
    }
    return 'Apply & Track Leave';
  }

  Future<void> _submitLeave() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final leaveTypeId = _selectedLeaveTypeId;
    if (leaveTypeId == null) {
      _showSnack('Please select a leave type.', isError: true);
      return;
    }
    if (_selectedDayCount <= 0) {
      _showSnack('End date must be on or after start date.', isError: true);
      return;
    }
    final empId = _resolvedEmployeeId;
    if (empId.isEmpty) {
      _showSnack('Missing employee session.', isError: true);
      return;
    }

    setState(() => _submitting = true);
    try {
      final message = await _leaveService.applyLeave(
        employeeId: empId,
        email: _resolvedEmail,
        leaveTypeId: leaveTypeId,
        startDate: _apiDateFormat.format(_startDate),
        endDate: _apiDateFormat.format(_endDate),
        reason: _reasonCtrl.text,
      );
      if (!mounted) return;
      _reasonCtrl.clear();
      setState(() => _submitting = false);
      _showSnack(message, isError: false);
      await _loadApplications();
      if (mounted) {
        _tabController.animateTo(1);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _showSnack('$e', isError: true);
    }
  }

  Future<void> _openCreateLeaveTypeDialog() async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final daysCtrl = TextEditingController(text: '10');
    final dialogFormKey = GlobalKey<FormState>();
    bool isPaid = true;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Add Leave Type'),
          content: SingleChildScrollView(
            child: Form(
              key: dialogFormKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Name *',
                      hintText: 'e.g. Casual Leave',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: descCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      hintText: 'e.g. CL',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: daysCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Max Days / Year *',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) {
                      final n = int.tryParse((v ?? '').trim());
                      if (n == null || n <= 0) return 'Enter positive days';
                      return null;
                    },
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Paid Leave'),
                    value: isPaid,
                    onChanged: (v) => setDialogState(() => isPaid = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (!(dialogFormKey.currentState?.validate() ?? false)) {
                        return;
                      }
                      setDialogState(() => saving = true);
                      try {
                        final created = await _leaveService.createLeaveType(
                          name: nameCtrl.text,
                          description: descCtrl.text,
                          maxDaysPerYear: int.parse(daysCtrl.text.trim()),
                          isPaid: isPaid,
                          email: _resolvedEmail,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _loadLeaveTypes();
                        if (created != null && mounted) {
                          setState(() => _selectedLeaveTypeId = created.id);
                        }
                        if (mounted) {
                          _showSnack('Leave type created.', isError: false);
                        }
                      } catch (e) {
                        setDialogState(() => saving = false);
                        if (mounted) {
                          _showSnack('Create failed: $e', isError: true);
                        }
                      }
                    },
              child: saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    descCtrl.dispose();
    daysCtrl.dispose();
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

  Color _parseHexColor(String? hex, {Color fallback = Colors.blue}) {
    if (hex == null || hex.isEmpty) return fallback;
    final clean = hex.replaceAll('#', '').trim();
    if (clean.length == 6) {
      final parsed = int.tryParse('FF$clean', radix: 16);
      if (parsed != null) return Color(parsed);
    } else if (clean.length == 8) {
      final parsed = int.tryParse(clean, radix: 16);
      if (parsed != null) return Color(parsed);
    }
    return fallback;
  }

  LeaveType? _findLeaveType(int id) {
    for (final t in _leaveTypes) {
      if (t.id == id) return t;
    }
    return null;
  }

  void _openAttendanceScreen() {
    if (widget.onSelectShellTab != null) {
      widget.onSelectShellTab!(OmJayStaffNavTab.attendance);
      return;
    }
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

  void _openExpensesScreen() {
    if (widget.onSelectShellTab != null) {
      widget.onSelectShellTab!(OmJayStaffNavTab.expenses);
      return;
    }
    final empId = _resolvedEmployeeId;
    final email = _resolvedEmail;
    Navigator.pushReplacement(
      context,
      omJayNoTransitionRoute(
        (_) => PersonalExpenseScreen(
          employeeId: empId.isNotEmpty ? empId : null,
          email: email.isNotEmpty ? email : null,
          authService: widget.authService,
        ),
      ),
    );
  }

  void _openProfileScreen() {
    if (widget.onSelectShellTab != null) {
      widget.onSelectShellTab!(OmJayStaffNavTab.profile);
      return;
    }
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

  Future<void> _refreshAll() async {
    await _loadLeaveTypes();
    await _loadApplications();
  }

  @override
  Widget build(BuildContext context) {
    final isApplyTab = _tabController.index == 0;

    return Scaffold(
      backgroundColor: _stitchSurfaceContainer,
      bottomNavigationBar: _buildStitchBottomNav(),
      body: OmJayStitchFixedBody(
        header: _buildStitchDarkHeader(context),
        pinnedSectionHeader: (!isApplyTab &&
                !_loadingHistory &&
                _historyError == null &&
                _applications.isNotEmpty)
            ? OmJayStitchSectionBar(
                title: 'LEAVE REQUESTS',
                countLabel:
                    '${_applications.length} ${_applications.length == 1 ? 'Request' : 'Requests'}',
              )
            : null,
        child: isApplyTab
            ? OmJayStitchScrollPane(
                key: const ValueKey('leave_apply_scroll'),
                controller: _scrollController,
                onRefresh: _refreshAll,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                child: _buildApplyTab(),
              )
            : _buildHistoryTab(),
      ),
    );
  }

  Widget _buildStitchDarkHeader(BuildContext context) {
    final isApplyTab = _tabController.index == 0;

    return Container(
      decoration: BoxDecoration(
        color: _stitchDarkSheet,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(30)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        MediaQuery.paddingOf(context).top + 10,
        16,
        !isApplyTab ? 22 : 16,
      ),
      child: Column(
        children: [
          Row(
            children: [
              _buildHeaderCircleButton(
                icon: Icons.arrow_back,
                tooltip: 'Back',
                onTap: () => Navigator.maybePop(context),
              ),
              Expanded(
                child: Column(
                  children: [
                    const Text(
                      'Leave & Leave History',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _headerSubtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _stitchNavyTint,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 36),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.white.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _buildSegmentedTab(
                    icon: Icons.edit_calendar_outlined,
                    label: 'Apply Leave',
                    selected: isApplyTab,
                    onTap: () => _tabController.animateTo(0),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _buildSegmentedTab(
                    icon: Icons.list_alt_outlined,
                    label: 'Leave History',
                    selected: !isApplyTab,
                    onTap: () => _tabController.animateTo(1),
                  ),
                ),
              ],
            ),
          ),
          if (!isApplyTab) ...[
            const SizedBox(height: 16),
            _buildHistoryHeaderKpiCard(),
          ],
        ],
      ),
    );
  }

  Widget _buildHistoryHeaderKpiCard() {
    final totalCount = _applications.length;
    final pendingCount = _applications
        .where((a) => a.status.trim().toLowerCase() == 'pending')
        .length;
    final approvedCount = _applications
        .where((a) => a.status.trim().toLowerCase() == 'approved')
        .length;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              child: _buildHeaderKpiCell(
                label: 'Total',
                value: '$totalCount',
                valueColor: AppColors.secoundPrimary,
              ),
            ),
            Container(width: 1, color: _stitchOutlineVariant),
            Expanded(
              child: _buildHeaderKpiCell(
                label: 'Pending',
                value: '$pendingCount',
                valueColor: AppColors.black,
              ),
            ),
            Container(width: 1, color: _stitchOutlineVariant),
            Expanded(
              child: _buildHeaderKpiCell(
                label: 'Approved',
                value: '$approvedCount',
                valueColor: AppColors.secoundPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderKpiCell({
    required String label,
    required String value,
    required Color valueColor,
  }) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            color: valueColor,
            fontSize: 24,
            fontWeight: FontWeight.bold,
            height: 1.15,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: _stitchTextMuted,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildHeaderCircleButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.white.withValues(alpha: 0.15),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(
              icon,
              size: 20,
              color: onTap == null
                  ? AppColors.white.withValues(alpha: 0.45)
                  : AppColors.white,
            ),
          ),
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

  Widget _buildApplyTab() {
    final choices = _selectableLeaveTypes;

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
            Row(
              children: [
                Expanded(
                  child: _buildFieldTitle('Leave Type', required: true),
                ),
                const SizedBox(width: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: _openCreateLeaveTypeDialog,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.add_circle_outline,
                          size: 16,
                          color: AppColors.secoundPrimary,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'New Type',
                          style: TextStyle(
                            color: AppColors.secoundPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (_loadingTypes)
              const LinearProgressIndicator(color: AppColors.secoundPrimary)
            else if (_typesError != null)
              OmJayBottomAccentCard(
                accentColor: AppColors.errorColor,
                child: Column(
                  children: [
                    Text(_typesError!),
                    const SizedBox(height: 8),
                    FilledButton(
                      style: omJayPrimaryButtonStyle(),
                      onPressed: _loadLeaveTypes,
                      child: const Text('Retry Leave Types'),
                    ),
                  ],
                ),
              )
            else
              DropdownButtonFormField<int>(
                initialValue: _selectedLeaveTypeId,
                isExpanded: true,
                decoration: _stitchInputDecoration(
                  prefixIcon: Icons.category_outlined,
                ),
                items: choices
                    .map(
                      (type) => DropdownMenuItem<int>(
                        value: type.id,
                        child: Row(
                          children: [
                            Container(
                              width: 9,
                              height: 9,
                              decoration: BoxDecoration(
                                color: _parseHexColor(type.color),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${type.name} (${type.isPaid ? "Paid" : "Unpaid"} • ${type.maxDaysPerYear}d/yr)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.black,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) =>
                    setState(() => _selectedLeaveTypeId = value),
                validator: (value) =>
                    value == null ? 'Please select a leave type' : null,
              ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildFieldTitle('Start Date', required: true),
                      const SizedBox(height: 6),
                      _StitchDateFieldCard(
                        value: _displayDateFormat.format(_startDate),
                        decoration: _stitchInputDecoration(
                          prefixIcon: Icons.calendar_today,
                          fillColor: _stitchSurfaceContainer,
                        ),
                        onTap: () => _pickDate(isStart: true),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildFieldTitle('End Date', required: true),
                      const SizedBox(height: 6),
                      _StitchDateFieldCard(
                        value: _displayDateFormat.format(_endDate),
                        decoration: _stitchInputDecoration(
                          prefixIcon: Icons.calendar_today,
                          fillColor: _stitchSurfaceContainer,
                        ),
                        onTap: () => _pickDate(isStart: false),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: _selectedDayCount > 0
                    ? _stitchNavyTint
                    : AppColors.errorColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _selectedDayCount > 0
                      ? _stitchOutlineVariant
                      : AppColors.errorColor.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    _selectedDayCount > 0
                        ? Icons.event_available
                        : Icons.warning_amber_rounded,
                    size: 18,
                    color: _selectedDayCount > 0
                        ? AppColors.secoundPrimary
                        : AppColors.errorColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _selectedDayCount > 0
                          ? 'Total duration: $_selectedDayCount day${_selectedDayCount == 1 ? "" : "s"}'
                          : 'End date must be on or after start date',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: _selectedDayCount > 0
                            ? AppColors.secoundPrimary
                            : AppColors.errorColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _buildFieldTitle('Reason', required: true),
            const SizedBox(height: 6),
            TextFormField(
              controller: _reasonCtrl,
              minLines: 2,
              maxLines: 3,
              decoration: _stitchInputDecoration(
                hintText: 'e.g. Family emergency',
              ),
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return 'Please enter a reason';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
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
                onPressed: _submitting ? null : _submitLeave,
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
                  _submitting ? 'Submitting…' : 'Submit Leave Application',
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

  Widget _buildHistoryTab() {
    if (_loadingHistory) {
      return OmJayStitchCenteredPane(
        key: const ValueKey('leave_history_state_scroll'),
        controller: _scrollController,
        onRefresh: _refreshAll,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: const CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (_historyError != null) {
      return OmJayStitchCenteredPane(
        key: const ValueKey('leave_history_state_scroll'),
        controller: _scrollController,
        onRefresh: _refreshAll,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: OmJayBottomAccentCard(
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
                onPressed: _loadApplications,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_applications.isEmpty) {
      return OmJayStitchCenteredPane(
        key: const ValueKey('leave_history_state_scroll'),
        controller: _scrollController,
        onRefresh: _refreshAll,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 20),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _stitchOutlineVariant),
          ),
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.event_busy_outlined,
                size: 56,
                color: AppColors.extraLightGrey,
              ),
              SizedBox(height: 12),
              Text(
                'No leave applications yet.',
                textAlign: TextAlign.center,
                style: TextStyle(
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

    return OmJayStitchListPane(
      key: const ValueKey('leave_history_list'),
      controller: _scrollController,
      onRefresh: _refreshAll,
      itemCount: _applications.length,
      itemBuilder: (_, index) =>
          _buildStitchLeaveCard(_applications[index]),
    );
  }

  Widget _buildStitchLeaveCard(LeaveApplication app) {
    final type = _findLeaveType(app.leaveTypeId);
    final typeName = app.leaveTypeName ??
        type?.name ??
        'Leave Type #${app.leaveTypeId}';
    final isPaid = app.isPaid ?? type?.isPaid;

    final startDt = app.startDateTime;
    final endDt = app.endDateTime;
    final startStr =
        startDt != null ? _displayDateFormat.format(startDt) : app.startDate;
    final endStr =
        endDt != null ? _displayDateFormat.format(endDt) : app.endDate;
    final sameDay = startStr == endStr;
    final dateLabel = sameDay ? startStr : '$startStr → $endStr';
    final days = app.daysCount;
    final durationLabel =
        days != null ? '$days ${days == 1 ? "Day" : "Days"}' : null;

    final statusLower = app.status.trim().toLowerCase();
    final statusText =
        app.status.isEmpty ? 'PENDING' : app.status.toUpperCase();
    final isApproved = statusLower == 'approved';
    final isRejected = statusLower == 'rejected';

    final dotColor = _parseHexColor(
      app.leaveTypeColor ?? type?.color,
      fallback: isRejected ? _stitchDarkSheet : AppColors.secoundPrimary,
    );
    final statusIcon = isApproved
        ? Icons.check_circle_outline
        : isRejected
            ? Icons.cancel_outlined
            : Icons.schedule;

    final Color badgeBg = isApproved ? AppColors.secoundPrimary : AppColors.white;
    final Color badgeFg = isApproved
        ? AppColors.white
        : (isRejected ? AppColors.black : AppColors.secoundPrimary);
    final Color? badgeBorder = isApproved
        ? null
        : (isRejected ? _stitchDarkSheet : AppColors.secoundPrimary);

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
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: dotColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Text(
                      typeName,
                      style: const TextStyle(
                        color: AppColors.black,
                        fontSize: 16.5,
                        fontWeight: FontWeight.bold,
                        height: 1.2,
                      ),
                    ),
                    if (isPaid != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: _stitchSurfaceContainer,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          isPaid ? 'Paid' : 'Unpaid',
                          style: const TextStyle(
                            color: _stitchTextMuted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(999),
                  border: badgeBorder != null
                      ? Border.all(color: badgeBorder)
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(statusIcon, size: 14, color: badgeFg),
                    const SizedBox(width: 4),
                    Text(
                      statusText,
                      style: TextStyle(
                        color: badgeFg,
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _stitchSurfaceContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_today_outlined,
                  size: 16,
                  color: AppColors.secoundPrimary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    dateLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.black,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                if (durationLabel != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: _stitchNavyTint,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      durationLabel,
                      style: const TextStyle(
                        color: AppColors.secoundPrimary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (app.reason.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text(
              'Reason',
              style: TextStyle(
                color: _stitchTextMuted,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              app.reason,
              style: const TextStyle(
                color: AppColors.black,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if ((app.remarks != null && app.remarks!.trim().isNotEmpty) ||
              app.createdAt != null) ...[
            const SizedBox(height: 10),
            const Divider(height: 1, color: _stitchOutlineVariant),
            const SizedBox(height: 8),
            if (app.remarks != null && app.remarks!.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  'Remark: ${app.remarks}',
                  style: const TextStyle(
                    color: AppColors.secoundPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            if (app.createdAt != null)
              Text(
                'Applied ${DateFormat("d MMM y, h:mm a").format(app.createdAt!)}',
                style: const TextStyle(
                  color: _stitchTextMuted,
                  fontSize: 12,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildStitchBottomNav() {
    return OmJayStitchBottomNav(
      activeTab: OmJayStaffNavTab.none,
      onHomeTap: () {
        if (widget.onSelectShellTab != null) {
          widget.onSelectShellTab!(OmJayStaffNavTab.home);
          return;
        }
        Navigator.of(context).popUntil((r) => r.isFirst);
      },
      onAttendanceTap: _openAttendanceScreen,
      onExpensesTap: _openExpensesScreen,
      onProfileTap: _openProfileScreen,
    );
  }

  // ==================== OLD LEAVE SCREEN UI (COMMENTED) ====================
  // @override
  // Widget build(BuildContext context) {
  //   return Scaffold(
  //     backgroundColor: AppColors.allScreenBGColor,
  //     appBar: omJayStaffAppBar(
  //       context,
  //       title: 'Leave & Leave History',
  //       actions: [
  //         OmJayIconBox(
  //           onTap: () {
  //             _loadLeaveTypes();
  //             _loadApplications();
  //           },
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
  //           Tab(icon: Icon(Icons.edit_calendar_outlined), text: 'Apply Leave'),
  //           Tab(icon: Icon(Icons.list_alt_outlined), text: 'Leave History'),
  //         ],
  //       ),
  //     ),
  //     body: TabBarView(
  //       controller: _tabController,
  //       children: [
  //         _buildApplyTab(),
  //         _buildHistoryTab(),
  //       ],
  //     ),
  //   );
  // }
  //
  // Widget _buildApplyTab() {
  //   final choices = _selectableLeaveTypes;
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
  //             Row(
  //               mainAxisAlignment: MainAxisAlignment.spaceBetween,
  //               children: [
  //                 omJayFieldLabel('Leave Type', required: true),
  //                 TextButton.icon(
  //                   onPressed: _openCreateLeaveTypeDialog,
  //                   style: TextButton.styleFrom(
  //                     foregroundColor: AppColors.primary,
  //                   ),
  //                   icon: const Icon(Icons.add_circle_outline, size: 18),
  //                   label: const Text(
  //                     'New Type',
  //                     style: TextStyle(fontWeight: FontWeight.bold),
  //                   ),
  //                 ),
  //               ],
  //             ),
  //             const SizedBox(height: 6),
  //             if (_loadingTypes)
  //               const LinearProgressIndicator(color: AppColors.primary)
  //             else if (_typesError != null)
  //               OmJayBottomAccentCard(
  //                 accentColor: AppColors.errorColor,
  //                 child: Column(
  //                   children: [
  //                     Text(_typesError!),
  //                     const SizedBox(height: 8),
  //                     FilledButton(
  //                       style: omJayPrimaryButtonStyle(),
  //                       onPressed: _loadLeaveTypes,
  //                       child: const Text('Retry Leave Types'),
  //                     ),
  //                   ],
  //                 ),
  //               )
  //             else
  //               DropdownButtonFormField<int>(
  //                 initialValue: _selectedLeaveTypeId,
  //                 isExpanded: true,
  //                 decoration: omJayInputDecoration(
  //                   prefixIcon: Icons.category_outlined,
  //                 ),
  //                 items: choices
  //                     .map(
  //                       (type) => DropdownMenuItem<int>(
  //                         value: type.id,
  //                         child: Row(
  //                           children: [
  //                             Container(
  //                               width: 10,
  //                               height: 10,
  //                               decoration: BoxDecoration(
  //                                 color: _parseHexColor(type.color),
  //                                 shape: BoxShape.circle,
  //                               ),
  //                             ),
  //                             const SizedBox(width: 8),
  //                             Expanded(
  //                               child: Text(
  //                                 '${type.name} (${type.isPaid ? "Paid" : "Unpaid"} • ${type.maxDaysPerYear}d/yr)',
  //                                 overflow: TextOverflow.ellipsis,
  //                               ),
  //                             ),
  //                           ],
  //                         ),
  //                       ),
  //                     )
  //                     .toList(),
  //                 onChanged: (value) =>
  //                     setState(() => _selectedLeaveTypeId = value),
  //                 validator: (value) =>
  //                     value == null ? 'Please select a leave type' : null,
  //               ),
  //             const SizedBox(height: 18),
  //             Row(
  //               children: [
  //               Expanded(
  //                 child: Column(
  //                   crossAxisAlignment: CrossAxisAlignment.start,
  //                   children: [
  //                     omJayFieldLabel('Start Date', required: true),
  //                     const SizedBox(height: 6),
  //                     _DateFieldCard(
  //                       value: _displayDateFormat.format(_startDate),
  //                       onTap: () => _pickDate(isStart: true),
  //                     ),
  //                   ],
  //                 ),
  //               ),
  //               const SizedBox(width: 12),
  //               Expanded(
  //                 child: Column(
  //                   crossAxisAlignment: CrossAxisAlignment.start,
  //                   children: [
  //                     omJayFieldLabel('End Date', required: true),
  //                     const SizedBox(height: 6),
  //                     _DateFieldCard(
  //                       value: _displayDateFormat.format(_endDate),
  //                       onTap: () => _pickDate(isStart: false),
  //                     ),
  //                   ],
  //                 ),
  //               ),
  //               ],
  //             ),
  //             const SizedBox(height: 12),
  //             Container(
  //               padding:
  //                   const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
  //               decoration: BoxDecoration(
  //                 color: _selectedDayCount > 0
  //                     ? AppColors.secoundPrimary.withValues(alpha: 0.08)
  //                     : AppColors.errorColor.withValues(alpha: 0.08),
  //                 borderRadius: BorderRadius.circular(10),
  //                 border: Border.all(
  //                   color: _selectedDayCount > 0
  //                       ? AppColors.secoundPrimary.withValues(alpha: 0.25)
  //                       : AppColors.errorColor.withValues(alpha: 0.3),
  //                 ),
  //               ),
  //               child: Row(
  //                 children: [
  //                   Icon(
  //                     _selectedDayCount > 0
  //                         ? Icons.event_available
  //                         : Icons.warning_amber_rounded,
  //                     size: 18,
  //                     color: _selectedDayCount > 0
  //                         ? AppColors.secoundPrimary
  //                         : AppColors.errorColor,
  //                   ),
  //                   const SizedBox(width: 8),
  //                   Expanded(
  //                     child: Text(
  //                       _selectedDayCount > 0
  //                           ? 'Total duration: $_selectedDayCount day${_selectedDayCount == 1 ? "" : "s"}'
  //                           : 'End date must be on or after start date',
  //                       style: TextStyle(
  //                         fontWeight: FontWeight.bold,
  //                         color: _selectedDayCount > 0
  //                             ? AppColors.secoundPrimary
  //                             : AppColors.errorColor,
  //                       ),
  //                     ),
  //                   ),
  //                 ],
  //               ),
  //             ),
  //             const SizedBox(height: 18),
  //             omJayFieldLabel('Reason', required: true),
  //             const SizedBox(height: 6),
  //             TextFormField(
  //               controller: _reasonCtrl,
  //               maxLines: 3,
  //               decoration: omJayInputDecoration(
  //                 hintText: 'e.g. Family emergency',
  //               ),
  //               validator: (v) {
  //                 if (v == null || v.trim().isEmpty) {
  //                   return 'Please enter a reason';
  //                 }
  //                 return null;
  //               },
  //             ),
  //             const SizedBox(height: 22),
  //             FilledButton.icon(
  //               style: omJayPrimaryButtonStyle(color: AppColors.primary),
  //               onPressed: _submitting ? null : _submitLeave,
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
  //                 _submitting ? 'Submitting…' : 'Submit Leave Application',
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
  //                 onPressed: _loadApplications,
  //                 icon: const Icon(Icons.refresh),
  //                 label: const Text('Retry'),
  //               ),
  //             ],
  //           ),
  //         ),
  //       ),
  //     );
  //   }
  //   if (_applications.isEmpty) {
  //     return RefreshIndicator(
  //       color: AppColors.primary,
  //       onRefresh: _loadApplications,
  //       child: ListView(
  //         children: const [
  //           SizedBox(height: 140),
  //           Icon(
  //             Icons.event_busy_outlined,
  //             size: 64,
  //             color: AppColors.extraLightGrey,
  //           ),
  //           SizedBox(height: 12),
  //           Center(
  //             child: Text(
  //               'No leave applications yet.',
  //               style: TextStyle(color: AppColors.dullBlackColor),
  //             ),
  //           ),
  //         ],
  //       ),
  //     );
  //   }
  //
  //   final pendingCount = _applications
  //       .where((a) => a.status.trim().toLowerCase() == 'pending')
  //       .length;
  //   final approvedCount = _applications
  //       .where((a) => a.status.trim().toLowerCase() == 'approved')
  //       .length;
  //
  //   return RefreshIndicator(
  //     color: AppColors.primary,
  //     onRefresh: _loadApplications,
  //     child: ListView.separated(
  //       padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
  //       itemCount: _applications.length + 1,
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
  //                   label: 'Total',
  //                   value: '${_applications.length}',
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
  //         final app = _applications[index - 1];
  //         final type = _findLeaveType(app.leaveTypeId);
  //         final typeName = app.leaveTypeName ??
  //             type?.name ??
  //             'Leave Type #${app.leaveTypeId}';
  //         final accentColor = _parseHexColor(
  //           app.leaveTypeColor ?? type?.color,
  //           fallback: AppColors.secoundPrimary,
  //         );
  //         final isPaid = app.isPaid ?? type?.isPaid;
  //         final statusLower = app.status.trim().toLowerCase();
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
  //         final startDt = app.startDateTime;
  //         final endDt = app.endDateTime;
  //         final startStr = startDt != null
  //             ? _displayDateFormat.format(startDt)
  //             : app.startDate;
  //         final endStr =
  //             endDt != null ? _displayDateFormat.format(endDt) : app.endDate;
  //         final sameDay = startStr == endStr;
  //         final dateLabel = sameDay ? startStr : '$startStr  →  $endStr';
  //         final days = app.daysCount;
  //         final durationLabel =
  //             days != null ? '$days ${days == 1 ? "Day" : "Days"}' : null;
  //
  //         return OmJayLeftAccentCard(
  //           accentColor: accentColor,
  //           child: Padding(
  //             padding: const EdgeInsets.all(14),
  //             child: Column(
  //               crossAxisAlignment: CrossAxisAlignment.start,
  //               children: [
  //                 Row(
  //                   crossAxisAlignment: CrossAxisAlignment.center,
  //                   children: [
  //                     Container(
  //                       width: 10,
  //                       height: 10,
  //                       decoration: BoxDecoration(
  //                         color: accentColor,
  //                         shape: BoxShape.circle,
  //                       ),
  //                     ),
  //                     const SizedBox(width: 8),
  //                     Expanded(
  //                       child: Wrap(
  //                         crossAxisAlignment: WrapCrossAlignment.center,
  //                         spacing: 6,
  //                         runSpacing: 4,
  //                         children: [
  //                           Text(
  //                             typeName,
  //                             style: const TextStyle(
  //                               color: AppColors.secoundPrimary,
  //                               fontWeight: FontWeight.bold,
  //                               fontSize: 16,
  //                             ),
  //                           ),
  //                           if (isPaid != null)
  //                             Container(
  //                               padding: const EdgeInsets.symmetric(
  //                                 horizontal: 7,
  //                                 vertical: 2,
  //                               ),
  //                               decoration: BoxDecoration(
  //                                 color: (isPaid
  //                                         ? AppColors.secoundPrimary
  //                                         : AppColors.dullBlackColor)
  //                                     .withValues(alpha: 0.1),
  //                                 borderRadius: BorderRadius.circular(6),
  //                               ),
  //                               child: Text(
  //                                 isPaid ? 'Paid' : 'Unpaid',
  //                                 style: TextStyle(
  //                                   color: isPaid
  //                                       ? AppColors.secoundPrimary
  //                                       : AppColors.dullBlackColor,
  //                                   fontSize: 10.5,
  //                                   fontWeight: FontWeight.w600,
  //                                 ),
  //                               ),
  //                             ),
  //                         ],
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
  //                             app.status.isEmpty
  //                                 ? 'PENDING'
  //                                 : app.status.toUpperCase(),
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
  //                       if (durationLabel != null) ...[
  //                         const SizedBox(width: 8),
  //                         Container(
  //                           padding: const EdgeInsets.symmetric(
  //                             horizontal: 8,
  //                             vertical: 3,
  //                           ),
  //                           decoration: BoxDecoration(
  //                             color: AppColors.secoundPrimary
  //                                 .withValues(alpha: 0.1),
  //                             borderRadius: BorderRadius.circular(8),
  //                           ),
  //                           child: Text(
  //                             durationLabel,
  //                             style: const TextStyle(
  //                               color: AppColors.secoundPrimary,
  //                               fontWeight: FontWeight.bold,
  //                               fontSize: 11.5,
  //                             ),
  //                           ),
  //                         ),
  //                       ],
  //                     ],
  //                   ),
  //                 ),
  //                 const SizedBox(height: 10),
  //                 const Text(
  //                   'Reason',
  //                   style: TextStyle(
  //                     color: AppColors.dullBlackColor,
  //                     fontSize: 11.5,
  //                     fontWeight: FontWeight.w600,
  //                   ),
  //                 ),
  //                 const SizedBox(height: 2),
  //                 Text(
  //                   app.reason,
  //                   style: const TextStyle(
  //                     color: AppColors.black,
  //                     fontSize: 14,
  //                   ),
  //                 ),
  //                 if ((app.remarks != null && app.remarks!.trim().isNotEmpty) ||
  //                     app.createdAt != null) ...[
  //                   Divider(height: 16, color: Colors.grey.shade200),
  //                   if (app.remarks != null && app.remarks!.trim().isNotEmpty)
  //                     Padding(
  //                       padding: const EdgeInsets.only(bottom: 4),
  //                       child: Text(
  //                         'Remark: ${app.remarks}',
  //                         style: const TextStyle(
  //                           color: AppColors.darkBlack,
  //                           fontSize: 12.5,
  //                           fontWeight: FontWeight.w500,
  //                         ),
  //                       ),
  //                     ),
  //                   if (app.createdAt != null)
  //                     Text(
  //                       'Applied ${DateFormat("d MMM y, h:mm a").format(app.createdAt!)}',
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

class _StitchDateFieldCard extends StatelessWidget {
  final String value;
  final InputDecoration decoration;
  final VoidCallback onTap;

  const _StitchDateFieldCard({
    required this.value,
    required this.decoration,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        decoration: decoration,
        child: Text(
          value,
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
    );
  }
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
//           Text(
//             value,
//             style: TextStyle(
//               color: color,
//               fontSize: 18,
//               fontWeight: FontWeight.bold,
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
//
// class _DateFieldCard extends StatelessWidget {
//   final String value;
//   final VoidCallback onTap;
//
//   const _DateFieldCard({
//     required this.value,
//     required this.onTap,
//   });
//
//   @override
//   Widget build(BuildContext context) {
//     return InkWell(
//       onTap: onTap,
//       borderRadius: BorderRadius.circular(10),
//       child: InputDecorator(
//         decoration: omJayInputDecoration(
//           prefixIcon: Icons.calendar_today,
//         ),
//         child: Text(
//           value,
//           style: const TextStyle(
//             color: AppColors.black,
//             fontWeight: FontWeight.w600,
//             fontSize: 13.5,
//           ),
//         ),
//       ),
//     );
//   }
// }
