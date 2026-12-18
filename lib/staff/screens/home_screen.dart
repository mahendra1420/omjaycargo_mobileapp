import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:omjaycargo/assets/app_assets.dart';
import 'package:omjaycargo/assets/app_colors.dart';

import '../../screen/login.dart' as app_login;
import '../models/clock_in_record.dart';
import '../models/employee.dart';
import '../services/auth_service.dart';
import '../services/face_match_service.dart';
import '../services/firestore_service.dart';
import '../widgets/staff_ui.dart';
import 'clock_in_screen.dart';
import 'employees_screen.dart';
import 'history_screen.dart';
import 'leave_screen.dart';
import 'register_screen.dart';

class HomeScreen extends StatefulWidget {
  final String? initialError;
  final AuthService? authService;
  final FirestoreService? firestoreService;
  final Employee? initialEmployee;
  final bool? debugToolsOverride;

  const HomeScreen({
    super.key,
    this.initialError,
    this.authService,
    this.firestoreService,
    this.initialEmployee,
    this.debugToolsOverride,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  late final AuthService _auth;
  late final FirestoreService _firestore;

  String? _initError;
  String? _profileError;
  bool _retrying = false;
  bool _loadingProfile = false;
  Employee? _employee;
  ClockInRecord? _todayAttendance;

  @override
  void initState() {
    super.initState();
    _initError = widget.initialError;
    _auth = widget.authService ?? AuthService();
    _firestore = widget.firestoreService ?? FirestoreService();

    if (widget.initialEmployee != null) {
      _employee = widget.initialEmployee;
    } else {
      _loadProfile();
    }
  }

  Future<void> _loadProfile() async {
    final user = _auth.currentUser;
    if (user == null) return;

    setState(() {
      _loadingProfile = true;
      _profileError = null;
    });

    try {
      final emp = await _firestore.getEmployeeByUid(user.uid);
      ClockInRecord? todayRec;
      try {
        final history = await _firestore.loadClockInsNewestFirst(user.uid);
        final todayKey = FirestoreService.formatDateKey(DateTime.now());
        for (final r in history) {
          final rKey = FirestoreService.formatDateKey(r.displayDate);
          if (rKey == todayKey) {
            todayRec = r;
            break;
          }
        }
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _employee = emp;
        _todayAttendance = todayRec;
        _loadingProfile = false;
        if (emp == null) {
          _profileError = 'No employee profile found for this account.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingProfile = false;
        _profileError = 'Failed to load online profile: $e';
      });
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
          action: action,
        ),
      ),
    );
    if (mounted) await _loadProfile();
  }

