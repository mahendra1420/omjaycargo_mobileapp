import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:omjaycargo/assets/app_colors.dart';

import '../models/clock_in_record.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../widgets/staff_ui.dart';

class HistoryScreen extends StatefulWidget {
  final String? employeeId;
  final AuthService? authService;
  final FirestoreService? firestoreService;
  final List<ClockInRecord>? initialRecords;

  const HistoryScreen({
    super.key,
    this.employeeId,
    this.authService,
    this.firestoreService,
    this.initialRecords,
  });

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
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

  Future<void> _load() async {
    final explicitId = widget.employeeId?.trim() ?? '';
    final user = _auth.currentUser;
    final targetUid = explicitId.isNotEmpty ? explicitId : (user?.uid ?? '');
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.allScreenBGColor,
      appBar: omJayStaffAppBar(
        context,
        title: 'Attendance History',
        actions: [
          OmJayIconBox(
            onTap: _load,
            fallbackIcon: Icons.refresh,
            iconColor: AppColors.secoundPrimary,
            tooltip: 'Refresh',
            margin: const EdgeInsets.only(right: 12),
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            )
          : _error != null
              ? Center(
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
                )
              : _records.isEmpty
                  ? RefreshIndicator(
                      color: AppColors.primary,
                      onRefresh: _load,
                      child: ListView(
                        children: const [
                          SizedBox(height: 140),
                          Icon(
                            Icons.history,
                            size: 64,
                            color: AppColors.extraLightGrey,
                          ),
                          SizedBox(height: 12),
                          Center(
                            child: Text(
                              'No attendance records yet.',
                              style: TextStyle(color: AppColors.dullBlackColor),
                            ),
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      color: AppColors.primary,
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 20),
                        itemCount: _records.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, i) {
                          final r = _records[i];
                          final displayDt = r.displayDate;
                          final dayRibbon =
                              DateFormat('dd MMM').format(displayDt);
                          final yearDay =
                              DateFormat('EEE, y').format(displayDt);
                          final inTimeStr = r.hasClockIn
                              ? DateFormat('h:mm a').format(r.clockedAt)
                              : '--:--';
                          final outTimeStr = r.clockOutAt != null
                              ? DateFormat('h:mm a').format(r.clockOutAt!)
                              : (r.hasClockIn ? 'Pending' : '--:--');
                          final isCompleted = r.clockOutAt != null;
                          final isOnLeave =
                              r.status?.trim().toLowerCase() == 'on_leave';
                          final accentColor = isOnLeave
                              ? AppColors.bookingStatusApproved
                              : isCompleted
                                  ? AppColors.secoundPrimary
                                  : AppColors.primary;

                          return OmJayLeftAccentCard(
                            accentColor: accentColor,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(
                                  width: 92,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Padding(
                                        padding:
                                            EdgeInsets.fromLTRB(10, 10, 6, 4),
                                        child: Text(
                                          'Date',
                                          style: TextStyle(
                                            color: AppColors.black,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                      Container(
                                        width: double.infinity,
                                        color: accentColor,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        child: Text(
                                          dayRibbon,
                                          style: const TextStyle(
                                            color: AppColors.white,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                            10, 6, 6, 10),
                                        child: Text(
                                          yearDay,
                                          style: const TextStyle(
                                            color: AppColors.dullBlackColor,
                                            fontSize: 11.5,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                VerticalDivider(
                                  width: 1,
                                  thickness: 1,
                                  color: Colors.grey.shade300,
                                ),
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                r.employeeName.isNotEmpty
                                                    ? r.employeeName
                                                    : 'Staff #${r.employeeId}',
                                                style: const TextStyle(
                                                  color:
                                                      AppColors.secoundPrimary,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 15,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            if (r.status != null &&
                                                r.status!.isNotEmpty)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 3,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: accentColor
                                                      .withValues(alpha: 0.12),
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                                child: Text(
                                                  r.status!
                                                      .replaceAll('_', ' ')
                                                      .toUpperCase(),
                                                  style: TextStyle(
                                                    color: accentColor,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 10.5,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'ID: ${r.employeeId}',
                                          style: const TextStyle(
                                            color: AppColors.dullBlackColor,
                                            fontSize: 12,
                                          ),
                                        ),
                                        Divider(
                                          height: 14,
                                          color: Colors.grey.shade300,
                                        ),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                'In: $inTimeStr',
                                                style: const TextStyle(
                                                  color: AppColors
                                                      .bookingStatusSettled,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ),
                                            Expanded(
                                              child: Text(
                                                'Out: $outTimeStr',
                                                style: TextStyle(
                                                  color: isCompleted
                                                      ? AppColors.primary
                                                      : AppColors
                                                          .dullBlackColor,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (r.workingHours != null &&
                                            r.workingHours!.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            'Working Hours: ${r.workingHours}',
                                            style: const TextStyle(
                                              color: AppColors.darkBlack,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                        if (r.notes != null &&
                                            r.notes!.trim().isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            r.notes!,
                                            style: const TextStyle(
                                              color: AppColors.dullBlackColor,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
