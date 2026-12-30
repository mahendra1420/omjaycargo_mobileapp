// lib/screens/employees_screen.dart
//
// Shows the logged-in employee's online profile & face embedding status.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:omjaycargo/assets/app_colors.dart';

import '../../data/shared_preference.dart';
import '../models/employee.dart';
import '../models/hrms_profile.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/hrms_profile_service.dart';
import '../widgets/staff_drawer.dart';
import '../widgets/staff_ui.dart';
import 'history_screen.dart';
import 'personal_expense_screen.dart';
import 'register_screen.dart';

class EmployeesScreen extends StatefulWidget {
  final Employee? initialEmployee;
  final HrmsProfile? initialProfile;
  final AuthService? authService;
  final FirestoreService? firestoreService;
  final HrmsProfileService? profileService;
  final bool embedded;
  final ScrollController? scrollController;
  final VoidCallback? onProfileUpdated;
  final VoidCallback? onOpenDrawer;

  const EmployeesScreen({
    super.key,
    this.initialEmployee,
    this.initialProfile,
    this.authService,
    this.firestoreService,
    this.profileService,
    this.embedded = false,
    this.scrollController,
    this.onProfileUpdated,
    this.onOpenDrawer,
  });

  @override
  State<EmployeesScreen> createState() => _EmployeesScreenState();
}

class _EmployeesScreenState extends State<EmployeesScreen> {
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
  late final HrmsProfileService _profileService;

  Employee? _employee;
  HrmsProfile? _hrmsProfile;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _auth = widget.authService ?? AuthService();
    _firestore = widget.firestoreService ?? FirestoreService();
    _profileService = widget.profileService ?? HrmsProfileService();

