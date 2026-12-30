import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:omjaycargo/assets/app_assets.dart';
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/common_widget/company_logo_image.dart';
import 'package:omjaycargo/common_widget/omjay_drawer_widgets.dart';
import 'package:omjaycargo/data/controller/dashboard_controller.dart';
import 'package:omjaycargo/data/repository/app_setting_repository.dart';
import 'package:omjaycargo/helpers/helper.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/shared_preference.dart';
import '../generated/l10n.dart';
import '../helpers/screen_constant.dart';
import '../staff/services/auth_service.dart';
import 'login.dart';
import 'my_profile_screen.dart';

class Dashboard extends StatefulWidget {
  final Future<void> Function(String text)? shareTextOverride;
  final Future<bool> Function(Uri uri)? rateUrlLauncherOverride;

  const Dashboard({
    super.key,
    this.shareTextOverride,
    this.rateUrlLauncherOverride,
  });

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  static const MethodChannel _appActionsChannel =
      MethodChannel('com.omjaycargo.android/app_actions');
  static const String _playStoreUrl =
      'https://play.google.com/store/apps/details?id=${AppSettingRepository.defaultPackageName}';
  static const String _shareRecommendationText =
      'Let me recommend you this application\n\n$_playStoreUrl';

  final double buttonSize = 30;
  final DashboardController dashboardController = Get.put(DashboardController());
  String? businessName;
  String? agentCode;
  String? phoneNumber;
  String? email;

  @override
  void initState() {
    super.initState();
    _initDashboard();
  }

  void _initDashboard() async {
    final userId = PreferenceManager.getUserId();
    businessName = PreferenceManager.getFirstName();
    agentCode = PreferenceManager.getAgentCode();
    phoneNumber = PreferenceManager.getPhoneNumber();
    email = PreferenceManager.getEmail();
    if (userId != 0) {
      await dashboardController.dashboard(userId.toString());
    }
    if (mounted) {
      setState(() {});
    }
  }
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  Future<void> _shareApp() async {
    Navigator.pop(context);
    if (widget.shareTextOverride != null) {
      await widget.shareTextOverride!(_shareRecommendationText);
      return;
    }
    try {
      await _appActionsChannel.invokeMethod<bool>('shareText', {
        'subject': 'OmJay Cargo',
        'text': _shareRecommendationText,
      });
    } on MissingPluginException {
      await Clipboard.setData(
        const ClipboardData(text: _shareRecommendationText),
      );
      if (!mounted) return;
      Helper.showSnackBar('Share', 'App recommendation copied to clipboard');
    } catch (_) {
      if (!mounted) return;
      Helper.showSnackBar('Error', 'Unable to open share dialog');
    }
  }

  Future<void> _rateApp() async {
    Navigator.pop(context);
    final marketUri = Uri.parse(
      'market://details?id=${AppSettingRepository.defaultPackageName}',
    );
    final webUri = AppVersionCheckResult.buildStoreUri(
      AppSettingRepository.defaultPackageName,
    );

    if (widget.rateUrlLauncherOverride != null) {
      final launched = await widget.rateUrlLauncherOverride!(marketUri);
      if (!launched) {
        await widget.rateUrlLauncherOverride!(webUri);
      }
      return;
    }

    try {
      var launched = false;
      if (await canLaunchUrl(marketUri)) {
        launched = await launchUrl(
          marketUri,
          mode: LaunchMode.externalApplication,
        );
      }
      if (!launched) {
        if (await canLaunchUrl(webUri)) {
          launched = await launchUrl(
            webUri,
            mode: LaunchMode.externalApplication,
          );
        }
        if (!launched) {
          launched = await launchUrl(
            webUri,
            mode: LaunchMode.platformDefault,
          );
        }
      }
      if (!launched && mounted) {
        Helper.showSnackBar(
          'Error',
          'Could not open Play Store link',
          backgroundColor: AppColors.errorColor,
        );
      }
    } catch (_) {
      if (!mounted) return;
      Helper.showSnackBar(
        'Error',
        'Could not open Play Store link',
        backgroundColor: AppColors.errorColor,
      );
    }
  }

