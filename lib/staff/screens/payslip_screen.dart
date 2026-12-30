import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:omjaycargo/assets/app_colors.dart';

import '../../helpers/helper.dart';
import '../models/payslip_models.dart';
import '../services/auth_service.dart';
import '../services/hrms_payslip_service.dart';
import '../widgets/staff_ui.dart';
import 'employees_screen.dart';
import 'history_screen.dart';
import 'payslip_detail_screen.dart';
import 'personal_expense_screen.dart';

/// Displays the logged-in staff member's generated salary slips from
/// `GET /api/payroll/payslips/{employee_id}` and allows viewing full details
/// or downloading the salary slip PDF.
class PayslipScreen extends StatefulWidget {
  final String? employeeId;
  final AuthService? authService;
  final HrmsPayslipService? payslipService;
  final List<PayslipRecord>? initialPayslips;
  final Future<void> Function(BuildContext context, PayslipRecord slip)?
      downloadPdfOverride;
  final ValueChanged<OmJayStaffNavTab>? onSelectShellTab;

  const PayslipScreen({
    super.key,
    this.employeeId,
    this.authService,
    this.payslipService,
    this.initialPayslips,
    this.downloadPdfOverride,
    this.onSelectShellTab,
  });

  @override
  State<PayslipScreen> createState() => _PayslipScreenState();
}

class _PayslipScreenState extends State<PayslipScreen> {
  static const Color _stitchDarkSheet = Color(0xFF1A222D);
  static const Color _stitchSurfaceContainer = Color(0xFFF4F6F5);
  static const Color _stitchNavyTint = Color(0xFFE9F1FF);
  static const Color _stitchOutlineVariant = Color(0xFFD9DDE2);
  static const Color _stitchTextMuted = Color(0xFF666666);

  final ScrollController _scrollController = ScrollController();

  late final AuthService _auth;
  late final HrmsPayslipService _payslipService;

  List<PayslipRecord> _payslips = [];
  bool _loading = true;
  String? _error;
  int? _downloadingSlipId;

