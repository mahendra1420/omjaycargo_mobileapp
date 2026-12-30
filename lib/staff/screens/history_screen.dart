import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:omjaycargo/assets/app_colors.dart';

import '../models/clock_in_record.dart';
import '../models/location_history.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../widgets/staff_drawer.dart';
import '../widgets/staff_ui.dart';
import 'attendance_location_map_screen.dart';
import 'employees_screen.dart';
import 'personal_expense_screen.dart';

class HistoryScreen extends StatefulWidget {
  final String? employeeId;
  final AuthService? authService;
  final FirestoreService? firestoreService;
  final List<ClockInRecord>? initialRecords;
  final Map<String, DailyLocationHistory>? initialLocationHistories;
  final RouteMapWidgetBuilder? mapBuilderOverride;
  final bool embedded;
  final ScrollController? scrollController;
  final VoidCallback? onOpenDrawer;

  const HistoryScreen({
    super.key,
    this.employeeId,
    this.authService,
    this.firestoreService,
    this.initialRecords,
    this.initialLocationHistories,
    this.mapBuilderOverride,
    this.embedded = false,
    this.scrollController,
    this.onOpenDrawer,
  });

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  static const Color _stitchDarkSheet = Color(0xFF1A222D);
  static const Color _stitchSurfaceContainer = Color(0xFFF4F6F5);
  static const Color _stitchNavyTint = Color(0xFFE9F1FF);
  static const Color _stitchOutlineVariant = Color(0xFFD9DDE2);
  static const Color _stitchTextMuted = Color(0xFF666666);

  ScrollController? _ownedScrollController;
  ScrollController get _scrollController =>
      widget.scrollController ?? (_ownedScrollController ??= ScrollController());

  late final AuthService _auth;
  late final FirestoreService _firestore;

  List<ClockInRecord> _records = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _auth = widget.authService ?? AuthService();
    _firestore = widget.firestoreService ?? FirestoreService();

    if (widget.initialRecords != null) {
      _records = List<ClockInRecord>.from(widget.initialRecords!)
        ..sort((a, b) => b.displayDate.compareTo(a.displayDate));
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _ownedScrollController?.dispose();
    super.dispose();
  }

  String get _resolvedEmployeeId {
    final explicitId = widget.employeeId?.trim() ?? '';
    if (explicitId.isNotEmpty) return explicitId;
    return _auth.currentUser?.uid ?? '';
  }

  Future<void> _load() async {
    final targetUid = _resolvedEmployeeId;
    if (targetUid.isEmpty) {
      setState(() {
        _loading = false;
        _error = 'Please sign in to view your attendance history.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final records = await _firestore.loadClockInsNewestFirst(targetUid);
      if (!mounted) return;
      setState(() {
        _records = records;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Failed to load history: $e';
      });
    }
  }

  void _openRouteMap(ClockInRecord r) {
    final empId = r.employeeId.trim().isNotEmpty
        ? r.employeeId.trim()
        : _resolvedEmployeeId;
    final dateKey = r.apiDateKey;
    final preloaded = widget.initialLocationHistories?[dateKey];

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AttendanceLocationMapScreen(
          employeeId: empId,
          date: dateKey,
          attendanceRecord: r,
          firestoreService: _firestore,
          initialHistory: preloaded,
          mapBuilderOverride: widget.mapBuilderOverride,
        ),
      ),
    );
  }

