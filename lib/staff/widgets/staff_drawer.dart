import 'package:flutter/material.dart';
// import 'package:omjaycargo/assets/app_assets.dart';
import 'package:omjaycargo/assets/app_colors.dart';

import '../../common_widget/omjay_drawer_widgets.dart';
import '../../data/shared_preference.dart';
// import '../../helpers/helper.dart';
import '../../screen/login.dart' as app_login;
import '../models/employee.dart';
import '../models/hrms_profile.dart';
import '../screens/employees_screen.dart';
import '../screens/history_screen.dart';
import '../screens/leave_screen.dart';
import '../screens/payslip_screen.dart';
import '../screens/personal_expense_screen.dart';
import '../services/auth_service.dart';
import '../services/background_location_service.dart';
import 'staff_ui.dart';

/// Shared Stitch navigation drawer used by all Staff bottom-navigation screens.
class OmJayStaffDrawer extends StatelessWidget {
  static const Color _stitchDarkSheet = Color(0xFF1A222D);
  static const Color _stitchSurfaceContainer = Color(0xFFF4F6F5);
  static const Color _stitchNavyTint = Color(0xFFE9F1FF);
  static const Color _stitchOutlineVariant = Color(0xFFD9DDE2);

  final OmJayStaffNavTab activeTab;
  final AuthService? authService;
  final HrmsProfile? hrmsProfile;
  final Employee? employee;
  final String? staffName;
  final String? staffId;
  final String? email;
  final VoidCallback? onAttendanceTap;
  final VoidCallback? onLeaveTap;
  final VoidCallback? onExpensesTap;
  final VoidCallback? onPayslipsTap;
  final VoidCallback? onProfileTap;
  final Future<void> Function()? onLogoutTap;

  const OmJayStaffDrawer({
    super.key,
    this.activeTab = OmJayStaffNavTab.home,
    this.authService,
    this.hrmsProfile,
    this.employee,
    this.staffName,
    this.staffId,
    this.email,
    this.onAttendanceTap,
    this.onLeaveTap,
    this.onExpensesTap,
    this.onPayslipsTap,
    this.onProfileTap,
    this.onLogoutTap,
  });