  Future<void> _handleLogout() async {
    if (_scaffoldKey.currentState?.isDrawerOpen == true) {
      Navigator.of(context).pop();
    }
    final confirmed = await showOmJayLogoutConfirmDialog(context);
    if (!confirmed || !mounted) return;
    await AuthService().signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => const LoginScreen(
          initialMessage: 'Logout successfully',
        ),
      ),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: _buildDrawer(context), // <- add this
      key: _scaffoldKey,
      backgroundColor: AppColors.allScreenBGColor,
      appBar: AppBar(
        automaticallyImplyLeading: false,

        backgroundColor: AppColors.allScreenBGColor,
        actions: [
          Builder(
            builder: (context) {
              return GestureDetector(
                onTap: () {
                  _scaffoldKey.currentState?.openDrawer();
                },
                child: Container(
                  width: buttonSize,
                  height: buttonSize,
                  margin: const EdgeInsets.only(left: 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppColors.bookingStatusCompleted),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(2.0),
                    child: Image.asset(AppAssets.icDrawer, height: 10, width: 10),
                  ),
                ),
              );
            },
          ),
          const Spacer(),
          Text(
            S.current.dashboard,
            style: const TextStyle(
              color: AppColors.bookingStatusCompleted,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const Spacer(),
          GestureDetector(
            onTap: _handleLogout,
            child: Container(
              width: buttonSize,
              height: buttonSize,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.bookingStatusCompleted),
              ),
              child: Padding(
                padding: const EdgeInsets.all(2.0),
                child: Image.asset(AppAssets.icLogOut, height: 10, width: 10),
              ),
            ),
          ),
        ],
      ),

      /// 🌀 Observe loading + data states
      body: Obx(() {
        if (dashboardController.isLoading.value) {
          return const Center(
            child: CircularProgressIndicator(color: Colors.red),
          );
        }

        if (dashboardController.dashBoardResponse.value == null) {
          return const Center(child: Text("No data found"));
        }

        return SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CompanyLogoImage(
                  logoUrl: _resolveDashboardLogoUrl(),
                  maxHeight: 110,
                  loadingHeight: 90,
                  networkPadding: const EdgeInsets.symmetric(horizontal: 24),
                ),
                Helper.verticalSpace(10),
                Text(
                  businessName ?? '',
                  style: const TextStyle(
                    color: AppColors.bookingStatusCompleted,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Helper.verticalSpace(2),
                Text(
                  "${S.current.account_code} ${agentCode ?? ''}",
                  style: const TextStyle(color: AppColors.primary, fontSize: 18),
                ),
                Helper.verticalSpace(20),
                Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: const BorderRadius.all(Radius.circular(10)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14.0),
                      child: Column(
                        children: [
                          GridView(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              mainAxisSpacing: 12,
                              crossAxisSpacing: 12,
                              childAspectRatio: 1,
                            ),
                            children: [
                              DashboardButton(
                                color: AppColors.errorColor,
                                title: S.current.booking_details,
                                count: dashboardController
                                    .dashBoardResponse.value?.data?.bookingDetails
                                    .toString(),
                                onTap: () {
                                  Navigator.of(context)
                                      .pushNamed(AppScreen.counterBookingList);
                                },
                              ),
                              DashboardButton(
                                color: AppColors.errorColor,
                                title: S.current.invoice,
                                count: dashboardController
                                    .dashBoardResponse.value?.data?.invoice
                                    .toString(),
                                onTap: () {
                                  Navigator.of(context)
                                      .pushNamed(AppScreen.creditBillList);
                                },
                              ),
                              DashboardButton(
                                color: AppColors.errorColor,
                                title: S.current.rate_calculator,
                                icon: Icons.calculate,
                                onTap: () {
                                  Navigator.of(context)
                                      .pushNamed(AppScreen.rateCalculator);
                                },
                              ),
                              DashboardButton(
                                color: AppColors.secoundPrimary,
                                title: S.current.account_ledger,
                                icon: Icons.account_balance_wallet,
                                onTap: () {
                                  Navigator.of(context)
                                      .pushNamed(AppScreen.accountLedgerScreen);
                                },
                              ),
                              DashboardButton(
                                color: AppColors.secoundPrimary,
                                title: S.current.complaint_service,
                                icon: Icons.report_problem,
                                onTap: () {
                                  Navigator.of(context)
                                      .pushNamed(AppScreen.complainHistory);
                                },
                              ),
                              DashboardButton(
                                color: AppColors.secoundPrimary,
                                title: S.current.service_availability,
                                icon: Icons.local_shipping,
                                onTap: () {
                                  Navigator.of(context).pushNamed(
                                      AppScreen.serviceAvailibilityScreen);
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          // Outstanding Amount
                          Container(
                            padding: EdgeInsets.only(bottom: 4),
                            decoration: BoxDecoration(
                              color: AppColors.errorColor,
                              borderRadius: BorderRadius.circular(16),

                            ),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                vertical: 12,
                                horizontal: 16,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),

                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2.0),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text(
                                      "Outstanding Amount",
                                      style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.secoundPrimary),
                                    ),
                                    Text(
                                      "₹${dashboardController.dashBoardResponse.value?.data?.outstandingAmt ?? ''}",
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.errorColor,
                                        fontSize: 26
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Helper.verticalSpace(10),

                Image.asset("assets/images/IMG_20251103_101032.png"),

              ],
            ),
            ),
          ),
        );
      }),
    );
  }

  String? _resolveDashboardLogoUrl() {
    final response = dashboardController.dashBoardResponse.value;
    if (response != null) {
      return response.data?.resolvedCompanyLogoUrl;
    }
    return Helper.resolveCompanyLogoUrl(PreferenceManager.getCompanyLogo());
  }

  Drawer _buildDrawer(BuildContext context) {
    final displayName = (businessName != null && businessName!.trim().isNotEmpty)
        ? businessName!.trim()
        : 'Customer';
    final displayPhone = (phoneNumber != null && phoneNumber!.trim().isNotEmpty)
        ? phoneNumber!.trim()
        : '—';
    final displayEmail = (email != null && email!.trim().isNotEmpty)
        ? email!.trim()
        : '—';

    return Drawer(
      backgroundColor: Colors.white,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 18),
                      Obx(
                        () => OmJayDrawerLogo(
                          logoUrl: _resolveDashboardLogoUrl(),
                        ),
                      ),
                      const SizedBox(height: 22),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            OmJayDrawerInfoRow(
                              icon: Icons.contact_mail_outlined,
                              label: 'Name :',
                              value: displayName,
                              labelWidth: 68,
                            ),
                            const SizedBox(height: 12),
                            OmJayDrawerInfoRow(
                              icon: Icons.phone_in_talk_outlined,
                              label: 'Phone :',
                              value: displayPhone,
                              labelWidth: 68,
                            ),
                            const SizedBox(height: 12),
                            OmJayDrawerInfoRow(
                              icon: Icons.mail_outline,
                              label: 'Email :',
                              value: displayEmail,
                              labelWidth: 68,
                            ),
                          ],
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        child: Divider(
                          thickness: 1,
                          color: Colors.black54,
                        ),
                      ),
                      OmJayDrawerMenuButton(
                        icon: Icons.person_outline,
                        title: 'My Profile',
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const MyProfileScreen(),
                            ),
                          );
                        },
                      ),
                      OmJayDrawerMenuButton(
                        icon: Icons.ios_share_outlined,
                        title: 'Share',
                        onTap: _shareApp,
                      ),
                      OmJayDrawerMenuButton(
                        icon: Icons.reviews_outlined,
                        title: 'Rate',
                        onTap: _rateApp,
                      ),
                      OmJayDrawerMenuButton(
                        icon: Icons.logout,
                        assetPath: AppAssets.icLogOut,
                        title: 'Log Out',
                        onTap: _handleLogout,
                      ),
                      const Spacer(),
                      const OmJayDrawerFooter(),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

}

class DashboardButton extends StatelessWidget {
  final String title;
  final String? count;
  final IconData? icon;
  final Color? color;
  final VoidCallback? onTap;

  const DashboardButton({
    super.key,
    required this.title,
    this.count,
    this.icon,
    this.onTap,
    this.color
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.only(bottom: 4),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(20),

        ),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),

          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [ if (count == null)
              Icon(icon, color: Colors.red, size: 28)
            else
              Text(
                count!,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: Colors.red,
                ),
              ),

              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12,color: AppColors.secoundPrimary, fontWeight: FontWeight.bold, ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
