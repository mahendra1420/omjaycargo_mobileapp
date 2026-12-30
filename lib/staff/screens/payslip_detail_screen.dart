import 'package:flutter/material.dart';
import 'package:omjaycargo/assets/app_colors.dart';

import '../../helpers/helper.dart';
import '../models/payslip_models.dart';
import '../services/hrms_payslip_service.dart';
import '../widgets/staff_ui.dart';
import 'employees_screen.dart';
import 'history_screen.dart';
import 'personal_expense_screen.dart';

/// Displays the full salary slip for a single payslip fetched from
/// `GET /api/payroll/payslips/{id}/detail` with direct PDF download support.
class PayslipDetailScreen extends StatefulWidget {
  final int payslipId;
  final PayslipRecord? initialPayslip;
  final HrmsPayslipService? payslipService;
  final bool skipRemoteFetch;
  final Future<void> Function(BuildContext context, PayslipRecord slip)?
      downloadPdfOverride;
  final ValueChanged<OmJayStaffNavTab>? onSelectShellTab;

  const PayslipDetailScreen({
    super.key,
    required this.payslipId,
    this.initialPayslip,
    this.payslipService,
    this.skipRemoteFetch = false,
    this.downloadPdfOverride,
    this.onSelectShellTab,
  });

  @override
  State<PayslipDetailScreen> createState() => _PayslipDetailScreenState();
}

class _PayslipDetailScreenState extends State<PayslipDetailScreen> {
  static const Color _stitchDarkSheet = Color(0xFF1A222D);
  static const Color _stitchSurfaceContainer = Color(0xFFF4F6F5);
  static const Color _stitchNavyTint = Color(0xFFE9F1FF);
  static const Color _stitchOutlineVariant = Color(0xFFD9DDE2);
  static const Color _stitchTextMuted = Color(0xFF666666);

  final ScrollController _scrollController = ScrollController();

  late final HrmsPayslipService _service;

  PayslipRecord? _payslip;
  bool _loading = true;
  bool _refreshing = false;
  bool _downloading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _service = widget.payslipService ?? HrmsPayslipService();
    _payslip = widget.initialPayslip;
    if (widget.skipRemoteFetch && _payslip != null) {
      _loading = false;
    } else {
      if (_payslip != null) {
        _loading = false;
      }
      _loadDetail();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadDetail() async {
    setState(() {
      if (_payslip == null) {
        _loading = true;
      } else {
        _refreshing = true;
      }
      _error = null;
    });

    try {
      final detail = await _service.getPayslipDetail(widget.payslipId);
      if (!mounted) return;
      final merged = detail.copyWith(
        pdfUrl: detail.pdfUrl ?? _payslip?.pdfUrl,
        filePath: detail.filePath ?? _payslip?.filePath,
      );
      setState(() {
        _payslip = merged;
        _loading = false;
        _refreshing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _refreshing = false;
        if (_payslip == null) {
          _error = 'Failed to load salary slip: $e';
        }
      });
    }
  }

  Future<void> _downloadPdf() async {
    final slip = _payslip;
    if (slip == null || _downloading) return;

    setState(() => _downloading = true);
    try {
      if (widget.downloadPdfOverride != null) {
        await widget.downloadPdfOverride!(context, slip);
        if (mounted) setState(() => _downloading = false);
        return;
      }

      final downloaded = await _service.downloadPayslipPdf(slip);
      final outcome = await _service.saveAndOpenPdf(
        fileName: downloaded.fileName,
        bytes: downloaded.bytes,
      );
      if (!mounted) return;
      setState(() => _downloading = false);

      if (outcome.saved) {
        _showMessage(
          outcome.opened
              ? 'Saved to ${outcome.locationLabel ?? downloaded.fileName}'
              : 'Downloaded to ${outcome.locationLabel ?? downloaded.fileName}',
          isError: false,
        );
      } else {
        await Helper.openPdfUrl(
          context,
          downloaded.sourceUrl,
          bustCache: true,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _downloading = false);
      final msg = e.toString().replaceFirst('Exception: ', '');
      if (msg.contains('could not be retrieved directly')) {
        await Helper.openPdfUrl(context, slip.downloadPdfUrl, bustCache: true);
      } else {
        _showMessage(msg, isError: true);
      }
    }
  }

  void _showMessage(String message, {required bool isError}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor:
              isError ? AppColors.errorColor : AppColors.bookingStatusSettled,
        ),
      );
  }

  void _openAttendanceScreen(PayslipRecord? slip) {
    if (widget.onSelectShellTab != null) {
      widget.onSelectShellTab!(OmJayStaffNavTab.attendance);
      return;
    }
    final empId = slip?.employeeId?.toString();
    Navigator.pushReplacement(
      context,
      omJayNoTransitionRoute(
        (_) => HistoryScreen(
          employeeId: (empId != null && empId.isNotEmpty) ? empId : null,
        ),
      ),
    );
  }