  @override
  Widget build(BuildContext context) {
    final auth = authService ?? AuthService();
    final user = auth.currentUser;
    final prefName = PreferenceManager.getFirstName().trim();
    final resolvedName = (staffName != null && staffName!.trim().isNotEmpty)
        ? staffName!.trim()
        : (hrmsProfile?.displayName ??
            employee?.name ??
            user?.displayName ??
            (prefName.isNotEmpty ? prefName : 'Employee'));

    final prefHrmsId = PreferenceManager.getHrmsUserId();
    final prefUserId = PreferenceManager.getUserId();
    final resolvedStaffId = (staffId != null && staffId!.trim().isNotEmpty)
        ? staffId!.trim()
        : ((hrmsProfile?.user.id ?? 0) > 0
            ? hrmsProfile!.user.id.toString()
            : (employee?.uid.isNotEmpty == true
                ? employee!.uid
                : (employee?.id.isNotEmpty == true
                    ? employee!.id
                    : (user?.uid ??
                        (prefHrmsId > 0
                            ? prefHrmsId.toString()
                            : (prefUserId > 0
                                ? prefUserId.toString()
                                : ''))))));

    final resolvedEmail = (email != null && email!.trim().isNotEmpty)
        ? email!.trim()
        : (hrmsProfile?.displayEmail ??
            employee?.email ??
            user?.email ??
            PreferenceManager.getEmail().trim());
    final resolvedPhone = hrmsProfile?.phoneNumber ??
        employee?.mobileNo ??
        user?.mobileNo ??
        PreferenceManager.getPhoneNumber().trim();
    final empCode = hrmsProfile?.employeeCode;
    final idDisplay = (empCode != null && empCode.isNotEmpty)
        ? empCode
        : resolvedStaffId;
    final branch = hrmsProfile?.branchName;
    final department = hrmsProfile?.departmentName;
    final staffTypeLabel = hrmsProfile?.formattedStaffType;

    final drawerWidth = MediaQuery.sizeOf(context).width >= 380 ? 322.0 : 304.0;

    return Drawer(
      width: drawerWidth,
      backgroundColor: _stitchSurfaceContainer,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Upper Dark Staff Identity Header
          Container(
            color: _stitchDarkSheet,
            padding: EdgeInsets.fromLTRB(
              16,
              MediaQuery.paddingOf(context).top + 16,
              16,
              16,
            ),
            child: Row(
              children: [
                OmJayUserAvatar(
                  avatarUrl: hrmsProfile?.user.resolvedAvatarUrl,
                  radius: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        resolvedName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          height: 1.15,
                        ),
                      ),
                      if (idDisplay.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          idDisplay,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _stitchNavyTint,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                OmJayStitchHeaderCircleButton(
                  icon: Icons.close,
                  tooltip: 'Close menu',
                  onTap: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Expanded(
            child: SafeArea(
              top: false,
              left: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Staff Details Card
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: _stitchOutlineVariant),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.04),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          _StitchDrawerInfoRow(
                            icon: Icons.badge_outlined,
                            label: 'Name',
                            value: resolvedName,
                          ),
                          const SizedBox(height: 8),
                          _StitchDrawerInfoRow(
                            icon: Icons.credit_card_outlined,
                            label: 'Staff ID',
                            value: idDisplay,
                            valueColor: AppColors.secoundPrimary,
                            monospace: true,
                          ),
                          if (branch != null && branch.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            _StitchDrawerInfoRow(
                              icon: Icons.apartment_outlined,
                              label: 'Branch',
                              value: branch,
                            ),
                          ],
                          if (department != null && department.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            _StitchDrawerInfoRow(
                              icon: Icons.domain_outlined,
                              label: 'Department',
                              value: department,
                            ),
                          ],
                          if (staffTypeLabel != null) ...[
                            const SizedBox(height: 8),
                            _StitchDrawerInfoRow(
                              icon: hrmsProfile?.isFieldStaff == true
                                  ? Icons.directions_run
                                  : Icons.work_outline,
                              label: 'Staff Type',
                              value: staffTypeLabel,
                            ),
                          ],
                          if (resolvedPhone.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            _StitchDrawerInfoRow(
                              icon: Icons.call_outlined,
                              label: 'Phone',
                              value: resolvedPhone,
                            ),
                          ],
                          if (resolvedEmail.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            _StitchDrawerInfoRow(
                              icon: Icons.mail_outline,
                              label: 'Email',
                              value: resolvedEmail,
                              boldValue: false,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Drawer Navigation Links
                    _StitchDrawerNavItem(
                      icon: Icons.history,
                      title: 'Attendance History',
                      onTap: () {
                        Navigator.pop(context);
                        if (onAttendanceTap != null) {
                          onAttendanceTap!();
                        } else if (activeTab != OmJayStaffNavTab.attendance) {
                          Navigator.pushReplacement(
                            context,
                            omJayNoTransitionRoute(
                              (_) => HistoryScreen(
                                employeeId: resolvedStaffId.isNotEmpty
                                    ? resolvedStaffId
                                    : null,
                                authService: auth,
                              ),
                            ),
                          );
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    _StitchDrawerNavItem(
                      icon: Icons.calendar_month_outlined,
                      title: 'Leave & Leave History',
                      onTap: () {
                        final nav = Navigator.of(context);
                        nav.pop();
                        if (onLeaveTap != null) {
                          onLeaveTap!();
                        } else {
                          nav.push<void>(
                            MaterialPageRoute(
                              builder: (_) => LeaveScreen(
                                employeeId: resolvedStaffId.isNotEmpty
                                    ? resolvedStaffId
                                    : null,
                                email: resolvedEmail.isNotEmpty
                                    ? resolvedEmail
                                    : null,
                                authService: auth,
                              ),
                            ),
                          );
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    _StitchDrawerNavItem(
                      icon: Icons.receipt_long_outlined,
                      title: 'Personal Expenses',
                      onTap: () {
                        Navigator.pop(context);
                        if (onExpensesTap != null) {
                          onExpensesTap!();
                        } else if (activeTab != OmJayStaffNavTab.expenses) {
                          Navigator.pushReplacement(
                            context,
                            omJayNoTransitionRoute(
                              (_) => PersonalExpenseScreen(
                                employeeId: resolvedStaffId.isNotEmpty
                                    ? resolvedStaffId
                                    : null,
                                email: resolvedEmail.isNotEmpty
                                    ? resolvedEmail
                                    : null,
                                authService: auth,
                              ),
                            ),
                          );
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    _StitchDrawerNavItem(
                      icon: Icons.payments_outlined,
                      title: 'Payslips',
                      onTap: () {
                        final nav = Navigator.of(context);
                        nav.pop();
                        if (onPayslipsTap != null) {
                          onPayslipsTap!();
                        } else {
                          nav.push<void>(
                            MaterialPageRoute(
                              builder: (_) => PayslipScreen(
                                employeeId: resolvedStaffId.isNotEmpty
                                    ? resolvedStaffId
                                    : null,
                                authService: auth,
                              ),
                            ),
                          );
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    _StitchDrawerNavItem(
                      icon: Icons.person_outline,
                      title: 'My Profile & Face Data',
                      onTap: () {
                        Navigator.pop(context);
                        if (onProfileTap != null) {
                          onProfileTap!();
                        } else if (activeTab != OmJayStaffNavTab.profile) {
                          Navigator.pushReplacement(
                            context,
                            omJayNoTransitionRoute(
                              (_) => EmployeesScreen(
                                authService: auth,
                              ),
                            ),
                          );
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    _StitchDrawerNavItem(
                      icon: Icons.logout,
                      title: 'Log Out',
                      isDestructive: true,
                      onTap: () async {
                        final nav = Navigator.of(context);
                        final hostContext = nav.context;
                        nav.pop();
                        if (onLogoutTap != null) {
                          await onLogoutTap!();
                        } else {
                          final confirmed =
                              await showOmJayLogoutConfirmDialog(hostContext);
                          if (!confirmed || !hostContext.mounted) return;
                          await BackgroundLocationService.instance
                              .stopTracking();
                          await auth.signOut();
                          if (!hostContext.mounted) return;
                          nav.pushAndRemoveUntil(
                            MaterialPageRoute(
                              builder: (_) => app_login.LoginScreen(),
                            ),
                            (_) => false,
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StitchDrawerInfoRow extends StatelessWidget {
  static const Color _stitchNavyTint = Color(0xFFE9F1FF);
  static const Color _stitchTextBlack = Color(0xFF000000);
  static const Color _stitchTextMuted = Color(0xFF666666);

  final IconData icon;
  final String label;
  final String value;
  final Color valueColor;
  final bool monospace;
  final bool boldValue;

  const _StitchDrawerInfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor = _stitchTextBlack,
    this.monospace = false,
    this.boldValue = true,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: _stitchNavyTint,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            icon,
            size: 18,
            color: AppColors.secoundPrimary,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: const TextStyle(
            color: _stitchTextMuted,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: valueColor,
              fontSize: monospace ? 13 : (boldValue ? 13.5 : 13),
              fontWeight: boldValue ? FontWeight.bold : FontWeight.w500,
              letterSpacing: monospace ? 0.2 : 0,
              height: 1.2,
            ),
          ),
        ),
      ],
    );
  }
}

class _StitchDrawerNavItem extends StatelessWidget {
  static const Color _stitchDarkSheet = Color(0xFF1A222D);
  static const Color _stitchOutlineVariant = Color(0xFFD9DDE2);
  static const Color _stitchTextMuted = Color(0xFF666666);
  static const Color _stitchBrandRedTint = Color(0xFFFFEDEA);

  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final bool isDestructive;

  const _StitchDrawerNavItem({
    required this.icon,
    required this.title,
    required this.onTap,
    this.isDestructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final iconBg = isDestructive ? _stitchBrandRedTint : _stitchDarkSheet;
    final iconColor = isDestructive ? AppColors.errorColor : AppColors.white;
    final titleColor =
        isDestructive ? AppColors.errorColor : AppColors.secoundPrimary;

    return Material(
      color: AppColors.white,
      elevation: 0.5,
      shadowColor: Colors.black.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: _stitchOutlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  icon,
                  size: 18,
                  color: iconColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: titleColor,
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.chevron_right,
                size: 18,
                color: _stitchTextMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =========================================================================
// Old Staff Drawer UI kept commented for reference:
//
// class _OldOmJayStaffDrawer extends StatelessWidget {
//   @override
//   Widget build(BuildContext context) {
//     return Drawer(
//       backgroundColor: AppColors.white,
//       child: SafeArea(
//         child: LayoutBuilder(
//           builder: (context, constraints) {
//             return SingleChildScrollView(
//               child: ConstrainedBox(
//                 constraints: BoxConstraints(minHeight: constraints.maxHeight),
//                 child: IntrinsicHeight(
//                   child: Column(
//                     crossAxisAlignment: CrossAxisAlignment.start,
//                     children: [
//                       const SizedBox(height: 18),
//                       Center(
//                         child: OmJayDrawerLogo(
//                           logoUrl: Helper.resolveCompanyLogoUrl(
//                                 hrmsProfile?.companyLogo,
//                               ) ??
//                               Helper.resolveCompanyLogoUrl(
//                                 PreferenceManager.getCompanyLogo(),
//                               ),
//                         ),
//                       ),
//                       const SizedBox(height: 22),
//                       Padding(
//                         padding: const EdgeInsets.symmetric(horizontal: 18),
//                         child: Column(
//                           crossAxisAlignment: CrossAxisAlignment.start,
//                           children: [
//                             OmJayDrawerInfoRow(
//                               icon: Icons.contact_mail_outlined,
//                               label: 'Name :',
//                               value: resolvedName,
//                               labelWidth: 96,
//                             ),
//                             const SizedBox(height: 12),
//                             OmJayDrawerInfoRow(
//                               icon: Icons.badge_outlined,
//                               label: 'Staff ID :',
//                               value: (empCode != null && empCode.isNotEmpty)
//                                   ? empCode
//                                   : resolvedStaffId,
//                               labelWidth: 96,
//                             ),
//                             if (branch != null && branch.isNotEmpty) ...[
//                               const SizedBox(height: 12),
//                               OmJayDrawerInfoRow(
//                                 icon: Icons.business_outlined,
//                                 label: 'Branch :',
//                                 value: branch,
//                                 labelWidth: 96,
//                               ),
//                             ],
//                             if (department != null &&
//                                 department.isNotEmpty) ...[
//                               const SizedBox(height: 12),
//                               OmJayDrawerInfoRow(
//                                 icon: Icons.apartment_outlined,
//                                 label: 'Department :',
//                                 value: department,
//                                 labelWidth: 96,
//                               ),
//                             ],
//                             if (staffTypeLabel != null) ...[
//                               const SizedBox(height: 12),
//                               OmJayDrawerInfoRow(
//                                 icon: hrmsProfile?.isFieldStaff == true
//                                     ? Icons.directions_run
//                                     : Icons.badge_outlined,
//                                 label: 'Staff Type :',
//                                 value: staffTypeLabel,
//                                 labelWidth: 96,
//                               ),
//                             ],
//                             if (resolvedPhone.isNotEmpty) ...[
//                               const SizedBox(height: 12),
//                               OmJayDrawerInfoRow(
//                                 icon: Icons.phone_outlined,
//                                 label: 'Phone :',
//                                 value: resolvedPhone,
//                                 labelWidth: 96,
//                               ),
//                             ],
//                             if (resolvedEmail.isNotEmpty) ...[
//                               const SizedBox(height: 12),
//                               OmJayDrawerInfoRow(
//                                 icon: Icons.email_outlined,
//                                 label: 'Email :',
//                                 value: resolvedEmail,
//                                 labelWidth: 96,
//                               ),
//                             ],
//                           ],
//                         ),
//                       ),
//                       const Padding(
//                         padding:
//                             EdgeInsets.symmetric(horizontal: 14, vertical: 14),
//                         child: Divider(
//                           thickness: 1,
//                           height: 1,
//                           color: Colors.black54,
//                         ),
//                       ),
//                       OmJayDrawerMenuButton(
//                         icon: Icons.history,
//                         title: 'Attendance History',
//                         onTap: () {
//                           Navigator.pop(context);
//                           ...
//                         },
//                       ),
//                       OmJayDrawerMenuButton(
//                         icon: Icons.event_note_outlined,
//                         title: 'Leave & Leave History',
//                         onTap: () { ... },
//                       ),
//                       OmJayDrawerMenuButton(
//                         icon: Icons.receipt_long_outlined,
//                         title: 'Personal Expenses',
//                         onTap: () { ... },
//                       ),
//                       OmJayDrawerMenuButton(
//                         icon: Icons.payments_outlined,
//                         title: 'Payslips',
//                         onTap: () { ... },
//                       ),
//                       OmJayDrawerMenuButton(
//                         icon: Icons.person_outline,
//                         title: 'My Profile & Face Data',
//                         onTap: () { ... },
//                       ),
//                       OmJayDrawerMenuButton(
//                         icon: Icons.logout,
//                         assetPath: AppAssets.icLogOut,
//                         title: 'Log Out',
//                         onTap: () { ... },
//                       ),
//                       const Spacer(),
//                       const Padding(
//                         padding: EdgeInsets.only(top: 12),
//                         child: OmJayDrawerFooter(),
//                       ),
//                     ],
//                   ),
//                 ),
//               ),
//             );
//           },
//         ),
//       ),
//     );
//   }
// }
// =========================================================================
