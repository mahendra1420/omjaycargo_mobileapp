import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:omjaycargo/assets/app_colors.dart';

import '../../common_widget/award_banner_slider.dart';
import '../../common_widget/omjay_drawer_widgets.dart';
import '../../data/models/awards_model.dart';
import '../../screen/login.dart' as app_login;
import '../models/clock_in_record.dart';
import '../models/employee.dart';
import '../models/hrms_profile.dart';
import '../services/auth_service.dart';
import '../services/background_location_service.dart';
import '../services/face_match_service.dart';
import '../services/firestore_service.dart';
import '../services/hrms_awards_service.dart';
import '../services/hrms_expense_service.dart';
import '../services/hrms_profile_service.dart';
import '../services/location_service.dart';
import '../widgets/staff_drawer.dart';
import '../widgets/staff_ui.dart';
import 'clock_in_screen.dart';
import 'employees_screen.dart';
import 'history_screen.dart';
import 'leave_screen.dart';
import 'payslip_screen.dart';
import 'personal_expense_screen.dart';
import 'register_screen.dart';

class HomeScreen extends StatefulWidget {
  final String? initialError;
  final AuthService? authService;
  final FirestoreService? firestoreService;
  final HrmsProfileService? profileService;
  final LocationService? locationService;
  final BackgroundLocationService? backgroundLocationService;
  final HrmsAwardsService? awardsService;
  final Employee? initialEmployee;
  final HrmsProfile? initialHrmsProfile;
  final List<AwardItem>? initialAwards;
  final bool? debugToolsOverride;