  void _openExpensesScreen() {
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
    Navigator.pushReplacement(
      context,
      omJayNoTransitionRoute(
        (_) => EmployeesScreen(
          authService: widget.authService,
          firestoreService: _firestore,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalKm = _records.fold<double>(
      0.0,
      (sum, item) => sum + (item.totalDistanceKm ?? 0.0),
    );
    final headerMonth = _records.isNotEmpty
        ? DateFormat('MMMM y').format(_records.first.displayDate)
        : DateFormat('MMMM y').format(DateTime.now());

    final Widget kpiHeroBand = OmJayStitchHeroBand(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
      child: Container(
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
                  label: 'Attendance Days',
                  value: '${_records.length}',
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
                  label: 'Total KM Covered',
                  value: '${totalKm.toStringAsFixed(2)} km',
                  valueColor: AppColors.black,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final content = OmJayStitchFixedBody(
      header: OmJayStitchAppBar(
        title: 'Attendance History',
        subtitle: headerMonth,
        leading: OmJayStitchMenuButton(onTap: widget.onOpenDrawer),
      ),
      child: _buildBodyContent(context, kpiHeroBand: kpiHeroBand),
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
        activeTab: OmJayStaffNavTab.attendance,
        authService: _auth,
        staffId: _resolvedEmployeeId,
        staffName: _records.isNotEmpty ? _records.first.employeeName : null,
      ),
      bottomNavigationBar: _buildStitchBottomNav(),
      body: content,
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

  Widget _buildBodyContent(
    BuildContext context, {
    required Widget kpiHeroBand,
  }) {
    Widget wrapState(Widget stateWidget) {
      return OmJayStitchCenteredPane(
        controller: _scrollController,
        onRefresh: _load,
        topHeader: kpiHeroBand,
        child: stateWidget,
      );
    }

    if (_loading) {
      return wrapState(
        const CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (_error != null) {
      return wrapState(
        Padding(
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
                  onPressed: _load,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_records.isEmpty) {
      return wrapState(
        Container(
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
                Icons.history,
                size: 56,
                color: AppColors.extraLightGrey,
              ),
              SizedBox(height: 12),
              Text(
                'No attendance records yet.',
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

    final countLabel =
        '${_records.length} ${_records.length == 1 ? 'record' : 'records'}';

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _load,
      child: ListView.builder(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        itemCount: _records.length + 2,
        itemBuilder: (_, index) {
          if (index == 0) return kpiHeroBand;
          if (index == 1) {
            return OmJayStitchSectionBar(
              title: 'RECENT LOGS',
              countLabel: countLabel,
            );
          }
          final itemIdx = index - 2;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              itemIdx == _records.length - 1 ? 24 : 12,
            ),
            child: _buildStitchRecordCard(_records[itemIdx]),
          );
        },
      ),
    );
  }

  Widget _buildStitchRecordCard(ClockInRecord r) {
    final displayDt = r.displayDate;
    final dayRibbon = DateFormat('d MMM').format(displayDt);
    final weekdayStr = DateFormat('EEE').format(displayDt);
    final inTimeStr =
        r.hasClockIn ? DateFormat('h:mm a').format(r.clockedAt) : '--:--';
    final outTimeStr = r.clockOutAt != null
        ? DateFormat('h:mm a').format(r.clockOutAt!)
        : (r.hasClockIn ? 'Pending' : '--:--');
    final hoursStr = (r.workingHours != null && r.workingHours!.trim().isNotEmpty)
        ? r.workingHours!.trim()
        : '0.00';

    final isCompleted = r.clockOutAt != null;
    final isOnLeave = r.status?.trim().toLowerCase() == 'on_leave';
    final badgeBgColor = isOnLeave
        ? _stitchDarkSheet
        : (r.hasClockIn || isCompleted)
            ? AppColors.secoundPrimary
            : _stitchDarkSheet;

    final statusText = (r.status != null && r.status!.trim().isNotEmpty)
        ? r.status!.replaceAll('_', ' ').toUpperCase()
        : null;

    final footerSubLabel = (r.notes != null && r.notes!.trim().isNotEmpty)
        ? r.notes!.trim()
        : isCompleted
            ? 'Shift logged'
            : (r.hasClockIn ? 'Shift in progress' : null);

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
          // Header: Date box + Name/ID + Status Pill
          Row(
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
                        color: badgeBgColor,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        children: [
                          Text(
                            dayRibbon,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              height: 1.15,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            weekdayStr,
                            maxLines: 1,
                            style: const TextStyle(
                              color: _stitchNavyTint,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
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
                            r.employeeName.isNotEmpty
                                ? r.employeeName
                                : 'Staff #${r.employeeId}',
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
                            'ID: ${r.employeeId} • ${displayDt.year}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _stitchTextMuted,
                              fontSize: 12,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (statusText != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: isOnLeave
                        ? AppColors.white
                        : AppColors.secoundPrimary,
                    borderRadius: BorderRadius.circular(999),
                    border: isOnLeave
                        ? Border.all(color: _stitchDarkSheet)
                        : null,
                  ),
                  child: Text(
                    statusText,
                    style: TextStyle(
                      color: isOnLeave ? AppColors.black : AppColors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          // 3-Column Metrics Strip
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: _stitchSurfaceContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: _buildMetricCell(
                      label: 'In',
                      value: inTimeStr,
                      valueColor: r.hasClockIn
                          ? AppColors.secoundPrimary
                          : AppColors.black,
                    ),
                  ),
                  Container(width: 1, color: _stitchOutlineVariant),
                  Expanded(
                    child: _buildMetricCell(
                      label: 'Out',
                      value: outTimeStr,
                      valueColor: isCompleted
                          ? AppColors.black
                          : (r.hasClockIn
                              ? AppColors.primary
                              : AppColors.black),
                    ),
                  ),
                  Container(width: 1, color: _stitchOutlineVariant),
                  Expanded(
                    child: _buildMetricCell(
                      label: 'Hours',
                      value: hoursStr,
                      valueColor: AppColors.secoundPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: _stitchOutlineVariant),
          const SizedBox(height: 10),
          // Footer: Covered KM + note on left, View More button on right
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.route,
                          size: 16,
                          color: AppColors.secoundPrimary,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            'Covered: ${r.formattedDistanceKm}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.secoundPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (footerSubLabel != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        footerSubLabel,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _stitchTextMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Material(
                color: _stitchDarkSheet,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _openRouteMap(r),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.map_outlined,
                          size: 16,
                          color: AppColors.white,
                        ),
                        SizedBox(width: 5),
                        Text(
                          'View More',
                          style: TextStyle(
                            color: AppColors.white,
                            fontSize: 12,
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
      activeTab: OmJayStaffNavTab.attendance,
      onHomeTap: () => Navigator.of(context).popUntil((r) => r.isFirst),
      onAttendanceTap: () => omJayScrollToTop(_scrollController),
      onExpensesTap: _openExpensesScreen,
      onProfileTap: _openProfileScreen,
    );
  }

  // ==================== OLD ATTENDANCE HISTORY UI (COMMENTED) ====================
  // @override
  // Widget build(BuildContext context) {
  //   final totalKm = _records.fold<double>(
  //     0.0,
  //     (sum, item) => sum + (item.totalDistanceKm ?? 0.0),
  //   );
  //
  //   return Scaffold(
  //     backgroundColor: AppColors.allScreenBGColor,
  //     appBar: omJayStaffAppBar(
  //       context,
  //       title: 'Attendance History',
  //       actions: [
  //         OmJayIconBox(
  //           onTap: _load,
  //           fallbackIcon: Icons.refresh,
  //           iconColor: AppColors.secoundPrimary,
  //           tooltip: 'Refresh',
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
  //                           onPressed: _load,
  //                           icon: const Icon(Icons.refresh),
  //                           label: const Text('Retry'),
  //                         ),
  //                       ],
  //                     ),
  //                   ),
  //                 ),
  //               )
  //             : _records.isEmpty
  //                 ? RefreshIndicator(
  //                     color: AppColors.primary,
  //                     onRefresh: _load,
  //                     child: ListView(
  //                       children: const [
  //                         SizedBox(height: 140),
  //                         Icon(
  //                           Icons.history,
  //                           size: 64,
  //                           color: AppColors.extraLightGrey,
  //                         ),
  //                         SizedBox(height: 12),
  //                         Center(
  //                           child: Text(
  //                             'No attendance records yet.',
  //                             style: TextStyle(color: AppColors.dullBlackColor),
  //                           ),
  //                         ),
  //                       ],
  //                     ),
  //                   )
  //                 : RefreshIndicator(
  //                     color: AppColors.primary,
  //                     onRefresh: _load,
  //                     child: ListView.separated(
  //                       padding: const EdgeInsets.fromLTRB(14, 8, 14, 20),
  //                       itemCount: _records.length + 1,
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
  //                                         'Attendance Days',
  //                                         style: TextStyle(
  //                                           color: AppColors.dullBlackColor,
  //                                           fontSize: 11.5,
  //                                           fontWeight: FontWeight.w600,
  //                                         ),
  //                                       ),
  //                                       Text(
  //                                         '${_records.length}',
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
  //                                           'Total KM Covered',
  //                                           style: TextStyle(
  //                                             color: AppColors.dullBlackColor,
  //                                             fontSize: 11.5,
  //                                             fontWeight: FontWeight.w600,
  //                                           ),
  //                                         ),
  //                                         Text(
  //                                           '${totalKm.toStringAsFixed(2)} km',
  //                                           style: const TextStyle(
  //                                             color: AppColors.primary,
  //                                             fontSize: 17,
  //                                             fontWeight: FontWeight.bold,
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
  //                         final r = _records[index - 1];
  //                         final displayDt = r.displayDate;
  //                         final dayRibbon =
  //                             DateFormat('dd MMM').format(displayDt);
  //                         final yearDay =
  //                             DateFormat('EEE, y').format(displayDt);
  //                         final inTimeStr = r.hasClockIn
  //                             ? DateFormat('h:mm a').format(r.clockedAt)
  //                             : '--:--';
  //                         final outTimeStr = r.clockOutAt != null
  //                             ? DateFormat('h:mm a').format(r.clockOutAt!)
  //                             : (r.hasClockIn ? 'Pending' : '--:--');
  //                         final isCompleted = r.clockOutAt != null;
  //                         final isOnLeave =
  //                             r.status?.trim().toLowerCase() == 'on_leave';
  //                         final accentColor = isOnLeave
  //                             ? AppColors.bookingStatusApproved
  //                             : isCompleted
  //                                 ? AppColors.secoundPrimary
  //                                 : AppColors.primary;
  //
  //                         return OmJayLeftAccentCard(
  //                           accentColor: accentColor,
  //                           child: Row(
  //                             crossAxisAlignment: CrossAxisAlignment.stretch,
  //                             children: [
  //                               SizedBox(
  //                                 width: 92,
  //                                 child: Column(
  //                                   crossAxisAlignment:
  //                                       CrossAxisAlignment.start,
  //                                   children: [
  //                                     const Padding(
  //                                       padding:
  //                                           EdgeInsets.fromLTRB(10, 10, 6, 4),
  //                                       child: Text(
  //                                         'Date',
  //                                         style: TextStyle(
  //                                           color: AppColors.black,
  //                                           fontWeight: FontWeight.bold,
  //                                           fontSize: 13,
  //                                         ),
  //                                       ),
  //                                     ),
  //                                     Container(
  //                                       width: double.infinity,
  //                                       color: accentColor,
  //                                       padding: const EdgeInsets.symmetric(
  //                                         horizontal: 10,
  //                                         vertical: 4,
  //                                       ),
  //                                       child: Text(
  //                                         dayRibbon,
  //                                         style: const TextStyle(
  //                                           color: AppColors.white,
  //                                           fontWeight: FontWeight.bold,
  //                                           fontSize: 13,
  //                                         ),
  //                                       ),
  //                                     ),
  //                                     Padding(
  //                                       padding: const EdgeInsets.fromLTRB(
  //                                           10, 6, 6, 10),
  //                                       child: Text(
  //                                         yearDay,
  //                                         style: const TextStyle(
  //                                           color: AppColors.dullBlackColor,
  //                                           fontSize: 11.5,
  //                                         ),
  //                                       ),
  //                                     ),
  //                                   ],
  //                                 ),
  //                               ),
  //                               VerticalDivider(
  //                                 width: 1,
  //                                 thickness: 1,
  //                                 color: Colors.grey.shade300,
  //                               ),
  //                               Expanded(
  //                                 child: Padding(
  //                                   padding: const EdgeInsets.all(12),
  //                                   child: Column(
  //                                     crossAxisAlignment:
  //                                         CrossAxisAlignment.start,
  //                                     children: [
  //                                       Row(
  //                                         children: [
  //                                           Expanded(
  //                                             child: Text(
  //                                               r.employeeName.isNotEmpty
  //                                                   ? r.employeeName
  //                                                   : 'Staff #${r.employeeId}',
  //                                               style: const TextStyle(
  //                                                 color:
  //                                                     AppColors.secoundPrimary,
  //                                                 fontWeight: FontWeight.bold,
  //                                                 fontSize: 15,
  //                                               ),
  //                                               overflow: TextOverflow.ellipsis,
  //                                             ),
  //                                           ),
  //                                           if (r.status != null &&
  //                                               r.status!.isNotEmpty)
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
  //                                                 r.status!
  //                                                     .replaceAll('_', ' ')
  //                                                     .toUpperCase(),
  //                                                 style: TextStyle(
  //                                                   color: accentColor,
  //                                                   fontWeight: FontWeight.bold,
  //                                                   fontSize: 10.5,
  //                                                 ),
  //                                               ),
  //                                             ),
  //                                         ],
  //                                       ),
  //                                       const SizedBox(height: 2),
  //                                       Text(
  //                                         'ID: ${r.employeeId}',
  //                                         style: const TextStyle(
  //                                           color: AppColors.dullBlackColor,
  //                                           fontSize: 12,
  //                                         ),
  //                                       ),
  //                                       Divider(
  //                                         height: 14,
  //                                         color: Colors.grey.shade300,
  //                                       ),
  //                                       Row(
  //                                         children: [
  //                                           Expanded(
  //                                             child: Text(
  //                                               'In: $inTimeStr',
  //                                               style: const TextStyle(
  //                                                 color: AppColors
  //                                                     .bookingStatusSettled,
  //                                                 fontWeight: FontWeight.bold,
  //                                                 fontSize: 13,
  //                                               ),
  //                                             ),
  //                                           ),
  //                                           Expanded(
  //                                             child: Text(
  //                                               'Out: $outTimeStr',
  //                                               style: TextStyle(
  //                                                 color: isCompleted
  //                                                     ? AppColors.primary
  //                                                     : AppColors
  //                                                         .dullBlackColor,
  //                                                 fontWeight: FontWeight.bold,
  //                                                 fontSize: 13,
  //                                               ),
  //                                             ),
  //                                           ),
  //                                         ],
  //                                       ),
  //                                       if (r.workingHours != null &&
  //                                           r.workingHours!.isNotEmpty) ...[
  //                                         const SizedBox(height: 4),
  //                                         Text(
  //                                           'Working Hours: ${r.workingHours}',
  //                                           style: const TextStyle(
  //                                             color: AppColors.darkBlack,
  //                                             fontSize: 12,
  //                                             fontWeight: FontWeight.w500,
  //                                           ),
  //                                         ),
  //                                       ],
  //                                       const SizedBox(height: 6),
  //                                       Container(
  //                                         padding: const EdgeInsets.symmetric(
  //                                           horizontal: 9,
  //                                           vertical: 6,
  //                                         ),
  //                                         decoration: BoxDecoration(
  //                                           color: AppColors.windowColor,
  //                                           borderRadius:
  //                                               BorderRadius.circular(8),
  //                                         ),
  //                                         child: Row(
  //                                           children: [
  //                                             const Icon(
  //                                               Icons.route,
  //                                               size: 16,
  //                                               color: AppColors.primary,
  //                                             ),
  //                                             const SizedBox(width: 6),
  //                                             Expanded(
  //                                               child: Text(
  //                                                 'Covered: ${r.formattedDistanceKm}',
  //                                                 style: const TextStyle(
  //                                                   color: AppColors
  //                                                       .secoundPrimary,
  //                                                   fontSize: 12.5,
  //                                                   fontWeight: FontWeight.bold,
  //                                                 ),
  //                                               ),
  //                                             ),
  //                                             InkWell(
  //                                               onTap: () => _openRouteMap(r),
  //                                               borderRadius:
  //                                                   BorderRadius.circular(6),
  //                                               child: Container(
  //                                                 padding: const EdgeInsets
  //                                                     .symmetric(
  //                                                   horizontal: 9,
  //                                                   vertical: 4,
  //                                                 ),
  //                                                 decoration: BoxDecoration(
  //                                                   color: AppColors
  //                                                       .secoundPrimary,
  //                                                   borderRadius:
  //                                                       BorderRadius.circular(
  //                                                     6,
  //                                                   ),
  //                                                 ),
  //                                                 child: const Row(
  //                                                   mainAxisSize:
  //                                                       MainAxisSize.min,
  //                                                   children: [
  //                                                     Icon(
  //                                                       Icons.map_outlined,
  //                                                       size: 13,
  //                                                       color: Colors.white,
  //                                                     ),
  //                                                     SizedBox(width: 4),
  //                                                     Text(
  //                                                       'View More',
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
  //                                           ],
  //                                         ),
  //                                       ),
  //                                       if (r.notes != null &&
  //                                           r.notes!.trim().isNotEmpty) ...[
  //                                         const SizedBox(height: 6),
  //                                         Text(
  //                                           r.notes!,
  //                                           style: const TextStyle(
  //                                             color: AppColors.dullBlackColor,
  //                                             fontSize: 12,
  //                                           ),
  //                                         ),
  //                                       ],
  //                                     ],
  //                                   ),
  //                                 ),
  //                               ),
  //                             ],
  //                           ),
  //                         );
  //                       },
  //                     ),
  //                   ),
  //   );
  // }
}