  void _openExpensesScreen(PayslipRecord? slip) {
    if (widget.onSelectShellTab != null) {
      widget.onSelectShellTab!(OmJayStaffNavTab.expenses);
      return;
    }
    final empId = slip?.employeeId?.toString();
    Navigator.pushReplacement(
      context,
      omJayNoTransitionRoute(
        (_) => PersonalExpenseScreen(
          employeeId: (empId != null && empId.isNotEmpty) ? empId : null,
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
        (_) => const EmployeesScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final slip = _payslip;

    return Scaffold(
      backgroundColor: _stitchSurfaceContainer,
      bottomNavigationBar: _buildStitchBottomNav(slip),
      body: OmJayStitchFixedBody(
        header: _buildStitchDarkHeader(context, slip),
        child: (_loading || _error != null || slip == null)
            ? OmJayStitchCenteredPane(
                controller: _scrollController,
                onRefresh: _loadDetail,
                child: _buildBodyContent(context, slip),
              )
            : OmJayStitchScrollPane(
                controller: _scrollController,
                onRefresh: _loadDetail,
                child: _buildBodyContent(context, slip),
              ),
      ),
    );
  }

  Widget _buildStitchDarkHeader(BuildContext context, PayslipRecord? slip) {
    final entry = slip?.payrollEntry;
    final headerSub = slip != null
        ? '${slip.displayMonthTitle} • ${slip.payslipNumber.isNotEmpty ? slip.payslipNumber : '#${slip.id}'}'
        : 'Pay Statement';

    final statusLower = (slip?.status ?? '').trim().toLowerCase();
    final isPending = statusLower == 'pending' || statusLower == 'draft';
    final isCancelled = statusLower == 'cancelled' || statusLower == 'failed';
    final Color statusBg = isPending
        ? AppColors.white
        : isCancelled
            ? AppColors.errorColor
            : AppColors.secoundPrimary;
    final Color statusFg = isPending ? AppColors.black : AppColors.white;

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
        MediaQuery.paddingOf(context).top + 12,
        16,
        24,
      ),
      child: Column(
        children: [
          // Top Bar
          Row(
            children: [
              _buildHeaderCircleButton(
                icon: Icons.arrow_back,
                tooltip: 'Back',
                onTap: () => Navigator.maybePop(context),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Column(
                    children: [
                      const Text(
                        'Salary Slip',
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
                        headerSub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: _stitchNavyTint,
                          fontFamily: 'monospace',
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (slip != null)
                _buildHeaderCircleButton(
                  icon: Icons.download_rounded,
                  tooltip: 'Download PDF',
                  onTap: _downloading ? null : _downloadPdf,
                )
              else
                const SizedBox(width: 36),
            ],
          ),
          if (slip != null && entry != null) ...[
            const SizedBox(height: 18),
            // Net Pay Hero Card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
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
                            const Text(
                              'Net Pay',
                              style: TextStyle(
                                color: _stitchTextMuted,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                PayslipRecord.formatAmount(entry.netPay),
                                style: const TextStyle(
                                  color: AppColors.secoundPrimary,
                                  fontSize: 26,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: -0.25,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: statusBg,
                          borderRadius: BorderRadius.circular(999),
                          border: isPending
                              ? Border.all(color: _stitchDarkSheet)
                              : null,
                        ),
                        child: Text(
                          slip.status.toUpperCase(),
                          style: TextStyle(
                            color: statusFg,
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: _stitchSurfaceContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: IntrinsicHeight(
                      child: Row(
                        children: [
                          Expanded(
                            child: _buildHeroMetricCol(
                              label: 'Basic Salary',
                              value:
                                  PayslipRecord.formatAmount(entry.basicSalary),
                              valueColor: AppColors.black,
                            ),
                          ),
                          Container(width: 1, color: _stitchOutlineVariant),
                          Expanded(
                            child: _buildHeroMetricCol(
                              label: 'Gross Pay',
                              value: PayslipRecord.formatAmount(entry.grossPay),
                              valueColor: AppColors.secoundPrimary,
                            ),
                          ),
                          Container(width: 1, color: _stitchOutlineVariant),
                          Expanded(
                            child: _buildHeroMetricCol(
                              label: 'LOP Deduct.',
                              value:
                                  PayslipRecord.formatAmount(entry.lopDeduction),
                              valueColor: AppColors.black,
                            ),
                          ),
                        ],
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

  Widget _buildHeroMetricCol({
    required String label,
    required String value,
    required Color valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                color: valueColor,
                fontSize: 13.5,
                fontWeight: FontWeight.bold,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _stitchTextMuted,
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBodyContent(BuildContext context, PayslipRecord? slip) {
    if (_loading) {
      return const CircularProgressIndicator(color: AppColors.primary);
    }

    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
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
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: omJayPrimaryButtonStyle(),
                onPressed: _loadDetail,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (slip == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 20),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _stitchOutlineVariant),
        ),
        child: const Center(
          child: Text(
            'Payslip not found.',
            style: TextStyle(color: _stitchTextMuted, fontSize: 14),
          ),
        ),
      );
    }

    final entry = slip.payrollEntry;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_refreshing)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: LinearProgressIndicator(
              minHeight: 3,
              color: AppColors.secoundPrimary,
            ),
          ),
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
            onPressed: _downloading ? null : _downloadPdf,
            icon: _downloading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.download_rounded, size: 18),
            label: Text(
              _downloading
                  ? 'Downloading Salary Slip PDF…'
                  : 'Download Salary Slip PDF',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        _buildEmployeeDetailsCard(slip),
        if (entry != null) ...[
          const SizedBox(height: 14),
          _buildAttendanceSummaryCard(entry),
          const SizedBox(height: 14),
          _buildEarningsCard(entry),
          const SizedBox(height: 14),
          _buildDeductionsCard(entry),
          if (entry.notes != null) ...[
            const SizedBox(height: 14),
            _buildNotesCard(entry.notes!),
          ],
        ],
      ],
    );
  }

  Widget _buildStitchCard({required Widget child}) {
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
      child: child,
    );
  }

  Widget _buildEmployeeDetailsCard(PayslipRecord slip) {
    final emp = slip.employee;
    final run = slip.payrollEntry?.payrollRun;

    return _buildStitchCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'EMPLOYEE & PAYROLL DETAILS',
            style: TextStyle(
              color: AppColors.black,
              fontSize: 13.5,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 8),
          const Divider(height: 1, color: _stitchOutlineVariant),
          const SizedBox(height: 10),
          if (emp != null && emp.name.isNotEmpty)
            _stitchInfoRow(
              Icons.person_outline,
              'Employee',
              '${emp.name}${slip.employeeId != null ? " (#${slip.employeeId})" : ""}',
            ),
          if (emp?.email != null)
            _stitchInfoRow(Icons.mail_outline, 'Email', emp!.email!),
          _stitchInfoRow(
            Icons.calendar_today_outlined,
            'Pay Period',
            slip.formattedPayPeriod,
            tabular: true,
          ),
          _stitchInfoRow(
            Icons.event_available_outlined,
            'Pay Date',
            slip.formattedPayDate,
            tabular: true,
          ),
          if (slip.paymentMode != null)
            _stitchInfoRow(
              Icons.account_balance_wallet_outlined,
              'Payment Mode',
              slip.paymentMode!,
              valueColor: AppColors.secoundPrimary,
            ),
          if (run?.payrollFrequency != null)
            _stitchInfoRow(
              Icons.repeat_outlined,
              'Frequency',
              run!.payrollFrequency![0].toUpperCase() +
                  run.payrollFrequency!.substring(1),
            ),
          if (slip.officeAddress != null)
            _stitchInfoRow(
              Icons.apartment_outlined,
              'Office',
              slip.officeAddress!,
            ),
          if (slip.officePhone != null)
            _stitchInfoRow(
              Icons.call_outlined,
              'Office Phone',
              slip.officePhone!,
              tabular: true,
              isLast: true,
            ),
        ],
      ),
    );
  }

  Widget _stitchInfoRow(
    IconData icon,
    String label,
    String value, {
    Color? valueColor,
    bool tabular = false,
    bool isLast = false,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 118,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 16, color: AppColors.secoundPrimary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      color: _stitchTextMuted,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: valueColor ?? AppColors.black,
                fontSize: 13,
                fontWeight: FontWeight.bold,
                height: 1.3,
                fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAttendanceSummaryCard(PayrollEntry entry) {
    final metrics = <({String label, String value, Color color})>[
      (
        label: 'Working Days',
        value: PayslipRecord.formatDays(entry.workingDays),
        color: AppColors.secoundPrimary,
      ),
      (
        label: 'Paid Days',
        value: PayslipRecord.formatDays(entry.effectivePaidDays),
        color: AppColors.black,
      ),
      (
        label: 'Present Days',
        value: PayslipRecord.formatDays(entry.presentDays),
        color: AppColors.secoundPrimary,
      ),
      (
        label: 'Half Days',
        value: PayslipRecord.formatDays(entry.halfDays),
        color: AppColors.black,
      ),
      (
        label: 'LOP Days',
        value: PayslipRecord.formatDays(entry.lopDays),
        color: AppColors.black,
      ),
      (
        label: 'Absent Days',
        value: PayslipRecord.formatDays(entry.absentDays),
        color: AppColors.black,
      ),
      (
        label: 'Paid Leave',
        value: PayslipRecord.formatDays(entry.paidLeaveDays),
        color: AppColors.secoundPrimary,
      ),
      (
        label: 'Unpaid Leave',
        value: PayslipRecord.formatDays(entry.unpaidLeaveDays),
        color: AppColors.black,
      ),
      (
        label: 'Holidays',
        value: PayslipRecord.formatDays(entry.holidayDays),
        color: AppColors.secoundPrimary,
      ),
      (
        label: 'Overtime Hrs',
        value: PayslipRecord.formatDays(entry.overtimeHours),
        color: AppColors.secoundPrimary,
      ),
    ];

    return _buildStitchCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(
                Icons.calendar_month_outlined,
                size: 20,
                color: AppColors.secoundPrimary,
              ),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Attendance & Working Days',
                  style: TextStyle(
                    color: AppColors.black,
                    fontSize: 16.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = 8.0;
              final tileWidth = (constraints.maxWidth - gap) / 2;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: metrics
                    .map(
                      (m) => Container(
                        width: tileWidth,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _stitchSurfaceContainer,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              m.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _stitchTextMuted,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              m.value,
                              style: TextStyle(
                                color: m.color,
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
              );
            },
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: _stitchNavyTint,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Per Day Rate',
                  style: TextStyle(
                    color: AppColors.secoundPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      PayslipRecord.formatAmount(entry.perDaySalary),
                      style: const TextStyle(
                        color: AppColors.black,
                        fontSize: 16.5,
                        fontWeight: FontWeight.bold,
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
    );
  }

  Widget _buildEarningsCard(PayrollEntry entry) {
    final rows = <PayslipBreakdownItem>[
      if (entry.earningsBreakdown.isNotEmpty)
        ...entry.earningsBreakdown
      else
        PayslipBreakdownItem(label: 'Basic Salary', amount: entry.basicSalary),
      if (entry.componentEarnings > 0)
        PayslipBreakdownItem(
          label: 'Component Earnings',
          amount: entry.componentEarnings,
        ),
      if (entry.overtimeAmount > 0)
        PayslipBreakdownItem(
          label: 'Overtime Amount',
          amount: entry.overtimeAmount,
        ),
      if (entry.personalExpenses > 0)
        PayslipBreakdownItem(
          label: 'Personal Expenses Reimb.',
          amount: entry.personalExpenses,
        ),
    ];

    return _buildStitchCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(
                Icons.add_circle_outline,
                size: 20,
                color: AppColors.secoundPrimary,
              ),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Earnings Breakdown',
                  style: TextStyle(
                    color: AppColors.black,
                    fontSize: 16.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(height: 1, color: _stitchOutlineVariant),
          const SizedBox(height: 8),
          for (final item in rows)
            _stitchAmountRow(
              item.label,
              PayslipRecord.formatAmount(item.amount),
            ),
          const SizedBox(height: 4),
          const Divider(height: 1, color: _stitchOutlineVariant),
          const SizedBox(height: 10),
          _stitchAmountRow(
            'Total Earnings',
            PayslipRecord.formatAmount(entry.totalEarnings),
            isTotal: true,
            labelColor: AppColors.secoundPrimary,
            valueColor: AppColors.secoundPrimary,
          ),
        ],
      ),
    );
  }

  Widget _buildDeductionsCard(PayrollEntry entry) {
    return _buildStitchCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(
                Icons.do_not_disturb_on_outlined,
                size: 20,
                color: AppColors.black,
              ),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Deductions & LOP',
                  style: TextStyle(
                    color: AppColors.black,
                    fontSize: 16.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(height: 1, color: _stitchOutlineVariant),
          const SizedBox(height: 8),
          for (final item in entry.deductionsBreakdown)
            _stitchAmountRow(
              item.label,
              PayslipRecord.formatAmount(item.amount),
            ),
          _stitchAmountRow(
            'LOP Deduction (${PayslipRecord.formatDays(entry.lopDays)} days)',
            PayslipRecord.formatAmount(entry.lopDeduction),
          ),
          _stitchAmountRow(
            'Unpaid Leave Deduction',
            PayslipRecord.formatAmount(entry.unpaidLeaveDeduction),
          ),
          const SizedBox(height: 4),
          const Divider(height: 1, color: _stitchOutlineVariant),
          const SizedBox(height: 10),
          _stitchAmountRow(
            'Total Component Deductions',
            PayslipRecord.formatAmount(entry.totalDeductions),
            isTotal: true,
            labelColor: AppColors.black,
            valueColor: AppColors.black,
          ),
        ],
      ),
    );
  }

  Widget _buildNotesCard(String notes) {
    return _buildStitchCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(
                Icons.notes_outlined,
                size: 20,
                color: AppColors.secoundPrimary,
              ),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Notes',
                  style: TextStyle(
                    color: AppColors.black,
                    fontSize: 16.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(height: 1, color: _stitchOutlineVariant),
          const SizedBox(height: 8),
          Text(
            notes,
            style: const TextStyle(color: AppColors.black, fontSize: 13.5),
          ),
        ],
      ),
    );
  }

  Widget _stitchAmountRow(
    String label,
    String value, {
    bool isTotal = false,
    Color? labelColor,
    Color? valueColor,
  }) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: isTotal ? 0 : 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: labelColor ?? _stitchTextMuted,
                fontSize: isTotal ? 14.5 : 13.5,
                fontWeight: isTotal ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: TextStyle(
              color: valueColor ?? AppColors.black,
              fontSize: isTotal ? 16.5 : 14,
              fontWeight: FontWeight.bold,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStitchBottomNav(PayslipRecord? slip) {
    return OmJayStitchBottomNav(
      activeTab: OmJayStaffNavTab.none,
      onHomeTap: () {
        if (widget.onSelectShellTab != null) {
          widget.onSelectShellTab!(OmJayStaffNavTab.home);
          return;
        }
        Navigator.of(context).popUntil((r) => r.isFirst);
      },
      onAttendanceTap: () => _openAttendanceScreen(slip),
      onExpensesTap: () => _openExpensesScreen(slip),
      onProfileTap: _openProfileScreen,
    );
  }

  // ==================== OLD SALARY SLIP DETAIL UI (COMMENTED) ====================
  // Color _statusColor(String status) {
  //   switch (status.trim().toLowerCase()) {
  //     case 'paid':
  //     case 'completed':
  //     case 'sent':
  //     case 'downloaded':
  //       return AppColors.bookingStatusSettled;
  //     case 'pending':
  //     case 'draft':
  //       return AppColors.bookingStatusApproved;
  //     case 'cancelled':
  //     case 'failed':
  //       return AppColors.errorColor;
  //     default:
  //       return AppColors.secoundPrimary;
  //   }
  // }
  //
  // @override
  // Widget build(BuildContext context) {
  //   final slip = _payslip;
  //
  //   return Scaffold(
  //     backgroundColor: AppColors.allScreenBGColor,
  //     appBar: omJayStaffAppBar(
  //       context,
  //       title: 'Salary Slip',
  //       actions: [
  //         if (slip != null)
  //           OmJayIconBox(
  //             onTap: _downloading ? null : _downloadPdf,
  //             fallbackIcon: Icons.download_rounded,
  //             iconColor: AppColors.primary,
  //             tooltip: 'Download PDF',
  //             margin: const EdgeInsets.only(right: 6),
  //           ),
  //         OmJayIconBox(
  //           onTap: (_loading || _refreshing) ? null : _loadDetail,
  //           fallbackIcon: Icons.refresh,
  //           iconColor: AppColors.secoundPrimary,
  //           tooltip: 'Refresh Slip',
  //           margin: const EdgeInsets.only(right: 12),
  //         ),
  //       ],
  //     ),
  //     body: _loading
  //         ? const Center(
  //             child: CircularProgressIndicator(color: AppColors.primary),
  //           )
  //         : _error != null
  //             ? Center(
  //                 child: Padding(
  //                   padding: const EdgeInsets.all(24),
  //                   child: OmJayBottomAccentCard(
  //                     accentColor: AppColors.errorColor,
  //                     child: Column(
  //                       mainAxisSize: MainAxisSize.min,
  //                       children: [
  //                         const Icon(
  //                           Icons.cloud_off,
  //                           size: 56,
  //                           color: AppColors.errorColor,
  //                         ),
  //                         const SizedBox(height: 12),
  //                         Text(_error!, textAlign: TextAlign.center),
  //                         const SizedBox(height: 16),
  //                         FilledButton.icon(
  //                           style: omJayPrimaryButtonStyle(),
  //                           onPressed: _loadDetail,
  //                           icon: const Icon(Icons.refresh),
  //                           label: const Text('Retry'),
  //                         ),
  //                       ],
  //                     ),
  //                   ),
  //                 ),
  //               )
  //             : slip == null
  //                 ? const Center(child: Text('Payslip not found.'))
  //                 : RefreshIndicator(
  //                     color: AppColors.primary,
  //                     onRefresh: _loadDetail,
  //                     child: ListView(
  //                       padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
  //                       children: [
  //                         if (_refreshing)
  //                           const Padding(
  //                             padding: EdgeInsets.only(bottom: 8),
  //                             child: LinearProgressIndicator(
  //                               minHeight: 3,
  //                               color: AppColors.primary,
  //                             ),
  //                           ),
  //                         _buildHeaderCard(slip),
  //                         const SizedBox(height: 12),
  //                         if (slip.payrollEntry != null) ...[
  //                           _buildNetPayCard(slip.payrollEntry!),
  //                           const SizedBox(height: 12),
  //                         ],
  //                         FilledButton.icon(
  //                           style: omJayPrimaryButtonStyle(
  //                             color: AppColors.primary,
  //                           ),
  //                           onPressed: _downloading ? null : _downloadPdf,
  //                           icon: _downloading
  //                               ? const SizedBox(
  //                                   width: 18,
  //                                   height: 18,
  //                                   child: CircularProgressIndicator(
  //                                     strokeWidth: 2,
  //                                     color: Colors.white,
  //                                   ),
  //                                 )
  //                               : const Icon(Icons.download_rounded),
  //                           label: Text(
  //                             _downloading
  //                                 ? 'Downloading Salary Slip PDF…'
  //                                 : 'Download Salary Slip PDF',
  //                           ),
  //                         ),
  //                         if (slip.payrollEntry != null) ...[
  //                           const SizedBox(height: 12),
  //                           _buildAttendanceSummaryCard(slip.payrollEntry!),
  //                           const SizedBox(height: 12),
  //                           _buildEarningsCard(slip.payrollEntry!),
  //                           const SizedBox(height: 12),
  //                           _buildDeductionsCard(slip.payrollEntry!),
  //                         ],
  //                         if (slip.payrollEntry?.notes != null) ...[
  //                           const SizedBox(height: 12),
  //                           _buildNotesCard(slip.payrollEntry!.notes!),
  //                         ],
  //                       ],
  //                     ),
  //                   ),
  //   );
  // }
  //
  // Widget _buildHeaderCard(PayslipRecord slip) {
  //   final statusColor = _statusColor(slip.status);
  //   final emp = slip.employee;
  //   final run = slip.payrollEntry?.payrollRun;
  //
  //   return OmJayBottomAccentCard(
  //     accentColor: AppColors.secoundPrimary,
  //     padding: const EdgeInsets.all(14),
  //     child: Column(
  //       crossAxisAlignment: CrossAxisAlignment.start,
  //       children: [
  //         Row(
  //           crossAxisAlignment: CrossAxisAlignment.start,
  //           children: [
  //             Expanded(
  //               child: Column(
  //                 crossAxisAlignment: CrossAxisAlignment.start,
  //                 children: [
  //                   Text(
  //                     slip.displayMonthTitle,
  //                     style: const TextStyle(
  //                       color: AppColors.secoundPrimary,
  //                       fontWeight: FontWeight.bold,
  //                       fontSize: 18,
  //                     ),
  //                   ),
  //                   const SizedBox(height: 2),
  //                   Text(
  //                     slip.payslipNumber.isNotEmpty
  //                         ? slip.payslipNumber
  //                         : 'Payslip #${slip.id}',
  //                     style: const TextStyle(
  //                       color: AppColors.primary,
  //                       fontWeight: FontWeight.bold,
  //                       fontSize: 13.5,
  //                     ),
  //                   ),
  //                 ],
  //               ),
  //             ),
  //             Container(
  //               padding:
  //                   const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
  //               decoration: BoxDecoration(
  //                 color: statusColor.withValues(alpha: 0.12),
  //                 borderRadius: BorderRadius.circular(12),
  //                 border: Border.all(
  //                   color: statusColor.withValues(alpha: 0.35),
  //                 ),
  //               ),
  //               child: Text(
  //                 slip.status.toUpperCase(),
  //                 style: TextStyle(
  //                   color: statusColor,
  //                   fontWeight: FontWeight.bold,
  //                   fontSize: 11,
  //                 ),
  //               ),
  //             ),
  //           ],
  //         ),
  //         Divider(height: 18, color: Colors.grey.shade300),
  //         if (emp != null && emp.name.isNotEmpty)
  //           _infoRow(
  //             Icons.person_outline,
  //             'Employee',
  //             '${emp.name}${slip.employeeId != null ? " (#${slip.employeeId})" : ""}',
  //           ),
  //         if (emp?.email != null)
  //           _infoRow(Icons.email_outlined, 'Email', emp!.email!),
  //         _infoRow(
  //           Icons.date_range_outlined,
  //           'Pay Period',
  //           slip.formattedPayPeriod,
  //         ),
  //         _infoRow(
  //           Icons.event_available_outlined,
  //           'Pay Date',
  //           slip.formattedPayDate,
  //         ),
  //         if (slip.paymentMode != null)
  //           _infoRow(
  //             Icons.account_balance_wallet_outlined,
  //             'Payment Mode',
  //             slip.paymentMode!,
  //           ),
  //         if (run?.payrollFrequency != null)
  //           _infoRow(
  //             Icons.repeat_outlined,
  //             'Frequency',
  //             run!.payrollFrequency![0].toUpperCase() +
  //                 run.payrollFrequency!.substring(1),
  //           ),
  //         if (slip.officeAddress != null || slip.officePhone != null) ...[
  //           Divider(height: 16, color: Colors.grey.shade200),
  //           if (slip.officeAddress != null)
  //             _infoRow(
  //               Icons.business_outlined,
  //               'Office',
  //               slip.officeAddress!,
  //             ),
  //           if (slip.officePhone != null)
  //             _infoRow(
  //               Icons.phone_outlined,
  //               'Office Phone',
  //               slip.officePhone!,
  //             ),
  //         ],
  //       ],
  //     ),
  //   );
  // }
  //
  // Widget _infoRow(IconData icon, String label, String value) {
  //   return Padding(
  //     padding: const EdgeInsets.only(bottom: 6),
  //     child: Row(
  //       crossAxisAlignment: CrossAxisAlignment.start,
  //       children: [
  //         Icon(icon, size: 16, color: AppColors.secoundPrimary),
  //         const SizedBox(width: 8),
  //         SizedBox(
  //           width: 96,
  //           child: Text(
  //             label,
  //             style: const TextStyle(
  //               color: AppColors.dullBlackColor,
  //               fontSize: 12.5,
  //               fontWeight: FontWeight.w600,
  //             ),
  //           ),
  //         ),
  //         Expanded(
  //           child: Text(
  //             value,
  //             style: const TextStyle(
  //               color: AppColors.black,
  //               fontSize: 13,
  //               fontWeight: FontWeight.w600,
  //             ),
  //           ),
  //         ),
  //       ],
  //     ),
  //   );
  // }
  //
  // Widget _buildNetPayCard(PayrollEntry entry) {
  //   return OmJayBottomAccentCard(
  //     accentColor: AppColors.bookingStatusSettled,
  //     padding: const EdgeInsets.all(16),
  //     child: Column(
  //       children: [
  //         const Text(
  //           'Net Pay',
  //           style: TextStyle(
  //             color: AppColors.dullBlackColor,
  //             fontSize: 13,
  //             fontWeight: FontWeight.w600,
  //           ),
  //         ),
  //         const SizedBox(height: 4),
  //         FittedBox(
  //           fit: BoxFit.scaleDown,
  //           child: Text(
  //             PayslipRecord.formatAmount(entry.netPay),
  //             style: const TextStyle(
  //               color: AppColors.bookingStatusSettled,
  //               fontSize: 28,
  //               fontWeight: FontWeight.bold,
  //             ),
  //           ),
  //         ),
  //         const SizedBox(height: 12),
  //         Container(
  //           padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
  //           decoration: BoxDecoration(
  //             color: AppColors.windowColor,
  //             borderRadius: BorderRadius.circular(10),
  //           ),
  //           child: Row(
  //             children: [
  //               _statCol(
  //                 'Basic Salary',
  //                 PayslipRecord.formatAmount(entry.basicSalary),
  //                 AppColors.secoundPrimary,
  //               ),
  //               _vLine(),
  //               _statCol(
  //                 'Gross Pay',
  //                 PayslipRecord.formatAmount(entry.grossPay),
  //                 AppColors.bookingStatusSettled,
  //               ),
  //               _vLine(),
  //               _statCol(
  //                 'LOP Deduct.',
  //                 PayslipRecord.formatAmount(entry.lopDeduction),
  //                 AppColors.errorColor,
  //               ),
  //             ],
  //           ),
  //         ),
  //       ],
  //     ),
  //   );
  // }
  //
  // Widget _buildAttendanceSummaryCard(PayrollEntry entry) {
  //   final metrics = <({String label, String value, Color color})>[
  //     (
  //       label: 'Working Days',
  //       value: PayslipRecord.formatDays(entry.workingDays),
  //       color: AppColors.secoundPrimary,
  //     ),
  //     (
  //       label: 'Paid Days',
  //       value: PayslipRecord.formatDays(entry.effectivePaidDays),
  //       color: AppColors.bookingStatusSettled,
  //     ),
  //     (
  //       label: 'Present Days',
  //       value: PayslipRecord.formatDays(entry.presentDays),
  //       color: AppColors.secoundPrimary,
  //     ),
  //     (
  //       label: 'Half Days',
  //       value: PayslipRecord.formatDays(entry.halfDays),
  //       color: AppColors.bookingStatusApproved,
  //     ),
  //     (
  //       label: 'LOP Days',
  //       value: PayslipRecord.formatDays(entry.lopDays),
  //       color: AppColors.errorColor,
  //     ),
  //     (
  //       label: 'Absent Days',
  //       value: PayslipRecord.formatDays(entry.absentDays),
  //       color: AppColors.errorColor,
  //     ),
  //     (
  //       label: 'Paid Leave',
  //       value: PayslipRecord.formatDays(entry.paidLeaveDays),
  //       color: AppColors.bookingStatusSettled,
  //     ),
  //     (
  //       label: 'Unpaid Leave',
  //       value: PayslipRecord.formatDays(entry.unpaidLeaveDays),
  //       color: AppColors.primary,
  //     ),
  //     (
  //       label: 'Holidays',
  //       value: PayslipRecord.formatDays(entry.holidayDays),
  //       color: AppColors.secoundPrimary,
  //     ),
  //     (
  //       label: 'Overtime Hrs',
  //       value: PayslipRecord.formatDays(entry.overtimeHours),
  //       color: AppColors.secoundPrimary,
  //     ),
  //     (
  //       label: 'Per Day Rate',
  //       value: PayslipRecord.formatAmount(entry.perDaySalary),
  //       color: AppColors.darkBlack,
  //     ),
  //   ];
  //
  //   return _sectionCard(
  //     title: 'Attendance & Working Days',
  //     icon: Icons.calendar_month_outlined,
  //     accentColor: AppColors.secoundPrimary,
  //     child: Wrap(
  //       spacing: 8,
  //       runSpacing: 8,
  //       children: metrics
  //           .map(
  //             (m) => Container(
  //               width: 102,
  //               padding:
  //                   const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
  //               decoration: BoxDecoration(
  //                 color: AppColors.windowColor,
  //                 borderRadius: BorderRadius.circular(10),
  //                 border: Border.all(color: Colors.grey.shade300),
  //               ),
  //               child: Column(
  //                 crossAxisAlignment: CrossAxisAlignment.start,
  //                 children: [
  //                   Text(
  //                     m.label,
  //                     maxLines: 1,
  //                     overflow: TextOverflow.ellipsis,
  //                     style: const TextStyle(
  //                       color: AppColors.dullBlackColor,
  //                       fontSize: 11,
  //                       fontWeight: FontWeight.w600,
  //                     ),
  //                   ),
  //                   const SizedBox(height: 2),
  //                   FittedBox(
  //                     fit: BoxFit.scaleDown,
  //                     child: Text(
  //                       m.value,
  //                       style: TextStyle(
  //                         color: m.color,
  //                         fontSize: 14,
  //                         fontWeight: FontWeight.bold,
  //                       ),
  //                     ),
  //                   ),
  //                 ],
  //               ),
  //             ),
  //           )
  //           .toList(),
  //     ),
  //   );
  // }
  //
  // Widget _buildEarningsCard(PayrollEntry entry) {
  //   final rows = <PayslipBreakdownItem>[
  //     if (entry.earningsBreakdown.isNotEmpty)
  //       ...entry.earningsBreakdown
  //     else
  //       PayslipBreakdownItem(label: 'Basic Salary', amount: entry.basicSalary),
  //     if (entry.componentEarnings > 0)
  //       PayslipBreakdownItem(
  //         label: 'Component Earnings',
  //         amount: entry.componentEarnings,
  //       ),
  //     if (entry.overtimeAmount > 0)
  //       PayslipBreakdownItem(
  //         label: 'Overtime Amount',
  //         amount: entry.overtimeAmount,
  //       ),
  //     if (entry.personalExpenses > 0)
  //       PayslipBreakdownItem(
  //         label: 'Personal Expenses Reimb.',
  //         amount: entry.personalExpenses,
  //       ),
  //   ];
  //
  //   return _sectionCard(
  //     title: 'Earnings Breakdown',
  //     icon: Icons.add_circle_outline,
  //     accentColor: AppColors.bookingStatusSettled,
  //     child: Column(
  //       children: [
  //         for (final item in rows)
  //           _amountRow(
  //             item.label,
  //             PayslipRecord.formatAmount(item.amount),
  //           ),
  //         Divider(height: 16, color: Colors.grey.shade300),
  //         _amountRow(
  //           'Total Earnings',
  //           PayslipRecord.formatAmount(entry.totalEarnings),
  //           isTotal: true,
  //           valueColor: AppColors.bookingStatusSettled,
  //         ),
  //       ],
  //     ),
  //   );
  // }
  //
  // Widget _buildDeductionsCard(PayrollEntry entry) {
  //   return _sectionCard(
  //     title: 'Deductions & LOP',
  //     icon: Icons.remove_circle_outline,
  //     accentColor: AppColors.errorColor,
  //     child: Column(
  //       children: [
  //         for (final item in entry.deductionsBreakdown)
  //           _amountRow(
  //             item.label,
  //             PayslipRecord.formatAmount(item.amount),
  //             valueColor: AppColors.errorColor,
  //           ),
  //         _amountRow(
  //           'LOP Deduction (${PayslipRecord.formatDays(entry.lopDays)} days)',
  //           PayslipRecord.formatAmount(entry.lopDeduction),
  //           valueColor: AppColors.errorColor,
  //         ),
  //         _amountRow(
  //           'Unpaid Leave Deduction',
  //           PayslipRecord.formatAmount(entry.unpaidLeaveDeduction),
  //           valueColor: AppColors.errorColor,
  //         ),
  //         Divider(height: 16, color: Colors.grey.shade300),
  //         _amountRow(
  //           'Total Component Deductions',
  //           PayslipRecord.formatAmount(entry.totalDeductions),
  //           isTotal: true,
  //           valueColor: AppColors.errorColor,
  //         ),
  //       ],
  //     ),
  //   );
  // }
  //
  // Widget _buildNotesCard(String notes) {
  //   return _sectionCard(
  //     title: 'Notes',
  //     icon: Icons.notes_outlined,
  //     accentColor: AppColors.secoundPrimary,
  //     child: Text(
  //       notes,
  //       style: const TextStyle(color: AppColors.black, fontSize: 13.5),
  //     ),
  //   );
  // }
  //
  // Widget _sectionCard({
  //   required String title,
  //   required IconData icon,
  //   required Color accentColor,
  //   required Widget child,
  // }) {
  //   return OmJayLeftAccentCard(
  //     accentColor: accentColor,
  //     child: Padding(
  //       padding: const EdgeInsets.all(14),
  //       child: Column(
  //         crossAxisAlignment: CrossAxisAlignment.start,
  //         children: [
  //           Row(
  //             children: [
  //               Icon(icon, size: 18, color: accentColor),
  //               const SizedBox(width: 8),
  //               Expanded(
  //                 child: Text(
  //                   title,
  //                   style: const TextStyle(
  //                     color: AppColors.secoundPrimary,
  //                     fontWeight: FontWeight.bold,
  //                     fontSize: 15,
  //                   ),
  //                 ),
  //               ),
  //             ],
  //           ),
  //           const SizedBox(height: 10),
  //           child,
  //         ],
  //       ),
  //     ),
  //   );
  // }
  //
  // Widget _amountRow(
  //   String label,
  //   String value, {
  //   bool isTotal = false,
  //   Color? valueColor,
  // }) {
  //   return Padding(
  //     padding: const EdgeInsets.symmetric(vertical: 4),
  //     child: Row(
  //       children: [
  //         Expanded(
  //           child: Text(
  //             label,
  //             style: TextStyle(
  //               color: isTotal ? AppColors.secoundPrimary : AppColors.darkBlack,
  //               fontSize: isTotal ? 14 : 13,
  //               fontWeight: isTotal ? FontWeight.bold : FontWeight.w500,
  //             ),
  //           ),
  //         ),
  //         const SizedBox(width: 8),
  //         Text(
  //           value,
  //           style: TextStyle(
  //             color: valueColor ?? AppColors.black,
  //             fontSize: isTotal ? 15 : 13.5,
  //             fontWeight: FontWeight.bold,
  //           ),
  //         ),
  //       ],
  //     ),
  //   );
  // }
  //
  // Widget _statCol(String label, String value, Color color) {
  //   return Expanded(
  //     child: Column(
  //       children: [
  //         FittedBox(
  //           fit: BoxFit.scaleDown,
  //           child: Text(
  //             value,
  //             style: TextStyle(
  //               color: color,
  //               fontWeight: FontWeight.bold,
  //               fontSize: 14,
  //             ),
  //           ),
  //         ),
  //         const SizedBox(height: 2),
  //         Text(
  //           label,
  //           style: const TextStyle(
  //             color: AppColors.dullBlackColor,
  //             fontSize: 11,
  //             fontWeight: FontWeight.w600,
  //           ),
  //         ),
  //       ],
  //     ),
  //   );
  // }
  //
  // Widget _vLine() => Container(width: 1, height: 28, color: Colors.grey.shade300);
}
