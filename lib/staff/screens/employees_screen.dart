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
import '../widgets/staff_ui.dart';
import 'register_screen.dart';

class EmployeesScreen extends StatefulWidget {
  final Employee? initialEmployee;
  final HrmsProfile? initialProfile;
  final AuthService? authService;
  final FirestoreService? firestoreService;
  final HrmsProfileService? profileService;

  const EmployeesScreen({
    super.key,
    this.initialEmployee,
    this.initialProfile,
    this.authService,
    this.firestoreService,
    this.profileService,
  });

  @override
  State<EmployeesScreen> createState() => _EmployeesScreenState();
}

class _EmployeesScreenState extends State<EmployeesScreen> {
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

  @override
  Widget build(BuildContext context) {
    final emp = _employee;
    final profile = _hrmsProfile;
    final hrmsUser = profile?.user;
    final hrmsEmp = profile?.employee;
    final displayName =
        profile?.displayName ?? (emp?.name ?? 'Staff');
    final displayEmail =
        (profile != null && profile.displayEmail.isNotEmpty)
            ? profile.displayEmail
            : emp?.email;
    final displayPhone = profile?.phoneNumber ?? emp?.mobileNo;
    final empCode = profile?.employeeCode;
    final avatarUrl = hrmsUser?.resolvedAvatarUrl;
    final locationParts = [
      if (hrmsEmp?.city != null) hrmsEmp!.city!,
      if (hrmsEmp?.state != null) hrmsEmp!.state!,
      if (hrmsEmp?.country != null) hrmsEmp!.country!,
    ];
    final locationLine = locationParts.isNotEmpty
        ? '${locationParts.join(", ")}${hrmsEmp?.postalCode != null ? " - ${hrmsEmp!.postalCode}" : ""}'
        : null;

    return Scaffold(
      backgroundColor: AppColors.allScreenBGColor,
      appBar: omJayStaffAppBar(
        context,
        title: 'My Profile & Face Data',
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
                      child: Text(_error!, textAlign: TextAlign.center),
                    ),
                  ),
                )
              : emp == null
                  ? const Center(
                      child: Text(
                        'Employee profile not found.',
                        style: TextStyle(color: AppColors.dullBlackColor),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        OmJayBottomAccentCard(
                          accentColor: AppColors.secoundPrimary,
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            children: [
                              CircleAvatar(
                                radius: 36,
                                backgroundColor: AppColors.secoundPrimary
                                    .withValues(alpha: 0.12),
                                child: avatarUrl != null
                                    ? ClipOval(
                                        child: Image.network(
                                          avatarUrl,
                                          width: 72,
                                          height: 72,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) =>
                                              const Icon(
                                            Icons.person,
                                            size: 38,
                                            color: AppColors.secoundPrimary,
                                          ),
                                        ),
                                      )
                                    : const Icon(
                                        Icons.person,
                                        size: 38,
                                        color: AppColors.secoundPrimary,
                                      ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                displayName,
                                style: const TextStyle(
                                  color: AppColors.secoundPrimary,
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                empCode != null && empCode.isNotEmpty
                                    ? empCode
                                    : (hrmsUser != null && hrmsUser.id > 0
                                        ? 'Employee ID: ${emp.id}  •  HRMS #${hrmsUser.id}'
                                        : 'Employee ID: ${emp.id}'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (displayEmail != null &&
                                  displayEmail.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  displayEmail,
                                  style: const TextStyle(
                                    color: AppColors.dullBlackColor,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                              if (displayPhone != null &&
                                  displayPhone.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  displayPhone,
                                  style: const TextStyle(
                                    color: AppColors.dullBlackColor,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 6),
                              if (profile != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: (profile.isEffectiveActive
                                            ? AppColors.bookingStatusSettled
                                            : AppColors.errorColor)
                                        .withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    profile.effectiveStatus.toUpperCase(),
                                    style: TextStyle(
                                      color: profile.isEffectiveActive
                                          ? AppColors.bookingStatusSettled
                                          : AppColors.errorColor,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                )
                              else
                                Text(
                                  'Registered: ${DateFormat("d MMM y").format(emp.registeredAt)}',
                                  style: const TextStyle(
                                    color: AppColors.dullBlackColor,
                                    fontSize: 12.5,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (profile != null) ...[
                          const SizedBox(height: 14),
                          OmJayLeftAccentCard(
                            accentColor: AppColors.secoundPrimary,
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Basic Information',
                                    style: TextStyle(
                                      color: AppColors.secoundPrimary,
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  _ProfileDetailRow(
                                    label: 'Full Name',
                                    value: profile.displayName,
                                  ),
                                  _ProfileDetailRow(
                                    label: 'Employee Code',
                                    value: empCode ?? '—',
                                  ),
                                  _ProfileDetailRow(
                                    label: 'Email',
                                    value: profile.displayEmail.isNotEmpty
                                        ? profile.displayEmail
                                        : '—',
                                  ),
                                  _ProfileDetailRow(
                                    label: 'Phone Number',
                                    value: profile.phoneNumber ?? '—',
                                  ),
                                  _ProfileDetailRow(
                                    label: 'Date of Birth',
                                    value: _formatDateLabel(profile.dateOfBirth),
                                  ),
                                  _ProfileDetailRow(
                                    label: 'Gender',
                                    value: _capitalizeWord(profile.gender),
                                  ),
                                  _ProfileDetailRow(
                                    label: 'HRMS User ID',
                                    value: '${profile.user.id}',
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          OmJayLeftAccentCard(
                            accentColor: AppColors.primary,
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Employment Details',
                                    style: TextStyle(
                                      color: AppColors.secoundPrimary,
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  _ProfileDetailRow(
                                    label: 'Branch',
                                    value: profile.branchName ?? '—',
                                  ),
                                  _ProfileDetailRow(
                                    label: 'Department',
                                    value: profile.departmentName ?? '—',
                                  ),
                                  _ProfileDetailRow(
                                    label: 'Designation',
                                    value: profile.designationName ?? '—',
                                  ),
                                  _ProfileDetailRow(
                                    label: 'Date of Joining',
                                    value:
                                        _formatDateLabel(profile.dateOfJoining),
                                  ),
                                  _ProfileDetailRow(
                                    label: 'Employment Type',
                                    value: profile.employmentType ?? '—',
                                  ),
                                  _ProfileDetailRow(
                                    label: 'Shift',
                                    value: profile.shiftName ?? '—',
                                  ),
                                  _ProfileDetailRow(
                                    label: 'Attendance Policy',
                                    value: profile.attendancePolicyName ?? '—',
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (hrmsEmp?.officePhone != null ||
                              hrmsEmp?.officeAddress != null ||
                              locationLine != null) ...[
                            const SizedBox(height: 14),
                            OmJayLeftAccentCard(
                              accentColor: AppColors.secoundPrimary,
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Office & Location',
                                      style: TextStyle(
                                        color: AppColors.secoundPrimary,
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    if (hrmsEmp?.officePhone != null)
                                      _ProfileDetailRow(
                                        label: 'Office Phone',
                                        value: hrmsEmp!.officePhone!,
                                      ),
                                    if (locationLine != null)
                                      _ProfileDetailRow(
                                        label: 'Location',
                                        value: locationLine,
                                      ),
                                    if (hrmsEmp?.officeAddress != null)
                                      _ProfileDetailRow(
                                        label: 'Office Address',
                                        value: hrmsEmp!.officeAddress!,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                        const SizedBox(height: 14),
                        OmJayLeftAccentCard(
                          accentColor: emp.embeddings.isEmpty
                              ? AppColors.primary
                              : AppColors.bookingStatusSettled,
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            leading: CircleAvatar(
                              backgroundColor: (emp.embeddings.isEmpty
                                      ? AppColors.primary
                                      : AppColors.bookingStatusSettled)
                                  .withValues(alpha: 0.12),
                              child: Icon(
                                emp.embeddings.isEmpty
                                    ? Icons.face_retouching_off
                                    : Icons.cloud_done_outlined,
                                color: emp.embeddings.isEmpty
                                    ? AppColors.primary
                                    : AppColors.bookingStatusSettled,
                              ),
                            ),
                            title: const Text(
                              'Face Embeddings',
                              style: TextStyle(
                                color: AppColors.secoundPrimary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Text(
                              emp.embeddings.isEmpty
                                  ? 'No embeddings stored'
                                  : '${emp.embeddings.length} angles saved (${emp.embeddings.keys.join(", ")})',
                              style: const TextStyle(
                                color: AppColors.darkBlack,
                                fontSize: 13,
                              ),
                            ),
                            trailing: emp.embeddings.isEmpty
                                ? FilledButton(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppColors.secoundPrimary,
                                      foregroundColor: AppColors.white,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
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
                                      }
                                    },
                                    child: const Text('Enroll'),
                                  )
                                : null,
                          ),
                        ),
                      ],
                    ),
    );
  }
}

class _ProfileDetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _ProfileDetailRow({
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.dullBlackColor,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 6,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: AppColors.black,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