  @override
  void initState() {
    super.initState();
    _auth = widget.authService ?? AuthService();
    _payslipService = widget.payslipService ?? HrmsPayslipService();

    if (widget.initialPayslips != null) {
      _payslips = List<PayslipRecord>.from(widget.initialPayslips!);
      _loading = false;
    } else {
      _loadPayslips();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  String get _resolvedEmployeeId {
    final widgetId = widget.employeeId?.trim() ?? '';
    if (int.tryParse(widgetId) != null) return widgetId;
    final authUid = _auth.currentUser?.uid.trim() ?? '';
    if (authUid.isNotEmpty) return authUid;
    return widgetId;
  }

  Future<void> _loadPayslips() async {
    final empId = _resolvedEmployeeId;
    if (empId.isEmpty) {
      setState(() {
        _loading = false;
        _error = 'Please sign in to view your payslips.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final list = await _payslipService.getPayslips(empId);
      if (!mounted) return;
      setState(() {
        _payslips = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Failed to load payslips: $e';
      });
    }
  }

  void _openDetail(PayslipRecord slip) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PayslipDetailScreen(
          payslipId: slip.id,
          initialPayslip: slip,
          payslipService: _payslipService,
          skipRemoteFetch: widget.initialPayslips != null &&
              widget.payslipService == null,
          downloadPdfOverride: widget.downloadPdfOverride,
          onSelectShellTab: widget.onSelectShellTab,
        ),
      ),
    );
  }

  Future<void> _downloadSlip(PayslipRecord slip) async {
    if (_downloadingSlipId != null) return;
    setState(() => _downloadingSlipId = slip.id);

    try {
      if (widget.downloadPdfOverride != null) {
        await widget.downloadPdfOverride!(context, slip);
        if (mounted) {
          setState(() => _downloadingSlipId = null);
        }
        return;
      }

      final downloaded = await _payslipService.downloadPayslipPdf(slip);
      final outcome = await _payslipService.saveAndOpenPdf(
        fileName: downloaded.fileName,
        bytes: downloaded.bytes,
      );
      if (!mounted) return;
      setState(() => _downloadingSlipId = null);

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

      if (widget.initialPayslips == null) {
        _loadPayslips();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _downloadingSlipId = null);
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
    Navigator.pushReplacement(
      context,
      omJayNoTransitionRoute(
        (_) => PersonalExpenseScreen(
          employeeId: empId.isNotEmpty ? empId : null,
          email: _auth.currentUser?.email,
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

  @override
  Widget build(BuildContext context) {
    final latestNetPay = _payslips.isNotEmpty
        ? PayslipRecord.formatAmount(_payslips.first.payrollEntry?.netPay ?? 0)
        : '—';

    return Scaffold(
      backgroundColor: _stitchSurfaceContainer,
      bottomNavigationBar: _buildStitchBottomNav(),
      body: OmJayStitchFixedBody(
        header: _buildStitchDarkHeader(
          context,
          slipCount: _payslips.length,
          latestNetPay: latestNetPay,
        ),
        pinnedSectionHeader:
            (!_loading && _error == null && _payslips.isNotEmpty)
                ? OmJayStitchSectionBar(
                    title: 'AVAILABLE STATEMENTS',
                    countLabel:
                        '${_payslips.length} ${_payslips.length == 1 ? 'slip' : 'slips'}',
                  )
                : null,
        child: _buildBodyContent(context),
      ),
    );
  }

  Widget _buildStitchDarkHeader(
    BuildContext context, {
    required int slipCount,
    required String latestNetPay,
  }) {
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
              const Expanded(
                child: Column(
                  children: [
                    Text(
                      'Payslips',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        height: 1.2,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Salary Statements',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _stitchNavyTint,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 36),
            ],
          ),
          const SizedBox(height: 18),
          // Summary KPI Card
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
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: _buildKpiStat(
                      label: 'Salary Slips',
                      value: '$slipCount',
                      valueColor: AppColors.secoundPrimary,
                    ),
                  ),
                  Container(
                    width: 1,
                    color: _stitchOutlineVariant,
                    margin: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  Expanded(
                    child: _buildKpiStat(
                      label: 'Latest Net Pay',
                      value: latestNetPay,
                      valueColor: AppColors.black,
                    ),
                  ),
                ],
              ),
            ),
          ),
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

  Widget _buildKpiStat({
    required String label,
    required String value,
    required Color valueColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: TextStyle(
              color: valueColor,
              fontSize: 24,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.2,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBodyContent(BuildContext context) {
    if (_loading) {
      return OmJayStitchCenteredPane(
        controller: _scrollController,
        onRefresh: _loadPayslips,
        child: const CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (_error != null) {
      return OmJayStitchCenteredPane(
        controller: _scrollController,
        onRefresh: _loadPayslips,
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
                onPressed: _loadPayslips,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_payslips.isEmpty) {
      return OmJayStitchCenteredPane(
        controller: _scrollController,
        onRefresh: _loadPayslips,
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
                Icons.receipt_outlined,
                size: 56,
                color: AppColors.extraLightGrey,
              ),
              SizedBox(height: 12),
              Text(
                'No salary slips generated yet.',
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
      controller: _scrollController,
      onRefresh: _loadPayslips,
      itemCount: _payslips.length,
      itemBuilder: (_, index) => _buildStitchPayslipCard(_payslips[index]),
    );
  }

  Widget _buildStitchPayslipCard(PayslipRecord slip) {
    final entry = slip.payrollEntry;
    final isDownloading = _downloadingSlipId == slip.id;
    final startDt = slip.payPeriodStartDate ?? slip.payDateValue;
    final badgeMonth = startDt != null
        ? DateFormat('MMM').format(startDt)
        : slip.shortMonthRibbon;
    final badgeYear =
        startDt != null ? '${startDt.year}' : '#${slip.id}';

    final statusLower = slip.status.trim().toLowerCase();
    final isPaidDone = statusLower == 'paid' ||
        statusLower == 'completed' ||
        statusLower == 'sent' ||
        statusLower == 'downloaded';
    final isPending = statusLower == 'pending' || statusLower == 'draft';
    final isCancelled = statusLower == 'cancelled' || statusLower == 'failed';

    final Color badgeColor = isPending
        ? _stitchDarkSheet
        : isCancelled
            ? AppColors.errorColor
            : AppColors.secoundPrimary;

    final Color statusBg = isPaidDone
        ? AppColors.secoundPrimary
        : isCancelled
            ? AppColors.errorColor
            : AppColors.white;
    final Color statusTextColor = (isPaidDone || isCancelled)
        ? AppColors.white
        : (isPending ? AppColors.black : AppColors.secoundPrimary);
    final Color? statusBorderColor = (isPaidDone || isCancelled)
        ? null
        : (isPending ? _stitchDarkSheet : AppColors.secoundPrimary);

    return GestureDetector(
      onTap: () => _openDetail(slip),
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
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header row: Month box + Title/Number + Status pill
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        width: 58,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: badgeColor,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          children: [
                            Text(
                              badgeMonth,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                                height: 1.15,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              badgeYear,
                              maxLines: 1,
                              style: const TextStyle(
                                color: _stitchNavyTint,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              slip.displayMonthTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.black,
                                fontSize: 16.5,
                                fontWeight: FontWeight.bold,
                                height: 1.2,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              slip.payslipNumber.isNotEmpty
                                  ? slip.payslipNumber
                                  : 'Slip #${slip.id}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _stitchTextMuted,
                                fontFamily: 'monospace',
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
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
                    color: statusBg,
                    borderRadius: BorderRadius.circular(999),
                    border: statusBorderColor != null
                        ? Border.all(color: statusBorderColor)
                        : null,
                  ),
                  child: Text(
                    slip.status.toUpperCase(),
                    style: TextStyle(
                      color: statusTextColor,
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Pay period & Pay date row
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    slip.formattedPayPeriod,
                    style: const TextStyle(
                      color: _stitchTextMuted,
                      fontSize: 12,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text.rich(
                    TextSpan(
                      text: 'Pay Date: ',
                      style: const TextStyle(
                        color: _stitchTextMuted,
                        fontSize: 12,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                      children: [
                        TextSpan(
                          text: slip.formattedPayDate,
                          style: const TextStyle(
                            color: AppColors.black,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (entry != null || slip.paymentMode != null) ...[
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
                      if (entry != null) ...[
                        Expanded(
                          child: _buildMetricCell(
                            label: 'Net Pay',
                            value: PayslipRecord.formatAmount(entry.netPay),
                            valueColor: AppColors.secoundPrimary,
                          ),
                        ),
                        Container(width: 1, color: _stitchOutlineVariant),
                        Expanded(
                          child: _buildMetricCell(
                            label: 'Paid Days',
                            value:
                                '${PayslipRecord.formatDays(entry.effectivePaidDays)} / ${PayslipRecord.formatDays(entry.workingDays)}',
                            valueColor: AppColors.black,
                          ),
                        ),
                      ],
                      if (slip.paymentMode != null) ...[
                        if (entry != null)
                          Container(width: 1, color: _stitchOutlineVariant),
                        Expanded(
                          child: _buildMetricCell(
                            label: 'Mode',
                            value: 'Mode: ${slip.paymentMode}',
                            valueColor: AppColors.black,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            // Actions: View Slip & Download PDF
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _openDetail(slip),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: AppColors.white,
                      foregroundColor: AppColors.secoundPrimary,
                      side: const BorderSide(color: AppColors.secoundPrimary),
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.receipt_long, size: 17),
                          SizedBox(width: 5),
                          Text(
                            'View Slip',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: _downloadingSlipId != null
                        ? null
                        : () => _downloadSlip(slip),
                    style: FilledButton.styleFrom(
                      backgroundColor: _stitchDarkSheet,
                      foregroundColor: AppColors.white,
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isDownloading)
                            const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          else
                            const Icon(Icons.download_rounded, size: 17),
                          const SizedBox(width: 5),
                          Text(
                            isDownloading ? 'Downloading…' : 'Download PDF',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricCell({
    required String label,
    required String value,
    required Color valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        children: [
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
          const SizedBox(height: 2),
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

  // ==================== OLD PAYSLIP UI (COMMENTED) ====================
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
  //   final latestNetPay = _payslips.isNotEmpty
  //       ? PayslipRecord.formatAmount(_payslips.first.payrollEntry?.netPay ?? 0)
  //       : '—';
  //
  //   return Scaffold(
  //     backgroundColor: AppColors.allScreenBGColor,
  //     appBar: omJayStaffAppBar(
  //       context,
  //       title: 'Payslips',
  //       actions: [
  //         OmJayIconBox(
  //           onTap: _loadPayslips,
  //           fallbackIcon: Icons.refresh,
  //           iconColor: AppColors.secoundPrimary,
  //           tooltip: 'Refresh Payslips',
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
  //                           onPressed: _loadPayslips,
  //                           icon: const Icon(Icons.refresh),
  //                           label: const Text('Retry'),
  //                         ),
  //                       ],
  //                     ),
  //                   ),
  //                 ),
  //               )
  //             : _payslips.isEmpty
  //                 ? RefreshIndicator(
  //                     color: AppColors.primary,
  //                     onRefresh: _loadPayslips,
  //                     child: ListView(
  //                       children: const [
  //                         SizedBox(height: 140),
  //                         Icon(
  //                           Icons.receipt_outlined,
  //                           size: 64,
  //                           color: AppColors.extraLightGrey,
  //                         ),
  //                         SizedBox(height: 12),
  //                         Center(
  //                           child: Text(
  //                             'No salary slips generated yet.',
  //                             style: TextStyle(color: AppColors.dullBlackColor),
  //                           ),
  //                         ),
  //                       ],
  //                     ),
  //                   )
  //                 : RefreshIndicator(
  //                     color: AppColors.primary,
  //                     onRefresh: _loadPayslips,
  //                     child: ListView.separated(
  //                       padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
  //                       itemCount: _payslips.length + 1,
  //                       separatorBuilder: (_, __) => const SizedBox(height: 10),
  //                       itemBuilder: (context, index) {
  //                         if (index == 0) {
  //                           return Container(
  //                             padding: const EdgeInsets.symmetric(
  //                               vertical: 10,
  //                               horizontal: 14,
  //                             ),
  //                             decoration: BoxDecoration(
  //                               color: AppColors.windowColor,
  //                               borderRadius: BorderRadius.circular(12),
  //                               border: Border.all(color: Colors.grey.shade300),
  //                             ),
  //                             child: Row(
  //                               children: [
  //                                 Expanded(
  //                                   child: Column(
  //                                     crossAxisAlignment:
  //                                         CrossAxisAlignment.start,
  //                                     children: [
  //                                       const Text(
  //                                         'Salary Slips',
  //                                         style: TextStyle(
  //                                           color: AppColors.dullBlackColor,
  //                                           fontSize: 11.5,
  //                                           fontWeight: FontWeight.w600,
  //                                         ),
  //                                       ),
  //                                       Text(
  //                                         '${_payslips.length}',
  //                                         style: const TextStyle(
  //                                           color: AppColors.secoundPrimary,
  //                                           fontSize: 17,
  //                                           fontWeight: FontWeight.bold,
  //                                         ),
  //                                       ),
  //                                     ],
  //                                   ),
  //                                 ),
  //                                 Container(
  //                                   width: 1,
  //                                   height: 28,
  //                                   color: Colors.grey.shade300,
  //                                 ),
  //                                 Expanded(
  //                                   child: Padding(
  //                                     padding: const EdgeInsets.only(left: 14),
  //                                     child: Column(
  //                                       crossAxisAlignment:
  //                                           CrossAxisAlignment.start,
  //                                       children: [
  //                                         const Text(
  //                                           'Latest Net Pay',
  //                                           style: TextStyle(
  //                                             color: AppColors.dullBlackColor,
  //                                             fontSize: 11.5,
  //                                             fontWeight: FontWeight.w600,
  //                                           ),
  //                                         ),
  //                                         FittedBox(
  //                                           fit: BoxFit.scaleDown,
  //                                           child: Text(
  //                                             latestNetPay,
  //                                             style: const TextStyle(
  //                                               color: AppColors
  //                                                   .bookingStatusSettled,
  //                                               fontSize: 17,
  //                                               fontWeight: FontWeight.bold,
  //                                             ),
  //                                           ),
  //                                         ),
  //                                       ],
  //                                     ),
  //                                   ),
  //                                 ),
  //                               ],
  //                             ),
  //                           );
  //                         }
  //
  //                         final slip = _payslips[index - 1];
  //                         final entry = slip.payrollEntry;
  //                         final accentColor = _statusColor(slip.status);
  //                         final isDownloading = _downloadingSlipId == slip.id;
  //
  //                         return GestureDetector(
  //                           onTap: () => _openDetail(slip),
  //                           child: OmJayLeftAccentCard(
  //                             accentColor: accentColor,
  //                             child: Row(
  //                               crossAxisAlignment: CrossAxisAlignment.stretch,
  //                               children: [
  //                                 SizedBox(
  //                                   width: 96,
  //                                   child: Column(
  //                                     crossAxisAlignment:
  //                                         CrossAxisAlignment.start,
  //                                     children: [
  //                                       const Padding(
  //                                         padding:
  //                                             EdgeInsets.fromLTRB(10, 10, 6, 4),
  //                                         child: Text(
  //                                           'Period',
  //                                           style: TextStyle(
  //                                             color: AppColors.black,
  //                                             fontWeight: FontWeight.bold,
  //                                             fontSize: 13,
  //                                           ),
  //                                         ),
  //                                       ),
  //                                       Container(
  //                                         width: double.infinity,
  //                                         color: accentColor,
  //                                         padding: const EdgeInsets.symmetric(
  //                                           horizontal: 10,
  //                                           vertical: 4,
  //                                         ),
  //                                         child: Text(
  //                                           slip.shortMonthRibbon,
  //                                           style: const TextStyle(
  //                                             color: AppColors.white,
  //                                             fontWeight: FontWeight.bold,
  //                                             fontSize: 12.5,
  //                                           ),
  //                                         ),
  //                                       ),
  //                                       Padding(
  //                                         padding: const EdgeInsets.fromLTRB(
  //                                             10, 6, 6, 10),
  //                                         child: Text(
  //                                           'Pay Date\n${slip.formattedPayDate}',
  //                                           style: const TextStyle(
  //                                             color: AppColors.dullBlackColor,
  //                                             fontSize: 11,
  //                                           ),
  //                                         ),
  //                                       ),
  //                                     ],
  //                                   ),
  //                                 ),
  //                                 VerticalDivider(
  //                                   width: 1,
  //                                   thickness: 1,
  //                                   color: Colors.grey.shade300,
  //                                 ),
  //                                 Expanded(
  //                                   child: Padding(
  //                                     padding: const EdgeInsets.all(12),
  //                                     child: Column(
  //                                       crossAxisAlignment:
  //                                           CrossAxisAlignment.start,
  //                                       children: [
  //                                         Row(
  //                                           children: [
  //                                             Expanded(
  //                                               child: Text(
  //                                                 slip.displayMonthTitle,
  //                                                 style: const TextStyle(
  //                                                   color: AppColors
  //                                                       .secoundPrimary,
  //                                                   fontWeight: FontWeight.bold,
  //                                                   fontSize: 15,
  //                                                 ),
  //                                                 overflow:
  //                                                     TextOverflow.ellipsis,
  //                                               ),
  //                                             ),
  //                                             Container(
  //                                               padding:
  //                                                   const EdgeInsets.symmetric(
  //                                                 horizontal: 8,
  //                                                 vertical: 3,
  //                                               ),
  //                                               decoration: BoxDecoration(
  //                                                 color: accentColor
  //                                                     .withValues(alpha: 0.12),
  //                                                 borderRadius:
  //                                                     BorderRadius.circular(10),
  //                                               ),
  //                                               child: Text(
  //                                                 slip.status.toUpperCase(),
  //                                                 style: TextStyle(
  //                                                   color: accentColor,
  //                                                   fontWeight: FontWeight.bold,
  //                                                   fontSize: 10.5,
  //                                                 ),
  //                                               ),
  //                                             ),
  //                                           ],
  //                                         ),
  //                                         const SizedBox(height: 2),
  //                                         Text(
  //                                           slip.payslipNumber.isNotEmpty
  //                                               ? slip.payslipNumber
  //                                               : 'Slip #${slip.id}',
  //                                           style: const TextStyle(
  //                                             color: AppColors.dullBlackColor,
  //                                             fontSize: 12,
  //                                             fontWeight: FontWeight.w600,
  //                                           ),
  //                                         ),
  //                                         const SizedBox(height: 2),
  //                                         Text(
  //                                           slip.formattedPayPeriod,
  //                                           style: const TextStyle(
  //                                             color: AppColors.dullBlackColor,
  //                                             fontSize: 11.5,
  //                                           ),
  //                                         ),
  //                                         Divider(
  //                                           height: 14,
  //                                           color: Colors.grey.shade300,
  //                                         ),
  //                                         if (entry != null) ...[
  //                                           Row(
  //                                             children: [
  //                                               Expanded(
  //                                                 child: Column(
  //                                                   crossAxisAlignment:
  //                                                       CrossAxisAlignment
  //                                                           .start,
  //                                                   children: [
  //                                                     const Text(
  //                                                       'Net Pay',
  //                                                       style: TextStyle(
  //                                                         color: AppColors
  //                                                             .dullBlackColor,
  //                                                         fontSize: 11,
  //                                                       ),
  //                                                     ),
  //                                                     Text(
  //                                                       PayslipRecord
  //                                                           .formatAmount(
  //                                                         entry.netPay,
  //                                                       ),
  //                                                       style: const TextStyle(
  //                                                         color: AppColors
  //                                                             .bookingStatusSettled,
  //                                                         fontWeight:
  //                                                             FontWeight.bold,
  //                                                         fontSize: 15,
  //                                                       ),
  //                                                     ),
  //                                                   ],
  //                                                 ),
  //                                               ),
  //                                               Expanded(
  //                                                 child: Column(
  //                                                   crossAxisAlignment:
  //                                                       CrossAxisAlignment
  //                                                           .start,
  //                                                   children: [
  //                                                     const Text(
  //                                                       'Paid Days',
  //                                                       style: TextStyle(
  //                                                         color: AppColors
  //                                                             .dullBlackColor,
  //                                                         fontSize: 11,
  //                                                       ),
  //                                                     ),
  //                                                     Text(
  //                                                       '${PayslipRecord.formatDays(entry.effectivePaidDays)} / ${PayslipRecord.formatDays(entry.workingDays)}',
  //                                                       style: const TextStyle(
  //                                                         color: AppColors
  //                                                             .secoundPrimary,
  //                                                         fontWeight:
  //                                                             FontWeight.bold,
  //                                                         fontSize: 13.5,
  //                                                       ),
  //                                                     ),
  //                                                   ],
  //                                                 ),
  //                                               ),
  //                                             ],
  //                                           ),
  //                                           const SizedBox(height: 6),
  //                                         ],
  //                                         if (slip.paymentMode != null) ...[
  //                                           Text(
  //                                             'Mode: ${slip.paymentMode}',
  //                                             style: const TextStyle(
  //                                               color: AppColors.darkBlack,
  //                                               fontSize: 11.5,
  //                                               fontWeight: FontWeight.w500,
  //                                             ),
  //                                           ),
  //                                           const SizedBox(height: 8),
  //                                         ],
  //                                         Wrap(
  //                                           spacing: 8,
  //                                           runSpacing: 6,
  //                                           children: [
  //                                             InkWell(
  //                                               onTap: () => _openDetail(slip),
  //                                               borderRadius:
  //                                                   BorderRadius.circular(6),
  //                                               child: Container(
  //                                                 padding: const EdgeInsets
  //                                                     .symmetric(
  //                                                   horizontal: 10,
  //                                                   vertical: 6,
  //                                                 ),
  //                                                 decoration: BoxDecoration(
  //                                                   color: AppColors
  //                                                       .secoundPrimary,
  //                                                   borderRadius:
  //                                                       BorderRadius.circular(
  //                                                           6),
  //                                                 ),
  //                                                 child: const Row(
  //                                                   mainAxisSize:
  //                                                       MainAxisSize.min,
  //                                                   children: [
  //                                                     Icon(
  //                                                       Icons.receipt_long,
  //                                                       size: 13,
  //                                                       color: Colors.white,
  //                                                     ),
  //                                                     SizedBox(width: 4),
  //                                                     Text(
  //                                                       'View Slip',
  //                                                       style: TextStyle(
  //                                                         color: Colors.white,
  //                                                         fontSize: 11.5,
  //                                                         fontWeight:
  //                                                             FontWeight.bold,
  //                                                       ),
  //                                                     ),
  //                                                   ],
  //                                                 ),
  //                                               ),
  //                                             ),
  //                                             InkWell(
  //                                               onTap: _downloadingSlipId != null
  //                                                   ? null
  //                                                   : () => _downloadSlip(slip),
  //                                               borderRadius:
  //                                                   BorderRadius.circular(6),
  //                                               child: Container(
  //                                                 padding: const EdgeInsets
  //                                                     .symmetric(
  //                                                   horizontal: 10,
  //                                                   vertical: 6,
  //                                                 ),
  //                                                 decoration: BoxDecoration(
  //                                                   color: AppColors.primary,
  //                                                   borderRadius:
  //                                                       BorderRadius.circular(
  //                                                           6),
  //                                                 ),
  //                                                 child: Row(
  //                                                   mainAxisSize:
  //                                                       MainAxisSize.min,
  //                                                   children: [
  //                                                     if (isDownloading)
  //                                                       const SizedBox(
  //                                                         width: 13,
  //                                                         height: 13,
  //                                                         child:
  //                                                             CircularProgressIndicator(
  //                                                           strokeWidth: 2,
  //                                                           color: Colors.white,
  //                                                         ),
  //                                                       )
  //                                                     else
  //                                                       const Icon(
  //                                                         Icons
  //                                                             .download_rounded,
  //                                                         size: 14,
  //                                                         color: Colors.white,
  //                                                       ),
  //                                                     const SizedBox(width: 4),
  //                                                     Text(
  //                                                       isDownloading
  //                                                           ? 'Downloading…'
  //                                                           : 'Download PDF',
  //                                                       style: const TextStyle(
  //                                                         color: Colors.white,
  //                                                         fontSize: 11.5,
  //                                                         fontWeight:
  //                                                             FontWeight.bold,
  //                                                       ),
  //                                                     ),
  //                                                   ],
  //                                                 ),
  //                                               ),
  //                                             ),
  //                                           ],
  //                                         ),
  //                                       ],
  //                                     ),
  //                                   ),
  //                                 ),
  //                               ],
  //                             ),
  //                           ),
  //                         );
  //                       },
  //                     ),
  //                   ),
  //   );
  // }
}
