import 'package:flutter/material.dart';
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/common_widget/company_logo_image.dart';

/// Outlined rounded-square icon badge used across the OmJay Cargo drawer.
class OmJayDrawerIconBox extends StatelessWidget {
  final IconData? icon;
  final String? assetPath;

  const OmJayDrawerIconBox({
    super.key,
    this.icon,
    this.assetPath,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: CustomerColors.softBlueTint,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: CustomerColors.primaryBlue,
          width: 1.3,
        ),
      ),
      padding: const EdgeInsets.all(6),
      child: assetPath != null
          ? Image.asset(
              assetPath!,
              color: CustomerColors.primaryBlue,
              colorBlendMode: BlendMode.srcIn,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => Icon(
                icon ?? Icons.circle_outlined,
                color: CustomerColors.primaryBlue,
                size: 18,
              ),
            )
          : Icon(
              icon ?? Icons.circle_outlined,
              color: CustomerColors.primaryBlue,
              size: 18,
            ),
    );
  }
}

/// Top company logo banner inside navigation drawers.
class OmJayDrawerLogo extends StatelessWidget {
  final String? logoUrl;

  const OmJayDrawerLogo({super.key, this.logoUrl});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: CompanyLogoImage(
          logoUrl: logoUrl,
          maxHeight: 72,
          assetHeight: 64,
          loadingHeight: 64,
          assetErrorBuilder: (_, __, ___) => const Icon(
            Icons.local_shipping,
            size: 48,
            color: CustomerColors.primaryBlue,
          ),
        ),
      ),
    );
  }
}

/// Profile key-value row with a blue-bordered icon box, bold navy label,
/// and dark value text.
class OmJayDrawerInfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final double labelWidth;

  const OmJayDrawerInfoRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.labelWidth = 76,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        OmJayDrawerIconBox(icon: icon),
        const SizedBox(width: 12),
        SizedBox(
          width: labelWidth,
          child: Text(
            label,
            style: const TextStyle(
              color: CustomerColors.primaryBlue,
              fontSize: 14.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              color: CustomerColors.textBlack,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

/// Elevated white drawer menu card with blue-bordered icon box and bold navy title.
class OmJayDrawerMenuButton extends StatelessWidget {
  final IconData icon;
  final String? assetPath;
  final String title;
  final VoidCallback? onTap;

  const OmJayDrawerMenuButton({
    super.key,
    required this.icon,
    this.assetPath,
    required this.title,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
          decoration: BoxDecoration(
            color: CustomerColors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: CustomerColors.border),
            boxShadow: const [
              BoxShadow(
                color: CustomerColors.cardShadow,
                blurRadius: 10,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              OmJayDrawerIconBox(icon: icon, assetPath: assetPath),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                    color: CustomerColors.black,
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

/// Bottom courier partners banner inside navigation drawers.
class OmJayDrawerFooter extends StatelessWidget {
  const OmJayDrawerFooter({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Center(
        child: Image.asset(
          'assets/images/IMG_20251103_101032.png',
          height: 154,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => const Column(
            children: [
              Text(
                'Domestic & International Courier options',
                style: TextStyle(fontSize: 10, color: Colors.black87),
              ),
              SizedBox(height: 4),
              Text(
                '1 PLATFORM',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppColors.secoundPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared Yes / No confirmation dialog displayed before logging out.
Future<bool> showOmJayLogoutConfirmDialog(
  BuildContext context, {
  bool customerTheme = false,
}) async {
  final Color iconBgColor = customerTheme
      ? CustomerColors.softBlueTint
      : const Color(0xFFFFEDEA);
  final Color accentColor =
      customerTheme ? CustomerColors.primaryBlue : AppColors.errorColor;
  final Color cancelForeground =
      customerTheme ? CustomerColors.black : AppColors.secoundPrimary;
  final Color confirmBg =
      customerTheme ? CustomerColors.black : AppColors.errorColor;

  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        contentPadding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: iconBgColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.logout,
                color: accentColor,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Confirm Logout',
                style: TextStyle(
                  color: AppColors.black,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: const Text(
          'Are you sure you want to log out?',
          style: TextStyle(
            color: AppColors.darkBlack,
            fontSize: 14,
            height: 1.35,
          ),
        ),
        actions: [
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 42,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: cancelForeground,
                      side: const BorderSide(color: Color(0xFFD9DDE2)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    child: const Text(
                      'No',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 42,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: confirmBg,
                      foregroundColor: AppColors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    child: const Text(
                      'Yes',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
  return result == true;
}
