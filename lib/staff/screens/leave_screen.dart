import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:omjaycargo/assets/app_colors.dart';

import '../../data/shared_preference.dart';
import '../models/leave_models.dart';
import '../services/auth_service.dart';
import '../services/hrms_leave_service.dart';
import '../widgets/staff_ui.dart';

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

  const LeaveScreen({
    super.key,
    this.employeeId,
    this.email,
    this.authService,
    this.leaveService,
    this.initialLeaveTypes,
    this.initialApplications,
    this.initialTabIndex = 0,
  });

  @override
  State<LeaveScreen> createState() => _LeaveScreenState();
}

class _LeaveScreenState extends State<LeaveScreen>
    with SingleTickerProviderStateMixin {
  late final AuthService _auth;
  late final HrmsLeaveService _leaveService;
  late final TabController _tabController;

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
    );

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

  @override
  void dispose() {
    _tabController.dispose();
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.allScreenBGColor,
      appBar: omJayStaffAppBar(
        context,
        title: 'Leave & Leave History',
        actions: [
          OmJayIconBox(
            onTap: () {
              _loadLeaveTypes();
              _loadApplications();
            },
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
            Tab(icon: Icon(Icons.edit_calendar_outlined), text: 'Apply Leave'),
            Tab(icon: Icon(Icons.list_alt_outlined), text: 'Leave History'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildApplyTab(),
          _buildHistoryTab(),
        ],
      ),
    );
  }

  Widget _buildApplyTab() {
    final choices = _selectableLeaveTypes;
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
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  omJayFieldLabel('Leave Type', required: true),
                  TextButton.icon(
                    onPressed: _openCreateLeaveTypeDialog,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.primary,
                    ),
                    icon: const Icon(Icons.add_circle_outline, size: 18),
                    label: const Text(
                      'New Type',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (_loadingTypes)
                const LinearProgressIndicator(color: AppColors.primary)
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
                  decoration: omJayInputDecoration(
                    prefixIcon: Icons.category_outlined,
                  ),
                  items: choices
                      .map(
                        (type) => DropdownMenuItem<int>(
                          value: type.id,
                          child: Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: _parseHexColor(type.color),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${type.name} (${type.isPaid ? "Paid" : "Unpaid"} • ${type.maxDaysPerYear}d/yr)',
                                  overflow: TextOverflow.ellipsis,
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
              const SizedBox(height: 18),
              Row(
                children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      omJayFieldLabel('Start Date', required: true),
                      const SizedBox(height: 6),
                      _DateFieldCard(
                        value: _displayDateFormat.format(_startDate),
                        onTap: () => _pickDate(isStart: true),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      omJayFieldLabel('End Date', required: true),
                      const SizedBox(height: 6),
                      _DateFieldCard(
                        value: _displayDateFormat.format(_endDate),
                        onTap: () => _pickDate(isStart: false),
                      ),
                    ],
                  ),
                ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: _selectedDayCount > 0
                      ? AppColors.secoundPrimary.withValues(alpha: 0.08)
                      : AppColors.errorColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: _selectedDayCount > 0
                        ? AppColors.secoundPrimary.withValues(alpha: 0.25)
                        : AppColors.errorColor.withValues(alpha: 0.3),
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
                          fontWeight: FontWeight.bold,
                          color: _selectedDayCount > 0
                              ? AppColors.secoundPrimary
                              : AppColors.errorColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              omJayFieldLabel('Reason', required: true),
              const SizedBox(height: 6),
              TextFormField(
                controller: _reasonCtrl,
                maxLines: 3,
                decoration: omJayInputDecoration(
                  hintText: 'e.g. Family emergency',
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'Please enter a reason';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 22),
              FilledButton.icon(
                style: omJayPrimaryButtonStyle(color: AppColors.primary),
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
                    : const Icon(Icons.send),
                label: Text(
                  _submitting ? 'Submitting…' : 'Submit Leave Application',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHistoryTab() {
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
                  onPressed: _loadApplications,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (_applications.isEmpty) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _loadApplications,
        child: ListView(
          children: const [
            SizedBox(height: 140),
            Icon(
              Icons.event_busy_outlined,
              size: 64,
              color: AppColors.extraLightGrey,
            ),
            SizedBox(height: 12),
            Center(
              child: Text(
                'No leave applications yet.',
                style: TextStyle(color: AppColors.dullBlackColor),
              ),
            ),
          ],
        ),
      );
    }

    final pendingCount = _applications
        .where((a) => a.status.trim().toLowerCase() == 'pending')
        .length;
    final approvedCount = _applications
        .where((a) => a.status.trim().toLowerCase() == 'approved')
        .length;

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _loadApplications,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
        itemCount: _applications.length + 1,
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
                    label: 'Total',
                    value: '${_applications.length}',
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

          final app = _applications[index - 1];
          final type = _findLeaveType(app.leaveTypeId);
          final typeName = app.leaveTypeName ??
              type?.name ??
              'Leave Type #${app.leaveTypeId}';
          final accentColor = _parseHexColor(
            app.leaveTypeColor ?? type?.color,
            fallback: AppColors.secoundPrimary,
          );
          final isPaid = app.isPaid ?? type?.isPaid;
          final statusLower = app.status.trim().toLowerCase();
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

          final startDt = app.startDateTime;
          final endDt = app.endDateTime;
          final startStr = startDt != null
              ? _displayDateFormat.format(startDt)
              : app.startDate;
          final endStr =
              endDt != null ? _displayDateFormat.format(endDt) : app.endDate;
          final sameDay = startStr == endStr;
          final dateLabel = sameDay ? startStr : '$startStr  →  $endStr';
          final days = app.daysCount;
          final durationLabel =
              days != null ? '$days ${days == 1 ? "Day" : "Days"}' : null;

          return OmJayLeftAccentCard(
            accentColor: accentColor,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: accentColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            Text(
                              typeName,
                              style: const TextStyle(
                                color: AppColors.secoundPrimary,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            if (isPaid != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: (isPaid
                                          ? AppColors.secoundPrimary
                                          : AppColors.dullBlackColor)
                                      .withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  isPaid ? 'Paid' : 'Unpaid',
                                  style: TextStyle(
                                    color: isPaid
                                        ? AppColors.secoundPrimary
                                        : AppColors.dullBlackColor,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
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
                              app.status.isEmpty
                                  ? 'PENDING'
                                  : app.status.toUpperCase(),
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
                        if (durationLabel != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.secoundPrimary
                                  .withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              durationLabel,
                              style: const TextStyle(
                                color: AppColors.secoundPrimary,
                                fontWeight: FontWeight.bold,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Reason',
                    style: TextStyle(
                      color: AppColors.dullBlackColor,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    app.reason,
                    style: const TextStyle(
                      color: AppColors.black,
                      fontSize: 14,
                    ),
                  ),
                  if ((app.remarks != null && app.remarks!.trim().isNotEmpty) ||
                      app.createdAt != null) ...[
                    Divider(height: 16, color: Colors.grey.shade200),
                    if (app.remarks != null && app.remarks!.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          'Remark: ${app.remarks}',
                          style: const TextStyle(
                            color: AppColors.darkBlack,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    if (app.createdAt != null)
                      Text(
                        'Applied ${DateFormat("d MMM y, h:mm a").format(app.createdAt!)}',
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
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 18,
              fontWeight: FontWeight.bold,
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

class _DateFieldCard extends StatelessWidget {
  final String value;
  final VoidCallback onTap;

  const _DateFieldCard({
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        decoration: omJayInputDecoration(
          prefixIcon: Icons.calendar_today,
        ),
        child: Text(
          value,
          style: const TextStyle(
            color: AppColors.black,
            fontWeight: FontWeight.w600,
            fontSize: 13.5,
          ),
        ),
      ),
    );
  }
}