  @override
  Widget build(BuildContext context) {
    final engineReady = _initError == null && !_retrying;
    final hasEmbeddings = _employee?.embeddingList.isNotEmpty ?? false;
    final canClockIn = engineReady && !_loadingProfile && hasEmbeddings;
    final showDebugTools = widget.debugToolsOverride ?? kDebugMode;
    final staffName =
        _employee?.name ?? _auth.currentUser?.displayName ?? 'Employee';
    final staffId = _employee?.id ?? _auth.currentUser?.uid ?? '';

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: AppColors.allScreenBGColor,
      drawer: _buildDrawer(context, staffName: staffName, staffId: staffId),
      appBar: AppBar(
        backgroundColor: AppColors.allScreenBGColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
        centerTitle: true,
        leadingWidth: 56,
        leading: Center(
          child: OmJayIconBox(
            onTap: () => _scaffoldKey.currentState?.openDrawer(),
            assetIcon: AppAssets.icDrawer,
            fallbackIcon: Icons.menu,
            tooltip: 'Menu',
            margin: const EdgeInsets.only(left: 10),
          ),
        ),
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'Staff Dashboard',
            maxLines: 1,
            style: TextStyle(
              color: AppColors.bookingStatusCompleted,
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        actions: [
          OmJayIconBox(
            onTap: _loadingProfile ? null : _loadProfile,
            fallbackIcon: Icons.refresh,
            iconColor: AppColors.secoundPrimary,
            tooltip: 'Refresh Profile',
            margin: const EdgeInsets.only(right: 6),
          ),
          OmJayIconBox(
            onTap: _signOut,
            fallbackIcon: Icons.logout,
            iconColor: AppColors.primary,
            tooltip: 'Sign Out',
            margin: const EdgeInsets.only(right: 10),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: _loadProfile,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (_loadingProfile)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AppColors.primary,
                      ),
                    ),
                  )
                else ...[
                  Text(
                    staffName,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.bookingStatusCompleted,
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    staffId.isNotEmpty
                        ? 'ID: $staffId  •  Staff'
                        : 'Signed in  •  Staff',
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                if (_initError != null) ...[
                  const SizedBox(height: 14),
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
                ],
                if (_profileError != null) ...[
                  const SizedBox(height: 14),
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
                ],
                if (!_loadingProfile &&
                    _employee != null &&
                    !hasEmbeddings) ...[
                  const SizedBox(height: 14),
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
                ],
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      GridView.count(
                        crossAxisCount: 2,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: 1.28,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        children: [
                          OmJayActionTile(
                            title: 'Clock In',
                            icon: Icons.login,
                            accentColor: AppColors.bookingStatusSettled,
                            iconColor: AppColors.bookingStatusSettled,
                            badgeText:
                                _todayAttendance?.hasClockIn == true
                                    ? 'DONE'
                                    : null,
                            onTap: canClockIn
                                ? () => _openClockAction(
                                      AttendanceAction.clockIn,
                                    )
                                : null,
                          ),
                          OmJayActionTile(
                            title: 'Clock Out',
                            icon: Icons.logout_rounded,
                            accentColor: AppColors.errorColor,
                            iconColor: AppColors.errorColor,
                            badgeText: _todayAttendance?.clockOutAt != null
                                ? 'DONE'
                                : null,
                            onTap: canClockIn
                                ? () => _openClockAction(
                                      AttendanceAction.clockOut,
                                    )
                                : null,
                          ),
                          OmJayActionTile(
                            title: 'Attendance History',
                            icon: Icons.history,
                            accentColor: AppColors.secoundPrimary,
                            iconColor: AppColors.secoundPrimary,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const HistoryScreen(),
                              ),
                            ),
                          ),
                          OmJayActionTile(
                            title: 'Leave & Leave History',
                            icon: Icons.event_note_outlined,
                            accentColor: AppColors.errorColor,
                            iconColor: AppColors.errorColor,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => LeaveScreen(
                                  employeeId: _employee?.id ??
                                      _auth.currentUser?.uid,
                                  email: _employee?.email ??
                                      _auth.currentUser?.email,
                                ),
                              ),
                            ),
                          ),
                          if (showDebugTools) ...[
                            OmJayActionTile(
                              title: 'Test Face Match (Repeated)',
                              icon: Icons.verified_user_outlined,
                              accentColor: AppColors.bookingStatusTentative,
                              iconColor: AppColors.secoundPrimary,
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
                            OmJayActionTile(
                              title: 'My Profile & Face Data',
                              icon: Icons.account_circle_outlined,
                              accentColor: AppColors.secoundPrimary,
                              iconColor: AppColors.secoundPrimary,
                              onTap: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => EmployeesScreen(
                                      initialEmployee: _employee,
                                    ),
                                  ),
                                );
                                if (mounted) await _loadProfile();
                              },
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 14),
                      _buildTodayStatusBanner(),
                      if (!showDebugTools) ...[
                        const SizedBox(height: 10),
                        _buildLinkCard(
                          icon: Icons.account_circle_outlined,
                          title: 'My Profile & Face Data',
                          onTap: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => EmployeesScreen(
                                  initialEmployee: _employee,
                                ),
                              ),
                            );
                            if (mounted) await _loadProfile();
                          },
                        ),
                      ],
                      if (showDebugTools || !hasEmbeddings) ...[
                        const SizedBox(height: 10),
                        _buildLinkCard(
                          icon: Icons.face_retouching_natural,
                          title: hasEmbeddings
                              ? 'Update My Face Data'
                              : 'Enroll My Face Data',
                          onTap: engineReady
                              ? () => _openRegisterOrEnroll(
                                    existingEmployee: _employee,
                                  )
                              : null,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Image.asset(
                  'assets/images/IMG_20251103_101032.png',
                  height: 44,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLinkCard({
    required IconData icon,
    required String title,
    required VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: OmJayBottomAccentCard(
        accentColor: AppColors.secoundPrimary,
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.secoundPrimary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: AppColors.secoundPrimary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.secoundPrimary,
                  fontSize: 15,
                ),
              ),
            ),
            const Icon(
              Icons.arrow_forward_ios,
              size: 16,
              color: AppColors.primary,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTodayStatusBanner() {
    final rec = _todayAttendance;
    final inStr = (rec != null && rec.hasClockIn)
        ? DateFormat('h:mm a').format(rec.clockedAt)
        : '--:--';
    final outStr = rec?.clockOutAt != null
        ? DateFormat('h:mm a').format(rec!.clockOutAt!)
        : '--:--';
    final isOnLeave =
        rec != null && rec.status?.trim().toLowerCase() == 'on_leave';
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

    return OmJayBottomAccentCard(
      accentColor: statusColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  "Today's Attendance",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppColors.secoundPrimary,
                    fontSize: 15,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Check In',
                      style: TextStyle(
                        color: AppColors.dullBlackColor,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      inStr,
                      style: const TextStyle(
                        color: AppColors.bookingStatusSettled,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              Container(width: 1, height: 32, color: Colors.grey.shade300),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Check Out',
                        style: TextStyle(
                          color: AppColors.dullBlackColor,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        outStr,
                        style: const TextStyle(
                          color: AppColors.errorColor,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Drawer _buildDrawer(
    BuildContext context, {
    required String staffName,
    required String staffId,
  }) {
    final user = _auth.currentUser;
    final email = _employee?.email ?? user?.email ?? '';
    final phone = _employee?.mobileNo ?? user?.mobileNo ?? '';

    return Drawer(
      backgroundColor: AppColors.white,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 20),
            Center(
              child: Image.asset(
                AppAssets.icLogOut,
                height: 64,
                errorBuilder: (_, __, ___) => const Icon(
                  Icons.local_shipping,
                  size: 48,
                  color: AppColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _drawerInfoRow(Icons.person, 'Name :', staffName),
                  const SizedBox(height: 8),
                  _drawerInfoRow(Icons.badge_outlined, 'Staff ID :', staffId),
                  if (phone.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _drawerInfoRow(Icons.phone, 'Phone :', phone),
                  ],
                  if (email.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _drawerInfoRow(Icons.email, 'Email :', email),
                  ],
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(thickness: 1),
            ),
            _drawerButton(
              icon: Icons.history,
              title: 'Attendance History',
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const HistoryScreen()),
                );
              },
            ),
            _drawerButton(
              icon: Icons.event_note_outlined,
              title: 'Leave & Leave History',
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => LeaveScreen(
                      employeeId: _employee?.id ?? user?.uid,
                      email: _employee?.email ?? user?.email,
                    ),
                  ),
                );
              },
            ),
            _drawerButton(
              icon: Icons.account_circle_outlined,
              title: 'My Profile & Face Data',
              onTap: () async {
                Navigator.pop(context);
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => EmployeesScreen(initialEmployee: _employee),
                  ),
                );
                if (mounted) await _loadProfile();
              },
            ),
            _drawerButton(
              icon: Icons.logout,
              title: 'Log Out',
              onTap: () {
                Navigator.pop(context);
                _signOut();
              },
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Center(
                child: Column(
                  children: [
                    const Text(
                      'Domestic & International Courier options',
                      style: TextStyle(fontSize: 10, color: Colors.black87),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      '1 PLATFORM',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Image.asset(
                      AppAssets.icLogOut,
                      height: 26,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _drawerInfoRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: AppColors.primary, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: RichText(
            text: TextSpan(
              text: '$label ',
              style: const TextStyle(
                color: AppColors.black,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
              children: [
                TextSpan(
                  text: value,
                  style: const TextStyle(
                    color: Colors.black87,
                    fontWeight: FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _drawerButton({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.grey.shade300,
                blurRadius: 6,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              Icon(icon, color: AppColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.secoundPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