  const HomeScreen({
    super.key,
    this.initialError,
    this.authService,
    this.firestoreService,
    this.profileService,
    this.locationService,
    this.backgroundLocationService,
    this.awardsService,
    this.initialEmployee,
    this.initialHrmsProfile,
    this.initialAwards,
    this.debugToolsOverride,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static const Color _stitchDarkSheet = Color(0xFF1A222D);
  static const Color _stitchSurfaceContainer = Color(0xFFF4F6F5);
  static const Color _stitchNavyTint = Color(0xFFE9F1FF);
  static const Color _stitchOutlineVariant = Color(0xFFD9DDE2);
  static const Color _stitchTextMuted = Color(0xFF666666);

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final ScrollController _scrollController = ScrollController();
  final ScrollController _attendanceScrollController = ScrollController();
  final ScrollController _expensesScrollController = ScrollController();
  final ScrollController _profileScrollController = ScrollController();

  OmJayStaffNavTab _activeBottomTab = OmJayStaffNavTab.home;
  final Set<OmJayStaffNavTab> _visitedBottomTabs = <OmJayStaffNavTab>{
    OmJayStaffNavTab.home,
  };

  late final AuthService _auth;
  late final FirestoreService _firestore;
  late final HrmsProfileService _profileService;
  late final LocationService _locationService;
  late final BackgroundLocationService _backgroundLocation;
  late final HrmsAwardsService _awardsService;

  String? _initError;
  String? _profileError;
  bool _retrying = false;
  bool _loadingProfile = false;
  Employee? _employee;
  HrmsProfile? _hrmsProfile;
  ClockInRecord? _todayAttendance;
  LocationGateResult? _locationGateWarning;
  BackgroundTrackingStatus? _trackingStatus;
  bool _syncingLocationNow = false;
  List<AwardItem> _awards = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initError = widget.initialError;
    _auth = widget.authService ?? AuthService();
    _firestore = widget.firestoreService ?? FirestoreService();
    _profileService = widget.profileService ?? HrmsProfileService();
    _locationService = widget.locationService ?? LocationService();
    _backgroundLocation =
        widget.backgroundLocationService ?? BackgroundLocationService.instance;
    _awardsService = widget.awardsService ??
        HrmsAwardsService(apiClient: widget.profileService?.apiClient);

    if (widget.initialAwards != null) {
      _awards = widget.initialAwards!
          .where((item) => item.resolvedCertificateUrl != null)
          .toList(growable: false);
    }

    if (widget.initialEmployee != null) {
      _employee = widget.initialEmployee;
      _hrmsProfile = widget.initialHrmsProfile;
      if (widget.awardsService != null && widget.initialAwards == null) {
        _loadAwards();
      }
    } else {
      _loadProfile();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollController.dispose();
    _attendanceScrollController.dispose();
    _expensesScrollController.dispose();
    _profileScrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshLocationStateOnly();
    }
  }

  Future<void> _refreshLocationStateOnly() async {
    final rec = _todayAttendance;
    final staffId = _resolvedStaffId;
    if (staffId.isEmpty) return;
    await _reconcileBackgroundLocation(staffId: staffId, todayRec: rec);
  }

  String get _resolvedStaffId {
    final hrmsUser = _hrmsProfile?.user;
    if (hrmsUser != null && hrmsUser.id > 0) return hrmsUser.id.toString();
    if (_employee?.uid.isNotEmpty == true) return _employee!.uid;
    if (_employee?.id.isNotEmpty == true) return _employee!.id;
    return _auth.currentUser?.uid ?? '';
  }

  Future<void> _loadProfile() async {
    final user = _auth.currentUser;
    if (user == null) return;

    final awardsFuture = _loadAwards();
    setState(() {
      _loadingProfile = true;
      _profileError = null;
    });

    try {
      final hrmsProfile = await _profileService.resolveAndPersistHrmsUserId(
        email: user.email,
        persist: widget.authService == null,
      );
      final resolvedStaffUid =
          (hrmsProfile != null && hrmsProfile.user.id > 0)
              ? hrmsProfile.user.id.toString()
              : user.uid;

      final emp = await _firestore.getEmployeeByUid(resolvedStaffUid);
      ClockInRecord? todayRec;
      try {
        final history =
            await _firestore.loadClockInsNewestFirst(resolvedStaffUid);
        final todayKey = FirestoreService.formatDateKey(DateTime.now());
        for (final r in history) {
          final rKey = FirestoreService.formatDateKey(r.displayDate);
          if (rKey == todayKey) {
            todayRec = r;
            break;
          }
        }
      } catch (_) {}

      final effectiveEmp = (emp != null &&
              hrmsProfile != null &&
              emp.name == 'Staff' &&
              hrmsProfile.displayName.trim().isNotEmpty)
          ? emp.copyWith(
              name: hrmsProfile.displayName.trim(),
              email: emp.email ??
                  (hrmsProfile.displayEmail.isNotEmpty
                      ? hrmsProfile.displayEmail
                      : null),
              mobileNo: emp.mobileNo ?? hrmsProfile.phoneNumber,
            )
          : emp;

      if (!mounted) return;
      setState(() {
        _employee = effectiveEmp;
        _hrmsProfile = hrmsProfile;
        _todayAttendance = todayRec;
        _loadingProfile = false;
        if (effectiveEmp == null) {
          _profileError = 'No employee profile found for this account.';
        }
      });

      await _reconcileBackgroundLocation(
        staffId: resolvedStaffUid,
        todayRec: todayRec,
      );
      await awardsFuture;
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingProfile = false;
        _profileError = 'Failed to load online profile: $e';
      });
    }
  }

  Future<void> _loadAwards() async {
    final visible = await _awardsService.fetchVisibleAwards();
    if (!mounted) return;
    setState(() {
      _awards = visible;
    });
  }

  Future<void> _reconcileBackgroundLocation({
    required String staffId,
    required ClockInRecord? todayRec,
  }) async {
    final isOnDuty =
        todayRec != null && todayRec.hasClockIn && todayRec.clockOutAt == null;
    final todayKey = FirestoreService.formatDateKey(DateTime.now());

    if (isOnDuty) {
      final gate = await _locationService.inspectPermissionStatus(
        requireAlways: true,
        requireNotification: true,
        requireBatteryUnrestricted: true,
      );
      if (!mounted) return;
      if (!gate.isReady) {
        setState(() {
          _locationGateWarning = gate;
        });
        // Even if background "Allow all the time", notification, or battery
        // exemption is still pending, start/maintain tracking whenever GPS and
        // foreground location are available so >200m moves are never dropped.
        if (!gate.gpsEnabled || !gate.foregroundGranted) {
          return;
        }
      }

      var status = await _backgroundLocation.getStatus();
      final needsStartOrRestart = !status.isTracking ||
          status.employeeId != staffId ||
          status.dateKey != todayRec.apiDateKey ||
          !status.serviceRunning;
      if (needsStartOrRestart) {
        await _backgroundLocation.startTracking(
          employeeId: staffId,
          dateKey: todayRec.apiDateKey,
          initialLat: todayRec.clockInLatitude,
          initialLng: todayRec.clockInLongitude,
          initialAddress: todayRec.clockInAddress,
          startedAt: todayRec.clockedAt,
        );
      } else {
        await _backgroundLocation.checkLocationIfNeeded();
      }
      status = await _backgroundLocation.getStatus();
      if (!mounted) return;
      setState(() {
        if (gate.isReady) {
          _locationGateWarning = null;
        }
        _trackingStatus = status;
      });
      return;
    }

    final status = await _backgroundLocation.getStatus();
    if (status.isTracking &&
        ((todayRec != null && todayRec.clockOutAt != null) ||
            (status.dateKey != null && status.dateKey != todayKey))) {
      await _backgroundLocation.stopTracking();
    }
    if (!mounted) return;
    setState(() {
      _locationGateWarning = null;
      _trackingStatus = null;
    });
  }

  Future<void> _resolveLocationWarning() async {
    final gate = await _locationService.ensureForcefulLocationReady(
      requireAlways: true,
      requireNotification: true,
      requireBatteryUnrestricted: true,
    );
    if (!gate.isReady) {
      await _locationService.openResolutionForIssue(gate.issue);
    }
    await _refreshLocationStateOnly();
  }

  Future<void> _syncLocationNow() async {
    if (_syncingLocationNow) return;
    setState(() => _syncingLocationNow = true);
    try {
      await _backgroundLocation.syncNow();
      final status = await _backgroundLocation.getStatus();
      if (!mounted) return;
      setState(() {
        _trackingStatus = status;
        _syncingLocationNow = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _syncingLocationNow = false);
      }
    }
  }

  Future<void> _retryInit() async {
    setState(() => _retrying = true);
    try {
      await FaceMatchService.instance.init();
      if (mounted) {
        setState(() {
          _initError = null;
          _retrying = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _initError = e.toString();
          _retrying = false;
        });
      }
    }
  }

  Future<void> _signOut() async {
    final confirmed = await showOmJayLogoutConfirmDialog(context);
    if (!confirmed || !mounted) return;
    await _backgroundLocation.stopTracking();
    await _auth.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => app_login.LoginScreen()),
      (_) => false,
    );
  }

  Future<void> _openRegisterOrEnroll({Employee? existingEmployee}) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => RegisterScreen(
          keepCurrentSession: true,
          existingEmployee: existingEmployee,
        ),
      ),
    );
    if (changed == true && mounted) {
      await _loadProfile();
    }
  }

  Future<void> _openClockAction(AttendanceAction action) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ClockInScreen(
          initialEmployee: _employee,
          initialHrmsProfile: _hrmsProfile,
          action: action,
          authService: _auth,
          firestoreService: _firestore,
          profileService: _profileService,
          locationService: _locationService,
          backgroundLocationService: _backgroundLocation,
        ),
      ),
    );
    if (mounted) await _loadProfile();
  }

  String _formatShiftDuration(ClockInRecord? rec) {
    if (rec == null || !rec.hasClockIn) return '--h --m';
    final isOnLeave = rec.status?.trim().toLowerCase() == 'on_leave';
    if (isOnLeave) return 'On Leave';
    final endTime = rec.clockOutAt ?? DateTime.now();
    final diff = endTime.difference(rec.clockedAt);
    if (diff.isNegative) return '00h 00m';
    final hours = diff.inHours.toString().padLeft(2, '0');
    final minutes = (diff.inMinutes % 60).toString().padLeft(2, '0');
    return '${hours}h ${minutes}m';
  }

  ScrollController _controllerForBottomTab(OmJayStaffNavTab tab) {
    switch (tab) {
      case OmJayStaffNavTab.attendance:
        return _attendanceScrollController;
      case OmJayStaffNavTab.expenses:
        return _expensesScrollController;
      case OmJayStaffNavTab.profile:
        return _profileScrollController;
      case OmJayStaffNavTab.home:
      case OmJayStaffNavTab.none:
        return _scrollController;
    }
  }

  void _selectBottomTab(OmJayStaffNavTab tab) {
    if (tab == OmJayStaffNavTab.none) return;
    if (_activeBottomTab == tab) {
      omJayScrollToTop(_controllerForBottomTab(tab));
      return;
    }
    setState(() {
      _activeBottomTab = tab;
      _visitedBottomTabs.add(tab);
    });
  }

  void _handleChildShellTab(OmJayStaffNavTab tab) {
    Navigator.of(context).popUntil((r) => r.isFirst);
    _selectBottomTab(tab);
  }

  Future<void> _openHistoryScreen(String staffId) async {
    _selectBottomTab(OmJayStaffNavTab.attendance);
  }

  Future<void> _openLeaveScreen(String staffId, String? staffEmail) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => LeaveScreen(
          employeeId: staffId.isNotEmpty ? staffId : null,
          email: staffEmail,
          onSelectShellTab: _handleChildShellTab,
        ),
      ),
    );
  }

  Future<void> _openExpensesScreen(String staffId, String? staffEmail) async {
    _selectBottomTab(OmJayStaffNavTab.expenses);
  }

  Future<void> _openPayslipsScreen(String staffId) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => PayslipScreen(
          employeeId: staffId.isNotEmpty ? staffId : null,
          onSelectShellTab: _handleChildShellTab,
        ),
      ),
    );
  }

  Future<void> _openProfileScreen() async {
    _selectBottomTab(OmJayStaffNavTab.profile);
  }

  @override
  Widget build(BuildContext context) {
    final engineReady = _initError == null && !_retrying;
    final hasEmbeddings = _employee?.embeddingList.isNotEmpty ?? false;
    final canClockIn = engineReady && !_loadingProfile && hasEmbeddings;
    final showDebugTools = widget.debugToolsOverride ?? kDebugMode;
    final hrmsProfile = _hrmsProfile;
    final hrmsUser = hrmsProfile?.user;
    final staffName = hrmsProfile?.displayName ??
        (_employee?.name ?? _auth.currentUser?.displayName ?? 'Employee');
    final staffId = (hrmsUser != null && hrmsUser.id > 0)
        ? hrmsUser.id.toString()
        : (_employee?.uid.isNotEmpty == true
            ? _employee!.uid
            : (_employee?.id.isNotEmpty == true
                ? _employee!.id
                : (_auth.currentUser?.uid ?? '')));
    final staffEmail = (hrmsProfile != null &&
            hrmsProfile.displayEmail.trim().isNotEmpty)
        ? hrmsProfile.displayEmail.trim()
        : (_employee?.email ?? _auth.currentUser?.email);
    final empCode = hrmsProfile?.employeeCode;
    final branch = hrmsProfile?.branchName;
    final department = hrmsProfile?.departmentName;
    final staffTypeLabel = hrmsProfile?.formattedStaffType;
    final staffTypeColor = (hrmsProfile?.isFieldStaff ?? false)
        ? AppColors.bookingStatusSettled
        : AppColors.secoundPrimary;
    final staffTypeIcon = (hrmsProfile?.isFieldStaff ?? false)
        ? Icons.directions_run
        : (hrmsProfile?.isBackofficeStaff ?? false)
            ? Icons.apartment_outlined
            : Icons.badge_outlined;
    final staffSubtitle = [
      if (empCode != null && empCode.isNotEmpty)
        empCode
      else if (staffId.isNotEmpty)
        'ID: $staffId',
      if (branch != null && branch.isNotEmpty) branch,
      if (department != null && department.isNotEmpty) department,
      if (empCode == null && branch == null && department == null)
        if (hrmsUser != null && hrmsUser.id > 0)
          'HRMS #${hrmsUser.id}'
        else
          'Staff',
    ].join('  •  ');

    final int tabIndex = switch (_activeBottomTab) {
      OmJayStaffNavTab.attendance => 1,
      OmJayStaffNavTab.expenses => 2,
      OmJayStaffNavTab.profile => 3,
      OmJayStaffNavTab.home || OmJayStaffNavTab.none => 0,
    };

    final Widget homeTabBody = OmJayStitchFixedBody(
      header: _buildStitchFixedTopBar(context),
      child: OmJayStitchScrollPane(
        controller: _scrollController,
        onRefresh: _loadProfile,
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildStitchDarkHeader(
              context,
              staffName: staffName,
              staffSubtitle: staffSubtitle,
              staffTypeLabel: staffTypeLabel,
              staffTypeColor: staffTypeColor,
              staffTypeIcon: staffTypeIcon,
              canClockIn: canClockIn,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                    if (_initError != null) ...[
                      OmJayBottomAccentCard(
                        accentColor: AppColors.errorColor,
                        child: Column(
                          children: [
                            Text(
                              'Face engine failed to initialize:\n$_initError',
                              style: const TextStyle(color: AppColors.errorColor),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 10),
                            FilledButton(
                              style: omJayPrimaryButtonStyle(),
                              onPressed: _retrying ? null : _retryInit,
                              child: _retrying
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppColors.white,
                                      ),
                                    )
                                  : const Text('Retry Initialization'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (_profileError != null) ...[
                      OmJayBottomAccentCard(
                        accentColor: AppColors.errorColor,
                        child: Column(
                          children: [
                            Text(
                              _profileError!,
                              style: const TextStyle(color: AppColors.errorColor),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 10),
                            FilledButton(
                              style: omJayPrimaryButtonStyle(),
                              onPressed: _loadingProfile ? null : _loadProfile,
                              child: const Text('Retry Loading Profile'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (_locationGateWarning != null) ...[
                      OmJayBottomAccentCard(
                        accentColor: AppColors.errorColor,
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.location_off_outlined,
                                  color: AppColors.errorColor,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    _locationGateWarning!.title,
                                    style: const TextStyle(
                                      color: AppColors.secoundPrimary,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _locationGateWarning!.message,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.darkBlack,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 10),
                            FilledButton.icon(
                              style: omJayPrimaryButtonStyle(),
                              onPressed: _resolveLocationWarning,
                              icon: const Icon(Icons.my_location),
                              label: Text(
                                _locationGateWarning!.primaryActionLabel,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (!_loadingProfile &&
                        _employee != null &&
                        !hasEmbeddings) ...[
                      OmJayBottomAccentCard(
                        accentColor: AppColors.primary,
                        child: Column(
                          children: [
                            const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.face_retouching_natural,
                                  color: AppColors.primary,
                                  size: 20,
                                ),
                                SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    'Face Enrollment Required',
                                    style: TextStyle(
                                      color: AppColors.secoundPrimary,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Capture 3 face angles to enable Face Clock-In & Clock-Out.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppColors.darkBlack,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 10),
                            FilledButton.icon(
                              style: omJayPrimaryButtonStyle(),
                              onPressed: engineReady
                                  ? () => _openRegisterOrEnroll(
                                        existingEmployee: _employee,
                                      )
                                  : null,
                              icon: const Icon(Icons.camera_alt_outlined),
                              label: const Text('Enroll My Face'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    _buildQuickShortcutsStrip(
                      staffId: staffId,
                      staffEmail: staffEmail,
                    ),
                    if (_awards.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      AwardBannerSlider(
                        awards: _awards,
                        height: 160,
                        padding: EdgeInsets.zero,
                      ),
                    ],
                    const SizedBox(height: 16),
                    _buildOperationalSection(
                      title: 'TIME & LEAVE',
                      items: [
                        _StitchListItem(
                          icon: Icons.history,
                          iconBgColor: _stitchNavyTint,
                          iconColor: AppColors.secoundPrimary,
                          title: 'Attendance History',
                          subtitle: _todayAttendance?.hasClockIn == true
                              ? 'Checked in today at ${DateFormat('h:mm a').format(_todayAttendance!.clockedAt)}'
                              : 'View daily check-ins & route map',
                          onTap: () => _openHistoryScreen(staffId),
                        ),
                        _StitchListItem(
                          icon: Icons.calendar_month_outlined,
                          iconBgColor: _stitchDarkSheet,
                          iconColor: AppColors.white,
                          title: 'Leave & Leave History',
                          subtitle: 'Apply leave & track approvals',
                          onTap: () => _openLeaveScreen(staffId, staffEmail),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _buildOperationalSection(
                      title: 'FINANCE & IDENTITY',
                      items: [
                        _StitchListItem(
                          icon: Icons.account_balance_wallet_outlined,
                          iconBgColor: _stitchNavyTint,
                          iconColor: AppColors.secoundPrimary,
                          title: 'Personal Expenses',
                          subtitle: 'Submit & track expense claims',
                          subtitleColor: AppColors.secoundPrimary,
                          subtitleBold: true,
                          onTap: () => _openExpensesScreen(staffId, staffEmail),
                        ),
                        _StitchListItem(
                          icon: Icons.description_outlined,
                          iconBgColor: _stitchDarkSheet,
                          iconColor: AppColors.white,
                          title: 'Payslips',
                          subtitle: 'View & download salary statements',
                          onTap: () => _openPayslipsScreen(staffId),
                        ),
                        _StitchListItem(
                          icon: Icons.face_outlined,
                          iconBgColor: _stitchNavyTint,
                          iconColor: AppColors.secoundPrimary,
                          title: 'My Profile & Face Data',
                          subtitle: hasEmbeddings
                              ? 'Biometric face ID enrolled'
                              : 'Enroll face angles to clock in',
                          subtitleColor: hasEmbeddings
                              ? AppColors.secoundPrimary
                              : AppColors.primary,
                          subtitleBold: true,
                          onTap: _openProfileScreen,
                        ),
                        if (showDebugTools)
                          _StitchListItem(
                            icon: Icons.verified_user_outlined,
                            iconBgColor: _stitchNavyTint,
                            iconColor: AppColors.secoundPrimary,
                            title: 'Test Face Match (Repeated)',
                            subtitle: 'Debug repeated face verification',
                            onTap: canClockIn
                                ? () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => ClockInScreen(
                                          initialEmployee: _employee,
                                          testMatchOnly: true,
                                        ),
                                      ),
                                    )
                                : null,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
    );

    return PopScope(
      canPop: _activeBottomTab == OmJayStaffNavTab.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _activeBottomTab != OmJayStaffNavTab.home) {
          _selectBottomTab(OmJayStaffNavTab.home);
        }
      },
      child: Scaffold(
        key: _scaffoldKey,
        backgroundColor: _stitchSurfaceContainer,
        drawer: _buildDrawer(context, staffName: staffName, staffId: staffId),
        bottomNavigationBar: _buildStitchBottomNav(
          staffId: staffId,
          staffEmail: staffEmail,
        ),
        body: IndexedStack(
          index: tabIndex,
          children: [
            homeTabBody,
            _visitedBottomTabs.contains(OmJayStaffNavTab.attendance)
                ? HistoryScreen(
                    embedded: true,
                    employeeId: staffId.isNotEmpty ? staffId : null,
                    authService: widget.authService,
                    firestoreService: widget.firestoreService,
                    scrollController: _attendanceScrollController,
                    onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
                  )
                : const SizedBox.shrink(),
            _visitedBottomTabs.contains(OmJayStaffNavTab.expenses)
                ? PersonalExpenseScreen(
                    embedded: true,
                    employeeId: staffId.isNotEmpty ? staffId : null,
                    email: staffEmail,
                    authService: widget.authService,
                    expenseService: HrmsExpenseService(
                      apiClient: widget.profileService?.apiClient,
                    ),
                    scrollController: _expensesScrollController,
                    onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
                  )
                : const SizedBox.shrink(),
            _visitedBottomTabs.contains(OmJayStaffNavTab.profile)
                ? EmployeesScreen(
                    embedded: true,
                    initialEmployee: _employee,
                    initialProfile: _hrmsProfile,
                    authService: widget.authService,
                    firestoreService: widget.firestoreService,
                    profileService: widget.profileService,
                    scrollController: _profileScrollController,
                    onProfileUpdated: _loadProfile,
                    onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
                  )
                : const SizedBox.shrink(),
          ],
        ),
      ),
    );
  }

  Widget _buildStitchFixedTopBar(BuildContext context) {
    return OmJayStitchAppBar(
      title: 'Staff Portal',
      subtitle: 'CARGO LOGISTIC PVT. LTD.',
      onTitleTap: () => _scaffoldKey.currentState?.openDrawer(),
      leading: OmJayStitchMenuButton(
        onTap: () => _scaffoldKey.currentState?.openDrawer(),
      ),
      trailing: OmJayStitchHeaderCircleButton(
        icon: Icons.logout,
        tooltip: 'Sign Out',
        onTap: _signOut,
      ),
    );
  }

  Widget _buildStitchDarkHeader(
    BuildContext context, {
    required String staffName,
    required String staffSubtitle,
    required String? staffTypeLabel,
    required Color staffTypeColor,
    required IconData staffTypeIcon,
    required bool canClockIn,
  }) {
    final rec = _todayAttendance;
    final inStr = (rec != null && rec.hasClockIn)
        ? DateFormat('h:mm a').format(rec.clockedAt)
        : '--:--';
    final outStr = rec?.clockOutAt != null
        ? DateFormat('h:mm a').format(rec!.clockOutAt!)
        : null;
    final isOnLeave =
        rec != null && rec.status?.trim().toLowerCase() == 'on_leave';
    final hasClockedIn = rec != null && rec.hasClockIn;
    final statusLabel = rec == null
        ? 'NOT CLOCKED IN'
        : isOnLeave
            ? 'ON LEAVE'
            : (rec.clockOutAt != null ? 'COMPLETED' : 'ON DUTY');
    final statusColor = rec == null
        ? AppColors.primary
        : isOnLeave
            ? AppColors.bookingStatusApproved
            : (rec.clockOutAt != null
                ? AppColors.bookingStatusSettled
                : AppColors.secoundPrimary);
    final durationLabel = _formatShiftDuration(rec);

    return OmJayStitchHeroBand(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
      child: Column(
        children: [
          // Live Shift & Clock-In/Out Hero Card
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_loadingProfile)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: AppColors.secoundPrimary,
                        ),
                      ),
                    ),
                  )
                else ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              staffSubtitle,
                              style: const TextStyle(
                                color: _stitchTextMuted,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              staffName,
                              style: const TextStyle(
                                color: AppColors.extraDarkBlack,
                                fontSize: 17.5,
                                fontWeight: FontWeight.bold,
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
                          color: statusColor,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: AppColors.white,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              statusLabel,
                              style: const TextStyle(
                                color: AppColors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (staffTypeLabel != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: staffTypeColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: staffTypeColor.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            staffTypeIcon,
                            size: 14,
                            color: staffTypeColor,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              staffTypeLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: staffTypeColor,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: _stitchSurfaceContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Shift Duration',
                              style: TextStyle(
                                color: _stitchTextMuted,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              durationLabel,
                              style: const TextStyle(
                                color: AppColors.secoundPrimary,
                                fontSize: 23,
                                fontWeight: FontWeight.bold,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 40,
                        color: _stitchOutlineVariant,
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(left: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Clocked In',
                                style: TextStyle(
                                  color: _stitchTextMuted,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                inStr,
                                style: const TextStyle(
                                  color: AppColors.extraDarkBlack,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.bold,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                              Text(
                                outStr != null
                                    ? 'Out: $outStr'
                                    : (hasClockedIn
                                        ? 'Face Verified'
                                        : 'Ready to clock in'),
                                style: TextStyle(
                                  color: outStr != null
                                      ? AppColors.errorColor
                                      : AppColors.secoundPrimary,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_hrmsProfile?.staffType != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        _hrmsProfile!.isFieldStaff
                            ? Icons.directions_run
                            : Icons.apartment_outlined,
                        size: 15,
                        color: AppColors.secoundPrimary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _hrmsProfile!.isFieldStaff
                              ? 'Field Staff • Clock-in & out allowed from any location'
                              : (_hrmsProfile!.hasOfficeCoordinates
                                  ? 'Backoffice • ${_hrmsProfile!.allowedRadiusMeters.round()} m office radius required'
                                  : 'Backoffice Staff'),
                          style: const TextStyle(
                            color: AppColors.dullBlackColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (rec != null &&
                    ((rec.totalDistanceKm != null && rec.totalDistanceKm! > 0) ||
                        (_trackingStatus?.isTracking == true))) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _stitchSurfaceContainer,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _stitchOutlineVariant),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.route,
                          size: 16,
                          color: AppColors.secoundPrimary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (rec.totalDistanceKm != null &&
                                  rec.totalDistanceKm! > 0)
                                Text(
                                  'Distance Covered: ${rec.formattedDistanceKm}',
                                  style: const TextStyle(
                                    color: AppColors.secoundPrimary,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              if (_trackingStatus?.isTracking == true)
                                Text(
                                  _trackingStatus?.lastSentAt != null
                                      ? 'Background GPS Active • Last sync ${DateFormat('h:mm a').format(_trackingStatus!.lastSentAt!)}'
                                      : 'Background GPS Active (every 200m / 30 min)',
                                  style: const TextStyle(
                                    color: AppColors.bookingStatusSettled,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 11.5,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (_trackingStatus?.isTracking == true)
                          TextButton(
                            onPressed:
                                _syncingLocationNow ? null : _syncLocationNow,
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                            ),
                            child: Text(
                              _syncingLocationNow ? 'Syncing…' : 'Sync GPS',
                              style: const TextStyle(
                                color: AppColors.secoundPrimary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Opacity(
                        opacity: canClockIn ? 1.0 : 0.55,
                        child: SizedBox(
                          height: 44,
                          child: OutlinedButton.icon(
                            onPressed: canClockIn
                                ? () => _openClockAction(
                                      AttendanceAction.clockIn,
                                    )
                                : null,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.secoundPrimary,
                              backgroundColor: AppColors.white,
                              side: const BorderSide(
                                color: AppColors.secoundPrimary,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            icon: Icon(
                              hasClockedIn
                                  ? Icons.check_circle_outline
                                  : Icons.login,
                              size: 18,
                            ),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                hasClockedIn ? 'Clock In Done' : 'Clock In',
                                maxLines: 1,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Opacity(
                        opacity: canClockIn ? 1.0 : 0.55,
                        child: SizedBox(
                          height: 44,
                          child: FilledButton.icon(
                            onPressed: canClockIn
                                ? () => _openClockAction(
                                      AttendanceAction.clockOut,
                                    )
                                : null,
                            style: FilledButton.styleFrom(
                              backgroundColor: _stitchDarkSheet,
                              foregroundColor: AppColors.white,
                              disabledBackgroundColor: _stitchDarkSheet,
                              disabledForegroundColor: AppColors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            icon: const Icon(Icons.logout, size: 18),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'Clock Out',
                                maxLines: 1,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickShortcutsStrip({
    required String staffId,
    required String? staffEmail,
  }) {
    return Row(
      children: [
        Expanded(
          child: _buildShortcutTile(
            icon: Icons.history,
            label: 'Attendance',
            circleColor: AppColors.secoundPrimary,
            onTap: () => _openHistoryScreen(staffId),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildShortcutTile(
            icon: Icons.event_note_outlined,
            label: 'Apply Leave',
            circleColor: _stitchDarkSheet,
            onTap: () => _openLeaveScreen(staffId, staffEmail),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildShortcutTile(
            icon: Icons.receipt_long_outlined,
            label: 'Expenses',
            circleColor: AppColors.secoundPrimary,
            onTap: () => _openExpensesScreen(staffId, staffEmail),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildShortcutTile(
            icon: Icons.payments_outlined,
            label: 'Pay Slip',
            circleColor: _stitchDarkSheet,
            onTap: () => _openPayslipsScreen(staffId),
          ),
        ),
      ],
    );
  }

  Widget _buildShortcutTile({
    required IconData icon,
    required String label,
    required Color circleColor,
    required VoidCallback? onTap,
  }) {
    return Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _stitchOutlineVariant),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: circleColor,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(icon, color: AppColors.white, size: 20),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.extraDarkBlack,
                    fontSize: 11.5,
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

  Widget _buildOperationalSection({
    required String title,
    required List<_StitchListItem> items,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            title,
            style: const TextStyle(
              color: AppColors.extraDarkBlack,
              fontSize: 13.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _stitchOutlineVariant),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0)
                  const Divider(
                    height: 1,
                    thickness: 1,
                    color: _stitchOutlineVariant,
                  ),
                _buildOperationalRow(items[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOperationalRow(_StitchListItem item) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: item.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: item.iconBgColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Icon(item.icon, color: item.iconColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: const TextStyle(
                        color: AppColors.extraDarkBlack,
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.subtitle,
                      style: TextStyle(
                        color: item.subtitleColor ?? _stitchTextMuted,
                        fontSize: 12,
                        fontWeight: item.subtitleBold
                            ? FontWeight.bold
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right,
                size: 20,
                color: _stitchTextMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStitchBottomNav({
    required String staffId,
    required String? staffEmail,
  }) {
    return OmJayStitchBottomNav(
      activeTab: _activeBottomTab,
      onHomeTap: () => _selectBottomTab(OmJayStaffNavTab.home),
      onAttendanceTap: () => _selectBottomTab(OmJayStaffNavTab.attendance),
      onExpensesTap: () => _selectBottomTab(OmJayStaffNavTab.expenses),
      onProfileTap: () => _selectBottomTab(OmJayStaffNavTab.profile),
    );
  }

  // ==================== OLD STAFF DASHBOARD UI (COMMENTED) ====================
  // @override
  // Widget build(BuildContext context) {
  //   final engineReady = _initError == null && !_retrying;
  //   final hasEmbeddings = _employee?.embeddingList.isNotEmpty ?? false;
  //   final canClockIn = engineReady && !_loadingProfile && hasEmbeddings;
  //   final showDebugTools = widget.debugToolsOverride ?? kDebugMode;
  //   final hrmsProfile = _hrmsProfile;
  //   final hrmsUser = hrmsProfile?.user;
  //   final staffName = hrmsProfile?.displayName ??
  //       (_employee?.name ?? _auth.currentUser?.displayName ?? 'Employee');
  //   final staffId = (hrmsUser != null && hrmsUser.id > 0)
  //       ? hrmsUser.id.toString()
  //       : (_employee?.uid.isNotEmpty == true
  //           ? _employee!.uid
  //           : (_employee?.id.isNotEmpty == true
  //               ? _employee!.id
  //               : (_auth.currentUser?.uid ?? '')));
  //   final staffEmail = (hrmsProfile != null &&
  //           hrmsProfile.displayEmail.trim().isNotEmpty)
  //       ? hrmsProfile.displayEmail.trim()
  //       : (_employee?.email ?? _auth.currentUser?.email);
  //   final empCode = hrmsProfile?.employeeCode;
  //   final branch = hrmsProfile?.branchName;
  //   final department = hrmsProfile?.departmentName;
  //   final staffTypeLabel = hrmsProfile?.formattedStaffType;
  //   final staffTypeColor = (hrmsProfile?.isFieldStaff ?? false)
  //       ? AppColors.bookingStatusSettled
  //       : AppColors.secoundPrimary;
  //   final staffTypeIcon = (hrmsProfile?.isFieldStaff ?? false)
  //       ? Icons.directions_run
  //       : (hrmsProfile?.isBackofficeStaff ?? false)
  //           ? Icons.apartment_outlined
  //           : Icons.badge_outlined;
  //   final staffSubtitle = [
  //     if (empCode != null && empCode.isNotEmpty)
  //       empCode
  //     else if (staffId.isNotEmpty)
  //       'ID: $staffId',
  //     if (branch != null && branch.isNotEmpty) branch,
  //     if (department != null && department.isNotEmpty) department,
  //     if (empCode == null && branch == null && department == null)
  //       if (hrmsUser != null && hrmsUser.id > 0)
  //         'HRMS #${hrmsUser.id}'
  //       else
  //         'Staff',
  //   ].join('  •  ');
  //
  //   return Scaffold(
  //     key: _scaffoldKey,
  //     backgroundColor: AppColors.allScreenBGColor,
  //     drawer: _buildDrawer(context, staffName: staffName, staffId: staffId),
  //     appBar: AppBar(
  //       backgroundColor: AppColors.allScreenBGColor,
  //       surfaceTintColor: Colors.transparent,
  //       elevation: 0,
  //       automaticallyImplyLeading: false,
  //       centerTitle: true,
  //       leadingWidth: 56,
  //       leading: Center(
  //         child: OmJayIconBox(
  //           onTap: () => _scaffoldKey.currentState?.openDrawer(),
  //           assetIcon: AppAssets.icDrawer,
  //           fallbackIcon: Icons.menu,
  //           tooltip: 'Menu',
  //           margin: const EdgeInsets.only(left: 10),
  //         ),
  //       ),
  //       title: const FittedBox(
  //         fit: BoxFit.scaleDown,
  //         child: Text(
  //           'Staff Dashboard',
  //           maxLines: 1,
  //           style: TextStyle(
  //             color: AppColors.bookingStatusCompleted,
  //             fontSize: 21,
  //             fontWeight: FontWeight.bold,
  //           ),
  //         ),
  //       ),
  //       actions: [
  //         OmJayIconBox(
  //           onTap: _loadingProfile ? null : _loadProfile,
  //           fallbackIcon: Icons.refresh,
  //           iconColor: AppColors.secoundPrimary,
  //           tooltip: 'Refresh Profile',
  //           margin: const EdgeInsets.only(right: 6),
  //         ),
  //         OmJayIconBox(
  //           onTap: _signOut,
  //           fallbackIcon: Icons.logout,
  //           iconColor: AppColors.primary,
  //           tooltip: 'Sign Out',
  //           margin: const EdgeInsets.only(right: 10),
  //         ),
  //       ],
  //     ),
  //     body: SafeArea(
  //       child: RefreshIndicator(
  //         color: AppColors.primary,
  //         onRefresh: _loadProfile,
  //         child: SingleChildScrollView(
  //           physics: const AlwaysScrollableScrollPhysics(),
  //           padding: const EdgeInsets.fromLTRB(14, 10, 14, 20),
  //           child: Column(
  //             crossAxisAlignment: CrossAxisAlignment.center,
  //             children: [
  //               if (_loadingProfile)
  //                 const Padding(
  //                   padding: EdgeInsets.symmetric(vertical: 8),
  //                   child: SizedBox(
  //                     width: 24,
  //                     height: 24,
  //                     child: CircularProgressIndicator(
  //                       strokeWidth: 2.5,
  //                       color: AppColors.primary,
  //                     ),
  //                   ),
  //                 )
  //               else ...[
  //                 Text(
  //                   staffName,
  //                   textAlign: TextAlign.center,
  //                   style: const TextStyle(
  //                     color: AppColors.bookingStatusCompleted,
  //                     fontSize: 21,
  //                     fontWeight: FontWeight.bold,
  //                   ),
  //                 ),
  //                 const SizedBox(height: 2),
  //                 Text(
  //                   staffSubtitle,
  //                   textAlign: TextAlign.center,
  //                   style: const TextStyle(
  //                     color: AppColors.primary,
  //                     fontSize: 14,
  //                     fontWeight: FontWeight.w600,
  //                   ),
  //                 ),
  //                 if (staffTypeLabel != null) ...[
  //                   const SizedBox(height: 8),
  //                   Container(
  //                     padding: const EdgeInsets.symmetric(
  //                       horizontal: 12,
  //                       vertical: 5,
  //                     ),
  //                     decoration: BoxDecoration(
  //                       color: staffTypeColor.withValues(alpha: 0.1),
  //                       borderRadius: BorderRadius.circular(20),
  //                       border: Border.all(
  //                         color: staffTypeColor.withValues(alpha: 0.35),
  //                       ),
  //                     ),
  //                     child: Row(
  //                       mainAxisSize: MainAxisSize.min,
  //                       children: [
  //                         Icon(
  //                           staffTypeIcon,
  //                           size: 15,
  //                           color: staffTypeColor,
  //                         ),
  //                         const SizedBox(width: 6),
  //                         Text(
  //                           staffTypeLabel,
  //                           style: TextStyle(
  //                             color: staffTypeColor,
  //                             fontSize: 12.5,
  //                             fontWeight: FontWeight.bold,
  //                           ),
  //                         ),
  //                       ],
  //                     ),
  //                   ),
  //                 ],
  //               ],
  //               if (_initError != null) ...[
  //                 const SizedBox(height: 14),
  //                 OmJayBottomAccentCard(
  //                   accentColor: AppColors.errorColor,
  //                   child: Column(
  //                     children: [
  //                       Text(
  //                         'Face engine failed to initialize:\n$_initError',
  //                         style: const TextStyle(color: AppColors.errorColor),
  //                         textAlign: TextAlign.center,
  //                       ),
  //                       const SizedBox(height: 10),
  //                       FilledButton(
  //                         style: omJayPrimaryButtonStyle(),
  //                         onPressed: _retrying ? null : _retryInit,
  //                         child: _retrying
  //                             ? const SizedBox(
  //                                 width: 18,
  //                                 height: 18,
  //                                 child: CircularProgressIndicator(
  //                                   strokeWidth: 2,
  //                                   color: AppColors.white,
  //                                 ),
  //                               )
  //                             : const Text('Retry Initialization'),
  //                       ),
  //                     ],
  //                   ),
  //                 ),
  //               ],
  //               if (_profileError != null) ...[
  //                 const SizedBox(height: 14),
  //                 OmJayBottomAccentCard(
  //                   accentColor: AppColors.errorColor,
  //                   child: Column(
  //                     children: [
  //                       Text(
  //                         _profileError!,
  //                         style: const TextStyle(color: AppColors.errorColor),
  //                         textAlign: TextAlign.center,
  //                       ),
  //                       const SizedBox(height: 10),
  //                       FilledButton(
  //                         style: omJayPrimaryButtonStyle(),
  //                         onPressed: _loadingProfile ? null : _loadProfile,
  //                         child: const Text('Retry Loading Profile'),
  //                       ),
  //                     ],
  //                   ),
  //                 ),
  //               ],
  //               if (_locationGateWarning != null) ...[
  //                 const SizedBox(height: 14),
  //                 OmJayBottomAccentCard(
  //                   accentColor: AppColors.errorColor,
  //                   child: Column(
  //                     children: [
  //                       Row(
  //                         mainAxisAlignment: MainAxisAlignment.center,
  //                         children: [
  //                           const Icon(
  //                             Icons.location_off_outlined,
  //                             color: AppColors.errorColor,
  //                             size: 20,
  //                           ),
  //                           const SizedBox(width: 8),
  //                           Flexible(
  //                             child: Text(
  //                               _locationGateWarning!.title,
  //                               style: const TextStyle(
  //                                 color: AppColors.secoundPrimary,
  //                                 fontWeight: FontWeight.bold,
  //                                 fontSize: 15,
  //                               ),
  //                             ),
  //                           ),
  //                         ],
  //                       ),
  //                       const SizedBox(height: 6),
  //                       Text(
  //                         _locationGateWarning!.message,
  //                         textAlign: TextAlign.center,
  //                         style: const TextStyle(
  //                           color: AppColors.darkBlack,
  //                           fontSize: 13,
  //                         ),
  //                       ),
  //                       const SizedBox(height: 10),
  //                       FilledButton.icon(
  //                         style: omJayPrimaryButtonStyle(),
  //                         onPressed: _resolveLocationWarning,
  //                         icon: const Icon(Icons.my_location),
  //                         label: Text(_locationGateWarning!.primaryActionLabel),
  //                       ),
  //                     ],
  //                   ),
  //                 ),
  //               ],
  //               if (!_loadingProfile &&
  //                   _employee != null &&
  //                   !hasEmbeddings) ...[
  //                 const SizedBox(height: 14),
  //                 OmJayBottomAccentCard(
  //                   accentColor: AppColors.primary,
  //                   child: Column(
  //                     children: [
  //                       const Row(
  //                         mainAxisAlignment: MainAxisAlignment.center,
  //                         children: [
  //                           Icon(
  //                             Icons.face_retouching_natural,
  //                             color: AppColors.primary,
  //                             size: 20,
  //                           ),
  //                           SizedBox(width: 8),
  //                           Flexible(
  //                             child: Text(
  //                               'Face Enrollment Required',
  //                               style: TextStyle(
  //                                 color: AppColors.secoundPrimary,
  //                                 fontWeight: FontWeight.bold,
  //                                 fontSize: 15,
  //                               ),
  //                             ),
  //                           ),
  //                         ],
  //                       ),
  //                       const SizedBox(height: 6),
  //                       const Text(
  //                         'Capture 3 face angles to enable Face Clock-In & Clock-Out.',
  //                         textAlign: TextAlign.center,
  //                         style: TextStyle(
  //                           color: AppColors.darkBlack,
  //                           fontSize: 13,
  //                         ),
  //                       ),
  //                       const SizedBox(height: 10),
  //                       FilledButton.icon(
  //                         style: omJayPrimaryButtonStyle(),
  //                         onPressed: engineReady
  //                             ? () => _openRegisterOrEnroll(
  //                                   existingEmployee: _employee,
  //                                 )
  //                             : null,
  //                         icon: const Icon(Icons.camera_alt_outlined),
  //                         label: const Text('Enroll My Face'),
  //                       ),
  //                     ],
  //                   ),
  //                 ),
  //               ],
  //               if (_awards.isNotEmpty) ...[
  //                 const SizedBox(height: 14),
  //                 AwardBannerSlider(
  //                   awards: _awards,
  //                   padding: EdgeInsets.zero,
  //                 ),
  //               ],
  //               const SizedBox(height: 16),
  //               Container(
  //                 width: double.infinity,
  //                 padding: const EdgeInsets.all(14),
  //                 decoration: BoxDecoration(
  //                   color: Colors.grey.shade200,
  //                   borderRadius: BorderRadius.circular(16),
  //                 ),
  //                 child: Column(
  //                   children: [
  //                     GridView.count(
  //                       crossAxisCount: 2,
  //                       mainAxisSpacing: 12,
  //                       crossAxisSpacing: 12,
  //                       childAspectRatio: 1.28,
  //                       shrinkWrap: true,
  //                       physics: const NeverScrollableScrollPhysics(),
  //                       children: [
  //                         OmJayActionTile(
  //                           title: 'Clock In',
  //                           icon: Icons.login,
  //                           accentColor: AppColors.bookingStatusSettled,
  //                           iconColor: AppColors.bookingStatusSettled,
  //                           badgeText:
  //                               _todayAttendance?.hasClockIn == true
  //                                   ? 'DONE'
  //                                   : null,
  //                           onTap: canClockIn
  //                               ? () => _openClockAction(
  //                                     AttendanceAction.clockIn,
  //                                   )
  //                               : null,
  //                         ),
  //                         OmJayActionTile(
  //                           title: 'Clock Out',
  //                           icon: Icons.logout_rounded,
  //                           accentColor: AppColors.errorColor,
  //                           iconColor: AppColors.errorColor,
  //                           badgeText: _todayAttendance?.clockOutAt != null
  //                               ? 'DONE'
  //                               : null,
  //                           onTap: canClockIn
  //                               ? () => _openClockAction(
  //                                     AttendanceAction.clockOut,
  //                                   )
  //                               : null,
  //                         ),
  //                         OmJayActionTile(
  //                           title: 'Attendance History',
  //                           icon: Icons.history,
  //                           accentColor: AppColors.secoundPrimary,
  //                           iconColor: AppColors.secoundPrimary,
  //                           onTap: () => Navigator.push(
  //                             context,
  //                             MaterialPageRoute(
  //                               builder: (_) => HistoryScreen(
  //                                 employeeId: staffId.isNotEmpty ? staffId : null,
  //                               ),
  //                             ),
  //                           ),
  //                         ),
  //                         OmJayActionTile(
  //                           title: 'Leave & Leave History',
  //                           icon: Icons.event_note_outlined,
  //                           accentColor: AppColors.errorColor,
  //                           iconColor: AppColors.errorColor,
  //                           onTap: () => Navigator.push(
  //                             context,
  //                             MaterialPageRoute(
  //                               builder: (_) => LeaveScreen(
  //                                 employeeId: staffId.isNotEmpty ? staffId : null,
  //                                 email: staffEmail,
  //                               ),
  //                             ),
  //                           ),
  //                         ),
  //                         OmJayActionTile(
  //                           title: 'Personal Expenses',
  //                           icon: Icons.receipt_long_outlined,
  //                           accentColor: AppColors.secoundPrimary,
  //                           iconColor: AppColors.secoundPrimary,
  //                           onTap: () => Navigator.push(
  //                             context,
  //                             MaterialPageRoute(
  //                               builder: (_) => PersonalExpenseScreen(
  //                                 employeeId: staffId.isNotEmpty ? staffId : null,
  //                                 email: staffEmail,
  //                               ),
  //                             ),
  //                           ),
  //                         ),
  //                         OmJayActionTile(
  //                           title: 'Payslips',
  //                           icon: Icons.payments_outlined,
  //                           accentColor: AppColors.bookingStatusSettled,
  //                           iconColor: AppColors.bookingStatusSettled,
  //                           onTap: () => Navigator.push(
  //                             context,
  //                             MaterialPageRoute(
  //                               builder: (_) => PayslipScreen(
  //                                 employeeId: staffId.isNotEmpty ? staffId : null,
  //                               ),
  //                             ),
  //                           ),
  //                         ),
  //                         if (showDebugTools) ...[
  //                           OmJayActionTile(
  //                             title: 'Test Face Match (Repeated)',
  //                             icon: Icons.verified_user_outlined,
  //                             accentColor: AppColors.bookingStatusTentative,
  //                             iconColor: AppColors.secoundPrimary,
  //                             onTap: canClockIn
  //                                 ? () => Navigator.push(
  //                                       context,
  //                                       MaterialPageRoute(
  //                                         builder: (_) => ClockInScreen(
  //                                           initialEmployee: _employee,
  //                                           testMatchOnly: true,
  //                                         ),
  //                                       ),
  //                                     )
  //                                 : null,
  //                           ),
  //                           OmJayActionTile(
  //                             title: 'My Profile & Face Data',
  //                             icon: Icons.account_circle_outlined,
  //                             accentColor: AppColors.secoundPrimary,
  //                             iconColor: AppColors.secoundPrimary,
  //                             onTap: () async {
  //                               await Navigator.push(
  //                                 context,
  //                                 MaterialPageRoute(
  //                                   builder: (_) => EmployeesScreen(
  //                                     initialEmployee: _employee,
  //                                     initialProfile: _hrmsProfile,
  //                                   ),
  //                                 ),
  //                               );
  //                               if (mounted) await _loadProfile();
  //                             },
  //                           ),
  //                         ],
  //                       ],
  //                     ),
  //                     const SizedBox(height: 14),
  //                     _buildTodayStatusBanner(),
  //                     if (!showDebugTools) ...[
  //                       const SizedBox(height: 10),
  //                       _buildLinkCard(
  //                         icon: Icons.account_circle_outlined,
  //                         title: 'My Profile & Face Data',
  //                         onTap: () async {
  //                           await Navigator.push(
  //                             context,
  //                             MaterialPageRoute(
  //                               builder: (_) => EmployeesScreen(
  //                                 initialEmployee: _employee,
  //                                 initialProfile: _hrmsProfile,
  //                               ),
  //                             ),
  //                           );
  //                           if (mounted) await _loadProfile();
  //                         },
  //                       ),
  //                     ],
  //                     if (!hasEmbeddings) ...[
  //                       const SizedBox(height: 10),
  //                       _buildLinkCard(
  //                         icon: Icons.face_retouching_natural,
  //                         title: 'Enroll My Face Data',
  //                         onTap: engineReady
  //                             ? () => _openRegisterOrEnroll(
  //                                   existingEmployee: _employee,
  //                                 )
  //                             : null,
  //                       ),
  //                     ],
  //                   ],
  //                 ),
  //               ),
  //               const SizedBox(height: 14),
  //               Image.asset(
  //                 'assets/images/IMG_20251103_101032.png',
  //                 height: 44,
  //                 fit: BoxFit.contain,
  //                 errorBuilder: (_, __, ___) => const SizedBox.shrink(),
  //               ),
  //             ],
  //           ),
  //         ),
  //       ),
  //     ),
  //   );
  // }
  //
  // Widget _buildLinkCard({
  //   required IconData icon,
  //   required String title,
  //   required VoidCallback? onTap,
  // }) {
  //   return GestureDetector(
  //     onTap: onTap,
  //     child: OmJayBottomAccentCard(
  //       accentColor: AppColors.secoundPrimary,
  //       padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
  //       child: Row(
  //         children: [
  //           Container(
  //             padding: const EdgeInsets.all(8),
  //             decoration: BoxDecoration(
  //               color: AppColors.secoundPrimary.withValues(alpha: 0.1),
  //               borderRadius: BorderRadius.circular(10),
  //             ),
  //             child: Icon(icon, color: AppColors.secoundPrimary),
  //           ),
  //           const SizedBox(width: 12),
  //           Expanded(
  //             child: Text(
  //               title,
  //               style: const TextStyle(
  //                 fontWeight: FontWeight.bold,
  //                 color: AppColors.secoundPrimary,
  //                 fontSize: 15,
  //               ),
  //             ),
  //           ),
  //           const Icon(
  //             Icons.arrow_forward_ios,
  //             size: 16,
  //             color: AppColors.primary,
  //           ),
  //         ],
  //       ),
  //     ),
  //   );
  // }
  //
  // Widget _buildTodayStatusBanner() {
  //   final rec = _todayAttendance;
  //   final inStr = (rec != null && rec.hasClockIn)
  //       ? DateFormat('h:mm a').format(rec.clockedAt)
  //       : '--:--';
  //   final outStr = rec?.clockOutAt != null
  //       ? DateFormat('h:mm a').format(rec!.clockOutAt!)
  //       : '--:--';
  //   final isOnLeave =
  //       rec != null && rec.status?.trim().toLowerCase() == 'on_leave';
  //   final statusLabel = rec == null
  //       ? 'NOT CLOCKED IN'
  //       : isOnLeave
  //           ? 'ON LEAVE'
  //           : (rec.clockOutAt != null ? 'COMPLETED' : 'ON DUTY');
  //   final statusColor = rec == null
  //       ? AppColors.primary
  //       : isOnLeave
  //           ? AppColors.bookingStatusApproved
  //           : (rec.clockOutAt != null
  //               ? AppColors.bookingStatusSettled
  //               : AppColors.secoundPrimary);
  //
  //   return OmJayBottomAccentCard(
  //     accentColor: statusColor,
  //     child: Column(
  //       crossAxisAlignment: CrossAxisAlignment.start,
  //       children: [
  //         Row(
  //           children: [
  //             const Expanded(
  //               child: Text(
  //                 "Today's Attendance",
  //                 maxLines: 1,
  //                 overflow: TextOverflow.ellipsis,
  //                 style: TextStyle(
  //                   fontWeight: FontWeight.bold,
  //                   color: AppColors.secoundPrimary,
  //                   fontSize: 15,
  //                 ),
  //               ),
  //             ),
  //             const SizedBox(width: 8),
  //             Container(
  //               padding:
  //                   const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
  //               decoration: BoxDecoration(
  //                 color: statusColor.withValues(alpha: 0.12),
  //                 borderRadius: BorderRadius.circular(12),
  //               ),
  //               child: Text(
  //                 statusLabel,
  //                 style: TextStyle(
  //                   color: statusColor,
  //                   fontWeight: FontWeight.bold,
  //                   fontSize: 11,
  //                 ),
  //               ),
  //             ),
  //           ],
  //         ),
  //         const SizedBox(height: 10),
  //         Row(
  //           children: [
  //             Expanded(
  //               child: Column(
  //                 crossAxisAlignment: CrossAxisAlignment.start,
  //                 children: [
  //                   const Text(
  //                     'Check In',
  //                     style: TextStyle(
  //                       color: AppColors.dullBlackColor,
  //                       fontSize: 12,
  //                     ),
  //                   ),
  //                   const SizedBox(height: 2),
  //                   Text(
  //                     inStr,
  //                     style: const TextStyle(
  //                       color: AppColors.bookingStatusSettled,
  //                       fontSize: 18,
  //                       fontWeight: FontWeight.bold,
  //                     ),
  //                   ),
  //                 ],
  //               ),
  //             ),
  //             Container(width: 1, height: 32, color: Colors.grey.shade300),
  //             Expanded(
  //               child: Padding(
  //                 padding: const EdgeInsets.only(left: 14),
  //                 child: Column(
  //                   crossAxisAlignment: CrossAxisAlignment.start,
  //                   children: [
  //                     const Text(
  //                       'Check Out',
  //                       style: TextStyle(
  //                         color: AppColors.dullBlackColor,
  //                         fontSize: 12,
  //                       ),
  //                     ),
  //                     const SizedBox(height: 2),
  //                     Text(
  //                       outStr,
  //                       style: const TextStyle(
  //                         color: AppColors.errorColor,
  //                         fontSize: 18,
  //                         fontWeight: FontWeight.bold,
  //                       ),
  //                     ),
  //                   ],
  //                 ),
  //               ),
  //             ),
  //           ],
  //         ),
  //         if (_hrmsProfile?.staffType != null) ...[
  //           const SizedBox(height: 10),
  //           Row(
  //             children: [
  //               Icon(
  //                 _hrmsProfile!.isFieldStaff
  //                     ? Icons.directions_run
  //                     : Icons.apartment_outlined,
  //                 size: 15,
  //                 color: AppColors.secoundPrimary,
  //               ),
  //               const SizedBox(width: 6),
  //               Expanded(
  //                 child: Text(
  //                   _hrmsProfile!.isFieldStaff
  //                       ? 'Field Staff • Clock-in & out allowed from any location'
  //                       : (_hrmsProfile!.hasOfficeCoordinates
  //                           ? 'Backoffice • ${_hrmsProfile!.allowedRadiusMeters.round()} m office radius required'
  //                           : 'Backoffice Staff'),
  //                   style: const TextStyle(
  //                     color: AppColors.dullBlackColor,
  //                     fontSize: 12,
  //                     fontWeight: FontWeight.w600,
  //                   ),
  //                 ),
  //               ),
  //             ],
  //           ),
  //         ],
  //         if (rec != null &&
  //             ((rec.totalDistanceKm != null && rec.totalDistanceKm! > 0) ||
  //                 (_trackingStatus?.isTracking == true))) ...[
  //           const SizedBox(height: 10),
  //           Container(
  //             width: double.infinity,
  //             padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
  //             decoration: BoxDecoration(
  //               color: AppColors.windowColor,
  //               borderRadius: BorderRadius.circular(10),
  //               border: Border.all(color: Colors.grey.shade300),
  //             ),
  //             child: Row(
  //               children: [
  //                 const Icon(
  //                   Icons.route,
  //                   size: 16,
  //                   color: AppColors.secoundPrimary,
  //                 ),
  //                 const SizedBox(width: 6),
  //                 Expanded(
  //                   child: Column(
  //                     crossAxisAlignment: CrossAxisAlignment.start,
  //                     children: [
  //                       if (rec.totalDistanceKm != null &&
  //                           rec.totalDistanceKm! > 0)
  //                         Text(
  //                           'Distance Covered: ${rec.formattedDistanceKm}',
  //                           style: const TextStyle(
  //                             color: AppColors.secoundPrimary,
  //                             fontWeight: FontWeight.bold,
  //                             fontSize: 12.5,
  //                           ),
  //                         ),
  //                       if (_trackingStatus?.isTracking == true)
  //                         Text(
  //                           _trackingStatus?.lastSentAt != null
  //                               ? 'Background GPS Active • Last sync ${DateFormat('h:mm a').format(_trackingStatus!.lastSentAt!)}'
  //                               : 'Background GPS Active (every 200m / 30 min)',
  //                           style: const TextStyle(
  //                             color: AppColors.bookingStatusSettled,
  //                             fontWeight: FontWeight.w600,
  //                             fontSize: 11.5,
  //                           ),
  //                         ),
  //                     ],
  //                   ),
  //                 ),
  //                 if (_trackingStatus?.isTracking == true)
  //                   TextButton(
  //                     onPressed: _syncingLocationNow ? null : _syncLocationNow,
  //                     style: TextButton.styleFrom(
  //                       visualDensity: VisualDensity.compact,
  //                       padding: const EdgeInsets.symmetric(
  //                         horizontal: 8,
  //                         vertical: 4,
  //                       ),
  //                     ),
  //                     child: Text(
  //                       _syncingLocationNow ? 'Syncing…' : 'Sync GPS',
  //                       style: const TextStyle(
  //                         color: AppColors.secoundPrimary,
  //                         fontSize: 11.5,
  //                         fontWeight: FontWeight.bold,
  //                       ),
  //                     ),
  //                   ),
  //               ],
  //             ),
  //           ),
  //         ],
  //       ],
  //     ),
  //   );
  // }
  // =========================================================================

  Widget _buildDrawer(
    BuildContext context, {
    required String staffName,
    required String staffId,
  }) {
    final user = _auth.currentUser;
    final email = _hrmsProfile?.displayEmail ?? _employee?.email ?? user?.email ?? '';

    return OmJayStaffDrawer(
      activeTab: _activeBottomTab,
      authService: _auth,
      hrmsProfile: _hrmsProfile,
      employee: _employee,
      staffName: staffName,
      staffId: staffId,
      email: email,
      onAttendanceTap: () => _selectBottomTab(OmJayStaffNavTab.attendance),
      onLeaveTap: () {
        Navigator.push<void>(
          context,
          MaterialPageRoute(
            builder: (_) => LeaveScreen(
              employeeId: staffId.isNotEmpty
                  ? staffId
                  : (_employee?.id ?? user?.uid),
              email: email.isNotEmpty
                  ? email
                  : (_employee?.email ?? user?.email),
              onSelectShellTab: _handleChildShellTab,
            ),
          ),
        );
      },
      onExpensesTap: () => _selectBottomTab(OmJayStaffNavTab.expenses),
      onPayslipsTap: () {
        Navigator.push<void>(
          context,
          MaterialPageRoute(
            builder: (_) => PayslipScreen(
              employeeId: staffId.isNotEmpty
                  ? staffId
                  : (_employee?.id ?? user?.uid),
              onSelectShellTab: _handleChildShellTab,
            ),
          ),
        );
      },
      onProfileTap: () => _selectBottomTab(OmJayStaffNavTab.profile),
      onLogoutTap: _signOut,
    );
  }
}

class _StitchListItem {
  final IconData icon;
  final Color iconBgColor;
  final Color iconColor;
  final String title;
  final String subtitle;
  final Color? subtitleColor;
  final bool subtitleBold;
  final VoidCallback? onTap;

  const _StitchListItem({
    required this.icon,
    required this.iconBgColor,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    this.subtitleColor,
    this.subtitleBold = false,
    this.onTap,
  });
}
