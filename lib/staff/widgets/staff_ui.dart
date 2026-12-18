import 'package:flutter/material.dart';
import 'package:omjaycargo/assets/app_assets.dart';
import 'package:omjaycargo/assets/app_colors.dart';

/// Outlined rounded-square icon button matching the Customer screens' AppBar style.
class OmJayIconBox extends StatelessWidget {
  final VoidCallback? onTap;
  final String? assetIcon;
  final IconData fallbackIcon;
  final Color borderColor;
  final Color iconColor;
  final String? tooltip;
  final EdgeInsetsGeometry margin;

  const OmJayIconBox({
    super.key,
    required this.onTap,
    required this.fallbackIcon,
    this.assetIcon,
    this.borderColor = AppColors.bookingStatusCompleted,
    this.iconColor = AppColors.primary,
    this.tooltip,
    this.margin = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    final box = GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        margin: margin,
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borderColor, width: 1.8),
        ),
        padding: const EdgeInsets.all(6),
        child: assetIcon != null
            ? Image.asset(
                assetIcon!,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) =>
                    Icon(fallbackIcon, size: 18, color: iconColor),
              )
            : Icon(fallbackIcon, size: 18, color: iconColor),
      ),
    );

    if (tooltip != null) {
      return Tooltip(message: tooltip!, child: box);
    }
    return box;
  }
}

/// Shared AppBar styled consistently with Customer sub-screens
/// (white canvas, centered bold `#015A91` title, outlined rounded-square controls).
PreferredSizeWidget omJayStaffAppBar(
  BuildContext context, {
  required String title,
  VoidCallback? onBack,
  List<Widget>? actions,
  PreferredSizeWidget? bottom,
}) {
  return AppBar(
    backgroundColor: AppColors.allScreenBGColor,
    foregroundColor: AppColors.bookingStatusCompleted,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    automaticallyImplyLeading: false,
    centerTitle: true,
    leadingWidth: 56,
    leading: Center(
      child: OmJayIconBox(
        onTap: onBack ?? () => Navigator.maybePop(context),
        assetIcon: AppAssets.icBackIcon,
        fallbackIcon: Icons.arrow_back,
        tooltip: 'Back',
        margin: const EdgeInsets.only(left: 10),
      ),
    ),
    title: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        title,
        maxLines: 1,
        style: const TextStyle(
          color: AppColors.bookingStatusCompleted,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
      ),
    ),
    actions: actions,
    bottom: bottom,
  );
}

/// Signature OmJay Cargo 2-tone tile (bottom accent strip + white inner card),
/// adapted from Customer `DashboardButton`.
class OmJayActionTile extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color accentColor;
  final Color iconColor;
  final VoidCallback? onTap;
  final String? badgeText;

  const OmJayActionTile({
    super.key,
    required this.title,
    required this.icon,
    required this.accentColor,
    this.iconColor = AppColors.primary,
    this.onTap,
    this.badgeText,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final effectiveAccent =
        enabled ? accentColor : AppColors.disableColor;
    final effectiveIconColor =
        enabled ? iconColor : Colors.grey.shade400;
    final effectiveTextColor =
        enabled ? AppColors.secoundPrimary : Colors.grey.shade500;

    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.72,
        child: Container(
          padding: const EdgeInsets.only(bottom: 4),
          decoration: BoxDecoration(
            color: effectiveAccent,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: effectiveIconColor.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, color: effectiveIconColor, size: 26),
                    ),
                    if (badgeText != null)
                      Positioned(
                        right: -6,
                        top: -4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: effectiveAccent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            badgeText!,
                            style: const TextStyle(
                              color: AppColors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: effectiveTextColor,
                    fontWeight: FontWeight.bold,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 2-tone OmJay Cargo bottom-accent card matching Customer `Dashboard` banner.
class OmJayBottomAccentCard extends StatelessWidget {
  final Widget child;
  final Color accentColor;
  final EdgeInsetsGeometry padding;

  const OmJayBottomAccentCard({
    super.key,
    required this.child,
    this.accentColor = AppColors.errorColor,
    this.padding = const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        color: accentColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: accentColor.withValues(alpha: 0.25),
            width: 1,
          ),
        ),
        child: child,
      ),
    );
  }
}

/// Left-strip bordered card matching Customer `CreditBillList` (`buildBillCard`).
class OmJayLeftAccentCard extends StatelessWidget {
  final Widget child;
  final Color accentColor;
  final EdgeInsetsGeometry margin;

  const OmJayLeftAccentCard({
    super.key,
    required this.child,
    this.accentColor = AppColors.secoundPrimary,
    this.margin = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: AppColors.white,
        border: Border.all(color: accentColor, width: 1.5),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.shade200,
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 8, color: accentColor),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

/// Bold navy label with superscript star matching Customer `ComplainScreen`.
Widget omJayFieldLabel(String label, {bool required = false}) {
  return RichText(
    text: TextSpan(
      children: [
        TextSpan(
          text: label,
          style: const TextStyle(
            color: AppColors.secoundPrimary,
            fontSize: 14.5,
            fontWeight: FontWeight.bold,
          ),
        ),
        if (required)
          WidgetSpan(
            alignment: PlaceholderAlignment.top,
            child: Transform.translate(
              offset: const Offset(2, -3),
              child: const Text(
                '*',
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

InputDecoration omJayInputDecoration({
  String? hintText,
  String? labelText,
  String? helperText,
  IconData? prefixIcon,
  Widget? suffixIcon,
}) {
  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    helperText: helperText,
    isDense: true,
    filled: true,
    fillColor: AppColors.white,
    prefixIcon: prefixIcon != null
        ? Icon(prefixIcon, color: AppColors.secoundPrimary, size: 20)
        : null,
    suffixIcon: suffixIcon,
    contentPadding: const EdgeInsets.symmetric(vertical: 13, horizontal: 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: AppColors.dividerColor),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: Colors.grey.shade400),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: AppColors.secoundPrimary, width: 1.8),
    ),
  );
}

ButtonStyle omJayPrimaryButtonStyle({Color color = AppColors.primary}) {
  return FilledButton.styleFrom(
    backgroundColor: color,
    foregroundColor: AppColors.white,
    minimumSize: const Size.fromHeight(50),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    textStyle: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
  );
}
