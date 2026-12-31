import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:omjaycargo/assets/app_assets.dart';
import 'package:omjaycargo/assets/app_colors.dart';

/// Rounded-square icon action button for Customer AppBars and card actions.
///
/// When [darkSurface] is `true` (used on the `#1A222D` black AppBar), the icon
/// and asset tint render in crisp white on a translucent dark pill. When
/// `false` (used inside white cards/lists), it renders a blue-bordered white
/// tile with a blue-tinted icon.
class CustomerIconBox extends StatelessWidget {
  final VoidCallback? onTap;
  final String? assetIcon;
  final IconData fallbackIcon;
  final String? tooltip;
  final double size;
  final double iconSize;
  final EdgeInsetsGeometry margin;
  final bool darkSurface;

  const CustomerIconBox({
    super.key,
    required this.onTap,
    required this.fallbackIcon,
    this.assetIcon,
    this.tooltip,
    this.size = 34,
    this.iconSize = 18,
    this.margin = EdgeInsets.zero,
    this.darkSurface = true,
  });

  @override
  Widget build(BuildContext context) {
    final Color bgColor = darkSurface
        ? CustomerColors.white.withValues(alpha: 0.12)
        : CustomerColors.white;
    final Color borderColor = darkSurface
        ? CustomerColors.white.withValues(alpha: 0.28)
        : CustomerColors.primaryBlue;
    final Color iconColor =
        darkSurface ? CustomerColors.white : CustomerColors.primaryBlue;

    final box = GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        margin: margin,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: borderColor, width: 1.5),
        ),
        padding: const EdgeInsets.all(6),
        child: assetIcon != null
            ? Image.asset(
                assetIcon!,
                color: iconColor,
                colorBlendMode: BlendMode.srcIn,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => Icon(
                  fallbackIcon,
                  size: iconSize,
                  color: iconColor,
                ),
              )
            : Icon(
                fallbackIcon,
                size: iconSize,
                color: iconColor,
              ),
      ),
    );

    if (tooltip != null) {
      return Tooltip(message: tooltip!, child: box);
    }
    return box;
  }
}

/// Shared Customer UI AppBar in crisp Black (`#1A222D`), White, and Blue.
PreferredSizeWidget customerAppBar(
  BuildContext context, {
  required String title,
  VoidCallback? onBack,
  Widget? leading,
  List<Widget>? actions,
}) {
  return AppBar(
    backgroundColor: CustomerColors.black,
    foregroundColor: CustomerColors.white,
    surfaceTintColor: Colors.transparent,
    systemOverlayStyle: SystemUiOverlayStyle.light,
    elevation: 0,
    scrolledUnderElevation: 0,
    automaticallyImplyLeading: false,
    centerTitle: true,
    leadingWidth: 56,
    leading: leading ??
        Center(
          child: CustomerIconBox(
            onTap: onBack ?? () => Navigator.pop(context),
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
          color: CustomerColors.white,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
      ),
    ),
    actions: actions,
  );
}

/// Standard white elevated card decoration with crisp neutral border and
/// subtle blue-tinted shadow for Customer screens.
BoxDecoration customerCardDecoration({
  Color color = CustomerColors.white,
  double radius = 12,
  Color borderColor = CustomerColors.border,
  double borderWidth = 1,
}) {
  return BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: borderColor, width: borderWidth),
    boxShadow: const [
      BoxShadow(
        color: CustomerColors.cardShadow,
        blurRadius: 12,
        spreadRadius: 1,
        offset: Offset(0, 4),
      ),
    ],
  );
}