    if (widget.initialEmployee != null) {
      _employee = widget.initialEmployee;
      _hrmsProfile = widget.initialProfile;
      _loading = false;
      if (_hrmsProfile == null) {
        _loadHrmsProfileOnly();
      }
    } else {
      _load();
    }
  }

  @override
  void didUpdateWidget(covariant EmployeesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialProfile != oldWidget.initialProfile &&
        widget.initialProfile != null) {
      _hrmsProfile = widget.initialProfile;
    }
    if (widget.initialEmployee != oldWidget.initialEmployee &&
        widget.initialEmployee != null) {
      _employee = widget.initialEmployee;
    }
  }

  @override
  void dispose() {
    _ownedScrollController?.dispose();
    super.dispose();
  }

  Future<void> _loadHrmsProfileOnly() async {
    final email = _employee?.email ??
        _auth.currentUser?.email ??
        PreferenceManager.getEmail();
    if (email.trim().isEmpty) return;
    final profile = await _profileService.resolveAndPersistHrmsUserId(
      email: email,
      persist: widget.authService == null,
    );
    if (!mounted || profile == null) return;
    Employee? refreshedEmp;
    if (profile.user.id > 0 && _employee?.uid != profile.user.id.toString()) {
      try {
        refreshedEmp = await _firestore.getEmployeeByUid(
          profile.user.id.toString(),
        );
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _hrmsProfile = profile;
      if (refreshedEmp != null) {
        _employee = refreshedEmp;
      }
    });
  }

  Future<void> _load() async {
    final user = _auth.currentUser;
    if (user == null) {
      setState(() {
        _loading = false;
        _error = 'Not signed in.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final profile = await _profileService.resolveAndPersistHrmsUserId(
        email: user.email,
        persist: widget.authService == null,
      );
      final resolvedUid = (profile != null && profile.user.id > 0)
          ? profile.user.id.toString()
          : user.uid;
      final emp = await _firestore.getEmployeeByUid(resolvedUid);
      if (!mounted) return;
      setState(() {
        _employee = emp;
        _hrmsProfile = profile;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Failed to load profile: $e';
      });
    }
  }

  String _formatDateLabel(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '—';
    final parsed = DateTime.tryParse(raw.trim());
    if (parsed == null) return raw.trim();
    return DateFormat('d MMM y').format(parsed);
  }

  String _capitalizeWord(String? raw) {
    final s = raw?.trim() ?? '';
    if (s.isEmpty) return '—';
    return s[0].toUpperCase() + s.substring(1);
  }

  String? get _resolvedStaffId {
    final id = _hrmsProfile?.user.id;
    if (id != null && id > 0) return id.toString();
    if (_employee?.uid.isNotEmpty == true) return _employee!.uid;
    return _auth.currentUser?.uid;
  }

  void _openAttendanceScreen() {
    final staffId = _resolvedStaffId;
    Navigator.pushReplacement(
      context,
      omJayNoTransitionRoute(
        (_) => HistoryScreen(
          employeeId: (staffId != null && staffId.isNotEmpty) ? staffId : null,
          authService: widget.authService,
        ),
      ),
    );
  }

  void _openExpensesScreen() {
    final staffId = _resolvedStaffId;
    final email = _hrmsProfile?.displayEmail ?? _auth.currentUser?.email;
    Navigator.pushReplacement(
      context,
      omJayNoTransitionRoute(
        (_) => PersonalExpenseScreen(
          employeeId: (staffId != null && staffId.isNotEmpty) ? staffId : null,
          email: (email != null && email.trim().isNotEmpty) ? email.trim() : null,
          authService: widget.authService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = OmJayStitchFixedBody(
      header: OmJayStitchAppBar(
        title: 'My Profile & Face Data',
        subtitle: 'Staff Identity & Biometrics',
        leading: OmJayStitchMenuButton(onTap: widget.onOpenDrawer),
      ),
      child: (_loading || _error != null || _employee == null)
          ? OmJayStitchCenteredPane(
              controller: _scrollController,
              onRefresh: _load,
              topHeader: _buildStitchDarkHeroBand(context),
              child: _buildBodyContent(context),
            )
          : OmJayStitchScrollPane(
              controller: _scrollController,
              onRefresh: _load,
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildStitchDarkHeroBand(context),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    child: _buildBodyContent(context),
                  ),
                ],
              ),
            ),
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
        activeTab: OmJayStaffNavTab.profile,
        authService: _auth,
        employee: _employee,
        hrmsProfile: _hrmsProfile,
        staffId: _resolvedStaffId,
        staffName: _hrmsProfile?.displayName ?? _employee?.name,
      ),
      bottomNavigationBar: _buildStitchBottomNav(),
      body: content,
    );
  }

  Widget _buildStitchDarkHeroBand(BuildContext context) {
    final emp = _employee;
    final profile = _hrmsProfile;
    final hrmsUser = profile?.user;
    final displayName = profile?.displayName ?? (emp?.name ?? 'Staff');
    final displayEmail =
        (profile != null && profile.displayEmail.isNotEmpty)
            ? profile.displayEmail
            : emp?.email;
    final displayPhone = profile?.phoneNumber ?? emp?.mobileNo;
    final empCode = profile?.employeeCode;
    final avatarUrl = hrmsUser?.resolvedAvatarUrl;
    final showHero = !_loading && _error == null && emp != null;

    if (!showHero) {
      return const OmJayStitchHeroBand(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
      );
    }

    return OmJayStitchHeroBand(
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
        child: Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  OmJayUserAvatar(
                    avatarUrl: avatarUrl,
                    radius: 28,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.black,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          empCode != null && empCode.isNotEmpty
                              ? empCode
                              : (hrmsUser != null && hrmsUser.id > 0
                                  ? 'Employee ID: ${emp.id}  •  HRMS #${hrmsUser.id}'
                                  : 'Employee ID: ${emp.id}'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.secoundPrimary,
                            fontFamily: 'monospace',
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (displayEmail != null &&
                            displayEmail.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            displayEmail,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _stitchTextMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                        if (displayPhone != null &&
                            displayPhone.isNotEmpty) ...[
                          const SizedBox(height: 1),
                          Text(
                            displayPhone,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _stitchTextMuted,
                              fontSize: 12,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (profile != null)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: profile.isEffectiveActive
                      ? AppColors.secoundPrimary
                      : AppColors.errorColor,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  profile.effectiveStatus.toUpperCase(),
                  style: const TextStyle(
                    color: AppColors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              )
            else
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: _stitchNavyTint,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  DateFormat('d MMM y').format(emp.registeredAt),
                  style: const TextStyle(
                    color: AppColors.secoundPrimary,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBodyContent(BuildContext context) {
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
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final emp = _employee;
    if (emp == null) {
      return _buildStitchCard(
        child: const Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: Center(
            child: Text(
              'Employee profile not found.',
              style: TextStyle(color: _stitchTextMuted, fontSize: 14),
            ),
          ),
        ),
      );
    }

    final profile = _hrmsProfile;
    final hrmsEmp = profile?.employee;
    final empCode = profile?.employeeCode;
    final locationParts = [
      if (hrmsEmp?.city != null) hrmsEmp!.city!,
      if (hrmsEmp?.state != null) hrmsEmp!.state!,
      if (hrmsEmp?.country != null) hrmsEmp!.country!,
    ];
    final locationLine = locationParts.isNotEmpty
        ? '${locationParts.join(", ")}${hrmsEmp?.postalCode != null ? " - ${hrmsEmp!.postalCode}" : ""}'
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildFaceEmbeddingsCard(emp),
        if (profile != null) ...[
          const SizedBox(height: 16),
          _buildBasicInfoCard(profile, empCode),
          const SizedBox(height: 16),
          _buildEmploymentDetailsCard(profile),
          if (hrmsEmp?.officePhone != null ||
              hrmsEmp?.officeAddress != null ||
              locationLine != null) ...[
            const SizedBox(height: 16),
            _buildOfficeLocationCard(hrmsEmp, locationLine),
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

  Widget _buildFaceEmbeddingsCard(Employee emp) {
    final hasEmbeddings = emp.embeddings.isNotEmpty;

    return _buildStitchCard(
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: hasEmbeddings
                        ? AppColors.bookingStatusSettled
                        : _stitchDarkSheet,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    hasEmbeddings
                        ? Icons.cloud_done_outlined
                        : Icons.face,
                    size: 22,
                    color: AppColors.white,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Face Embeddings',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.black,
                          fontSize: 16.5,
                          fontWeight: FontWeight.bold,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hasEmbeddings
                            ? '${emp.embeddings.length} angles saved (${emp.embeddings.keys.join(", ")})'
                            : 'No embeddings stored',
                        style: const TextStyle(
                          color: _stitchTextMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (!hasEmbeddings) ...[
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.secoundPrimary,
                foregroundColor: AppColors.white,
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () async {
                final updated = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => RegisterScreen(
                      keepCurrentSession: true,
                      existingEmployee: emp,
                    ),
                  ),
                );
                if (updated == true && mounted) {
                  await _load();
                  widget.onProfileUpdated?.call();
                }
              },
              child: const Text(
                'Enroll',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBasicInfoCard(HrmsProfile profile, String? empCode) {
    return _buildStitchSectionCard(
      title: 'Basic Information',
      rows: [
        _StitchProfileRow(
          label: 'Full Name',
          value: profile.displayName,
        ),
        _StitchProfileRow(
          label: 'Employee Code',
          value: empCode ?? '—',
          valueColor: AppColors.secoundPrimary,
          monospace: true,
          tabular: true,
        ),
        _StitchProfileRow(
          label: 'Email',
          value: profile.displayEmail.isNotEmpty ? profile.displayEmail : '—',
        ),
        _StitchProfileRow(
          label: 'Phone Number',
          value: profile.phoneNumber ?? '—',
          tabular: true,
        ),
        _StitchProfileRow(
          label: 'Date of Birth',
          value: _formatDateLabel(profile.dateOfBirth),
          tabular: true,
        ),
        _StitchProfileRow(
          label: 'Gender',
          value: _capitalizeWord(profile.gender),
        ),
        _StitchProfileRow(
          label: 'HRMS User ID',
          value: '${profile.user.id}',
          valueColor: AppColors.secoundPrimary,
          tabular: true,
          isLast: true,
        ),
      ],
    );
  }

  Widget _buildEmploymentDetailsCard(HrmsProfile profile) {
    return _buildStitchSectionCard(
      title: 'Employment Details',
      rows: [
        _StitchProfileRow(
          label: 'Branch',
          value: profile.branchName ?? '—',
        ),
        _StitchProfileRow(
          label: 'Department',
          value: profile.departmentName ?? '—',
        ),
        _StitchProfileRow(
          label: 'Designation',
          value: profile.designationName ?? '—',
        ),
        _StitchProfileRow(
          label: 'Date of Joining',
          value: _formatDateLabel(profile.dateOfJoining),
          tabular: true,
        ),
        _StitchProfileRow(
          label: 'Employment Type',
          value: profile.employmentType ?? '—',
          valueColor: AppColors.secoundPrimary,
        ),
        if (profile.staffType != null)
          _StitchProfileRow(
            label: 'Staff Type',
            value: _capitalizeWord(profile.staffType),
          ),
        if (profile.isBackofficeStaff)
          _StitchProfileRow(
            label: 'Office Radius',
            value: '${profile.allowedRadiusMeters.round()} m',
            tabular: true,
          ),
        _StitchProfileRow(
          label: 'Shift',
          value: profile.shiftName ?? '—',
          valueColor: AppColors.secoundPrimary,
          tabular: true,
        ),
        _StitchProfileRow(
          label: 'Attendance Policy',
          value: profile.attendancePolicyName ?? '—',
          isLast: true,
        ),
      ],
    );
  }

  Widget _buildOfficeLocationCard(
    HrmsEmployeeRecord? hrmsEmp,
    String? locationLine,
  ) {
    final rows = <Widget>[];
    if (hrmsEmp?.officePhone != null) {
      rows.add(
        _StitchProfileRow(
          label: 'Office Phone',
          value: hrmsEmp!.officePhone!,
          tabular: true,
          isLast: locationLine == null && hrmsEmp.officeAddress == null,
        ),
      );
    }
    if (locationLine != null) {
      rows.add(
        _StitchProfileRow(
          label: 'Location',
          value: locationLine,
          isLast: hrmsEmp?.officeAddress == null,
        ),
      );
    }
    if (hrmsEmp?.officeAddress != null) {
      rows.add(
        _StitchProfileRow(
          label: 'Office Address',
          value: hrmsEmp!.officeAddress!,
          isLast: true,
        ),
      );
    }

    return _buildStitchSectionCard(
      title: 'Office & Location',
      rows: rows,
    );
  }

  Widget _buildStitchSectionCard({
    required String title,
    required List<Widget> rows,
  }) {
    return _buildStitchCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppColors.black,
              fontSize: 13.5,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 8),
          const Divider(height: 1, color: _stitchOutlineVariant),
          const SizedBox(height: 10),
          ...rows,
        ],
      ),
    );
  }

  Widget _buildStitchBottomNav() {
    return OmJayStitchBottomNav(
      activeTab: OmJayStaffNavTab.profile,
      onHomeTap: () => Navigator.of(context).popUntil((r) => r.isFirst),
      onAttendanceTap: _openAttendanceScreen,
      onExpensesTap: _openExpensesScreen,
      onProfileTap: () => omJayScrollToTop(_scrollController),
    );
  }

  // ==================== OLD PROFILE UI (COMMENTED) ====================
  // @override
  // Widget build(BuildContext context) {
  //   final emp = _employee;
  //   final profile = _hrmsProfile;
  //   final hrmsUser = profile?.user;
  //   final hrmsEmp = profile?.employee;
  //   final displayName =
  //       profile?.displayName ?? (emp?.name ?? 'Staff');
  //   final displayEmail =
  //       (profile != null && profile.displayEmail.isNotEmpty)
  //           ? profile.displayEmail
  //           : emp?.email;
  //   final displayPhone = profile?.phoneNumber ?? emp?.mobileNo;
  //   final empCode = profile?.employeeCode;
  //   final avatarUrl = hrmsUser?.resolvedAvatarUrl;
  //   final locationParts = [
  //     if (hrmsEmp?.city != null) hrmsEmp!.city!,
  //     if (hrmsEmp?.state != null) hrmsEmp!.state!,
  //     if (hrmsEmp?.country != null) hrmsEmp!.country!,
  //   ];
  //   final locationLine = locationParts.isNotEmpty
  //       ? '${locationParts.join(", ")}${hrmsEmp?.postalCode != null ? " - ${hrmsEmp!.postalCode}" : ""}'
  //       : null;
  //
  //   return Scaffold(
  //     backgroundColor: AppColors.allScreenBGColor,
  //     appBar: omJayStaffAppBar(
  //       context,
  //       title: 'My Profile & Face Data',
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
  //                     child: Text(_error!, textAlign: TextAlign.center),
  //                   ),
  //                 ),
  //               )
  //             : emp == null
  //                 ? const Center(
  //                     child: Text(
  //                       'Employee profile not found.',
  //                       style: TextStyle(color: AppColors.dullBlackColor),
  //                     ),
  //                   )
  //                 : ListView(
  //                     padding: const EdgeInsets.all(16),
  //                     children: [
  //                       OmJayBottomAccentCard(
  //                         accentColor: AppColors.secoundPrimary,
  //                         padding: const EdgeInsets.all(18),
  //                         child: Column(
  //                           children: [
  //                             CircleAvatar(
  //                               radius: 36,
  //                               backgroundColor: AppColors.secoundPrimary
  //                                   .withValues(alpha: 0.12),
  //                               child: avatarUrl != null
  //                                   ? ClipOval(
  //                                       child: Image.network(
  //                                         avatarUrl,
  //                                         width: 72,
  //                                         height: 72,
  //                                         fit: BoxFit.cover,
  //                                         errorBuilder: (_, __, ___) =>
  //                                             const Icon(
  //                                           Icons.person,
  //                                           size: 38,
  //                                           color: AppColors.secoundPrimary,
  //                                         ),
  //                                       ),
  //                                     )
  //                                   : const Icon(
  //                                       Icons.person,
  //                                       size: 38,
  //                                       color: AppColors.secoundPrimary,
  //                                     ),
  //                             ),
  //                             const SizedBox(height: 12),
  //                             Text(
  //                               displayName,
  //                               style: const TextStyle(
  //                                 color: AppColors.secoundPrimary,
  //                                 fontSize: 20,
  //                                 fontWeight: FontWeight.bold,
  //                               ),
  //                             ),
  //                             const SizedBox(height: 4),
  //                             Text(
  //                               empCode != null && empCode.isNotEmpty
  //                                   ? empCode
  //                                   : (hrmsUser != null && hrmsUser.id > 0
  //                                       ? 'Employee ID: ${emp.id}  •  HRMS #${hrmsUser.id}'
  //                                       : 'Employee ID: ${emp.id}'),
  //                               textAlign: TextAlign.center,
  //                               style: const TextStyle(
  //                                 color: AppColors.primary,
  //                                 fontSize: 15,
  //                                 fontWeight: FontWeight.w600,
  //                               ),
  //                             ),
  //                             if (displayEmail != null &&
  //                                 displayEmail.isNotEmpty) ...[
  //                               const SizedBox(height: 4),
  //                               Text(
  //                                 displayEmail,
  //                                 style: const TextStyle(
  //                                   color: AppColors.dullBlackColor,
  //                                   fontSize: 13,
  //                                 ),
  //                               ),
  //                             ],
  //                             if (displayPhone != null &&
  //                                 displayPhone.isNotEmpty) ...[
  //                               const SizedBox(height: 2),
  //                               Text(
  //                                 displayPhone,
  //                                 style: const TextStyle(
  //                                   color: AppColors.dullBlackColor,
  //                                   fontSize: 13,
  //                                 ),
  //                               ),
  //                             ],
  //                             const SizedBox(height: 6),
  //                             if (profile != null)
  //                               Container(
  //                                 padding: const EdgeInsets.symmetric(
  //                                   horizontal: 10,
  //                                   vertical: 3,
  //                                 ),
  //                                 decoration: BoxDecoration(
  //                                   color: (profile.isEffectiveActive
  //                                           ? AppColors.bookingStatusSettled
  //                                           : AppColors.errorColor)
  //                                       .withValues(alpha: 0.12),
  //                                   borderRadius: BorderRadius.circular(12),
  //                                 ),
  //                                 child: Text(
  //                                   profile.effectiveStatus.toUpperCase(),
  //                                   style: TextStyle(
  //                                     color: profile.isEffectiveActive
  //                                         ? AppColors.bookingStatusSettled
  //                                         : AppColors.errorColor,
  //                                     fontSize: 11,
  //                                     fontWeight: FontWeight.bold,
  //                                   ),
  //                                 ),
  //                               )
  //                             else
  //                               Text(
  //                                 'Registered: ${DateFormat("d MMM y").format(emp.registeredAt)}',
  //                                 style: const TextStyle(
  //                                   color: AppColors.dullBlackColor,
  //                                   fontSize: 12.5,
  //                                 ),
  //                               ),
  //                           ],
  //                         ),
  //                       ),
  //                       if (profile != null) ...[
  //                         const SizedBox(height: 14),
  //                         OmJayLeftAccentCard(
  //                           accentColor: AppColors.secoundPrimary,
  //                           child: Padding(
  //                             padding: const EdgeInsets.all(14),
  //                             child: Column(
  //                               crossAxisAlignment: CrossAxisAlignment.start,
  //                               children: [
  //                                 const Text(
  //                                   'Basic Information',
  //                                   style: TextStyle(
  //                                     color: AppColors.secoundPrimary,
  //                                     fontSize: 15,
  //                                     fontWeight: FontWeight.bold,
  //                                   ),
  //                                 ),
  //                                 const SizedBox(height: 10),
  //                                 _ProfileDetailRow(
  //                                   label: 'Full Name',
  //                                   value: profile.displayName,
  //                                 ),
  //                                 _ProfileDetailRow(
  //                                   label: 'Employee Code',
  //                                   value: empCode ?? '—',
  //                                 ),
  //                                 _ProfileDetailRow(
  //                                   label: 'Email',
  //                                   value: profile.displayEmail.isNotEmpty
  //                                       ? profile.displayEmail
  //                                       : '—',
  //                                 ),
  //                                 _ProfileDetailRow(
  //                                   label: 'Phone Number',
  //                                   value: profile.phoneNumber ?? '—',
  //                                 ),
  //                                 _ProfileDetailRow(
  //                                   label: 'Date of Birth',
  //                                   value: _formatDateLabel(profile.dateOfBirth),
  //                                 ),
  //                                 _ProfileDetailRow(
  //                                   label: 'Gender',
  //                                   value: _capitalizeWord(profile.gender),
  //                                 ),
  //                                 _ProfileDetailRow(
  //                                   label: 'HRMS User ID',
  //                                   value: '${profile.user.id}',
  //                                 ),
  //                               ],
  //                             ),
  //                           ),
  //                         ),
  //                         const SizedBox(height: 14),
  //                         OmJayLeftAccentCard(
  //                           accentColor: AppColors.primary,
  //                           child: Padding(
  //                             padding: const EdgeInsets.all(14),
  //                             child: Column(
  //                               crossAxisAlignment: CrossAxisAlignment.start,
  //                               children: [
  //                                 const Text(
  //                                   'Employment Details',
  //                                   style: TextStyle(
  //                                     color: AppColors.secoundPrimary,
  //                                     fontSize: 15,
  //                                     fontWeight: FontWeight.bold,
  //                                   ),
  //                                 ),
  //                                 const SizedBox(height: 10),
  //                                 _ProfileDetailRow(
  //                                   label: 'Branch',
  //                                   value: profile.branchName ?? '—',
  //                                 ),
  //                                 _ProfileDetailRow(
  //                                   label: 'Department',
  //                                   value: profile.departmentName ?? '—',
  //                                 ),
  //                                 _ProfileDetailRow(
  //                                   label: 'Designation',
  //                                   value: profile.designationName ?? '—',
  //                                 ),
  //                                 _ProfileDetailRow(
  //                                   label: 'Date of Joining',
  //                                   value:
  //                                       _formatDateLabel(profile.dateOfJoining),
  //                                 ),
  //                                 _ProfileDetailRow(
  //                                   label: 'Employment Type',
  //                                   value: profile.employmentType ?? '—',
  //                                 ),
  //                                 if (profile.staffType != null)
  //                                   _ProfileDetailRow(
  //                                     label: 'Staff Type',
  //                                     value: _capitalizeWord(profile.staffType),
  //                                   ),
  //                                 if (profile.isBackofficeStaff)
  //                                   _ProfileDetailRow(
  //                                     label: 'Office Radius',
  //                                     value:
  //                                         '${profile.allowedRadiusMeters.round()} m',
  //                                   ),
  //                                 _ProfileDetailRow(
  //                                   label: 'Shift',
  //                                   value: profile.shiftName ?? '—',
  //                                 ),
  //                                 _ProfileDetailRow(
  //                                   label: 'Attendance Policy',
  //                                   value: profile.attendancePolicyName ?? '—',
  //                                 ),
  //                               ],
  //                             ),
  //                           ),
  //                         ),
  //                         if (hrmsEmp?.officePhone != null ||
  //                             hrmsEmp?.officeAddress != null ||
  //                             locationLine != null) ...[
  //                           const SizedBox(height: 14),
  //                           OmJayLeftAccentCard(
  //                             accentColor: AppColors.secoundPrimary,
  //                             child: Padding(
  //                               padding: const EdgeInsets.all(14),
  //                               child: Column(
  //                                 crossAxisAlignment: CrossAxisAlignment.start,
  //                                 children: [
  //                                   const Text(
  //                                     'Office & Location',
  //                                     style: TextStyle(
  //                                       color: AppColors.secoundPrimary,
  //                                       fontSize: 15,
  //                                       fontWeight: FontWeight.bold,
  //                                     ),
  //                                   ),
  //                                   const SizedBox(height: 10),
  //                                   if (hrmsEmp?.officePhone != null)
  //                                     _ProfileDetailRow(
  //                                       label: 'Office Phone',
  //                                       value: hrmsEmp!.officePhone!,
  //                                     ),
  //                                   if (locationLine != null)
  //                                     _ProfileDetailRow(
  //                                       label: 'Location',
  //                                       value: locationLine,
  //                                     ),
  //                                   if (hrmsEmp?.officeAddress != null)
  //                                     _ProfileDetailRow(
  //                                       label: 'Office Address',
  //                                       value: hrmsEmp!.officeAddress!,
  //                                     ),
  //                                 ],
  //                               ),
  //                             ),
  //                           ),
  //                         ],
  //                       ],
  //                       const SizedBox(height: 14),
  //                       OmJayLeftAccentCard(
  //                         accentColor: emp.embeddings.isEmpty
  //                             ? AppColors.primary
  //                             : AppColors.bookingStatusSettled,
  //                         child: ListTile(
  //                           contentPadding: const EdgeInsets.symmetric(
  //                             horizontal: 14,
  //                             vertical: 8,
  //                           ),
  //                           leading: CircleAvatar(
  //                             backgroundColor: (emp.embeddings.isEmpty
  //                                     ? AppColors.primary
  //                                     : AppColors.bookingStatusSettled)
  //                                 .withValues(alpha: 0.12),
  //                             child: Icon(
  //                               emp.embeddings.isEmpty
  //                                   ? Icons.face_retouching_off
  //                                   : Icons.cloud_done_outlined,
  //                               color: emp.embeddings.isEmpty
  //                                   ? AppColors.primary
  //                                   : AppColors.bookingStatusSettled,
  //                             ),
  //                           ),
  //                           title: const Text(
  //                             'Face Embeddings',
  //                             style: TextStyle(
  //                               color: AppColors.secoundPrimary,
  //                               fontWeight: FontWeight.bold,
  //                             ),
  //                           ),
  //                           subtitle: Text(
  //                             emp.embeddings.isEmpty
  //                                 ? 'No embeddings stored'
  //                                 : '${emp.embeddings.length} angles saved (${emp.embeddings.keys.join(", ")})',
  //                             style: const TextStyle(
  //                               color: AppColors.darkBlack,
  //                               fontSize: 13,
  //                             ),
  //                           ),
  //                           trailing: emp.embeddings.isEmpty
  //                               ? FilledButton(
  //                                   style: FilledButton.styleFrom(
  //                                     backgroundColor: AppColors.secoundPrimary,
  //                                     foregroundColor: AppColors.white,
  //                                     shape: RoundedRectangleBorder(
  //                                       borderRadius: BorderRadius.circular(10),
  //                                     ),
  //                                   ),
  //                                   onPressed: () async {
  //                                     final updated = await Navigator.push<bool>(
  //                                       context,
  //                                       MaterialPageRoute(
  //                                         builder: (_) => RegisterScreen(
  //                                           keepCurrentSession: true,
  //                                           existingEmployee: emp,
  //                                         ),
  //                                       ),
  //                                     );
  //                                     if (updated == true && mounted) {
  //                                       await _load();
  //                                     }
  //                                   },
  //                                   child: const Text('Enroll'),
  //                                 )
  //                               : null,
  //                         ),
  //                       ),
  //                     ],
  //                   ),
  //   );
  // }
}

class _StitchProfileRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final bool monospace;
  final bool tabular;
  final bool isLast;

  const _StitchProfileRow({
    required this.label,
    required this.value,
    this.valueColor,
    this.monospace = false,
    this.tabular = false,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: const TextStyle(
                color: _EmployeesScreenState._stitchTextMuted,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: valueColor ?? AppColors.black,
                fontFamily: monospace ? 'monospace' : null,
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
}

// class _ProfileDetailRow extends StatelessWidget {
//   final String label;
//   final String value;
//
//   const _ProfileDetailRow({
//     required this.label,
//     required this.value,
//   });
//
//   @override
//   Widget build(BuildContext context) {
//     return Padding(
//       padding: const EdgeInsets.only(bottom: 6),
//       child: Row(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Expanded(
//             flex: 5,
//             child: Text(
//               label,
//               style: const TextStyle(
//                 color: AppColors.dullBlackColor,
//                 fontSize: 13,
//                 fontWeight: FontWeight.w600,
//               ),
//             ),
//           ),
//           const SizedBox(width: 8),
//           Expanded(
//             flex: 6,
//             child: Text(
//               value,
//               textAlign: TextAlign.right,
//               style: const TextStyle(
//                 color: AppColors.black,
//                 fontSize: 13.5,
//                 fontWeight: FontWeight.w600,
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }
