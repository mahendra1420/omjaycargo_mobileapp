import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

/// Fixed dark-header + scrollable middle-pane layout for Stitch staff screens
/// so only the list or detail cards scroll while the header and bottom nav stay
/// anchored.
class OmJayStitchFixedBody extends StatelessWidget {
  final Widget header;
  final Widget? pinnedSectionHeader;
  final Widget child;

  const OmJayStitchFixedBody({
    super.key,
    required this.header,
    this.pinnedSectionHeader,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          if (pinnedSectionHeader != null) pinnedSectionHeader!,
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// Pull-to-refresh scrollable pane for Stitch forms, profile sections, and
/// non-list states inside an [Expanded] viewport.
class OmJayStitchScrollPane extends StatelessWidget {
  final ScrollController? controller;
  final Future<void> Function() onRefresh;
  final EdgeInsetsGeometry padding;
  final Widget child;

  const OmJayStitchScrollPane({
    super.key,
    this.controller,
    required this.onRefresh,
    this.padding = const EdgeInsets.fromLTRB(16, 16, 16, 24),
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: onRefresh,
      child: SingleChildScrollView(
        controller: controller,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: padding,
        child: child,
      ),
    );
  }
}

/// Pull-to-refresh scrollable state container that centers [child] within the
/// remaining viewport space beneath an optional [topHeader] (such as a curved
/// hero card or filter controls), ideal for loaders, empty states, and errors.
class OmJayStitchCenteredPane extends StatelessWidget {
  final ScrollController? controller;
  final Future<void> Function() onRefresh;
  final Widget? topHeader;
  final EdgeInsetsGeometry padding;
  final Widget child;

  const OmJayStitchCenteredPane({
    super.key,
    this.controller,
    required this.onRefresh,
    this.topHeader,
    this.padding = const EdgeInsets.fromLTRB(16, 16, 16, 24),
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: onRefresh,
      child: CustomScrollView(
        controller: controller,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (topHeader != null) SliverToBoxAdapter(child: topHeader),
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: padding,
              child: Center(child: child),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pinned section header row above a scrollable Stitch list (e.g.
/// "RECENT LOGS" / "3 records").
class OmJayStitchSectionBar extends StatelessWidget {
  final String title;
  final String countLabel;
  final EdgeInsetsGeometry padding;

  const OmJayStitchSectionBar({
    super.key,
    required this.title,
    required this.countLabel,
    this.padding = const EdgeInsets.fromLTRB(20, 14, 20, 8),
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  title,
                  maxLines: 1,
                  style: const TextStyle(
                    color: AppColors.black,
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            countLabel,
            style: const TextStyle(
              color: AppColors.secoundPrimary,
              fontSize: 12,
              fontWeight: FontWeight.bold,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Pull-to-refresh [ListView.separated] pane inside an [Expanded] viewport so
/// only list cards scroll beneath a fixed header.
class OmJayStitchListPane extends StatelessWidget {
  final ScrollController? controller;
  final Future<void> Function() onRefresh;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final EdgeInsetsGeometry padding;
  final double separatorHeight;

  const OmJayStitchListPane({
    super.key,
    this.controller,
    required this.onRefresh,
    required this.itemCount,
    required this.itemBuilder,
    this.padding = const EdgeInsets.fromLTRB(16, 4, 16, 24),
    this.separatorHeight = 12,
  });

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: onRefresh,
      child: ListView.separated(
        controller: controller,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: padding,
        itemCount: itemCount,
        separatorBuilder: (_, __) => SizedBox(height: separatorHeight),
        itemBuilder: itemBuilder,
      ),
    );
  }
}

/// Active destination identifier for [OmJayStitchBottomNav].
enum OmJayStaffNavTab { home, attendance, expenses, profile, none }

/// Smoothly scrolls [controller] back to the top when already attached.
void omJayScrollToTop(ScrollController controller) {
  if (!controller.hasClients) return;
  controller.animateTo(
    0,
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOut,
  );
}

/// Instant transition route so bottom-navigation switches between standalone
/// screens never blink or slide the bottom bar.
Route<T> omJayNoTransitionRoute<T>(WidgetBuilder builder) {
  return PageRouteBuilder<T>(
    pageBuilder: (context, _, __) => builder(context),
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
  );
}

/// Shared Stitch bottom navigation bar across all staff screens with the fixed
/// 4 destinations: Home, Attendance, Expenses, and Profile.
class OmJayStitchBottomNav extends StatelessWidget {
  static const Color _darkSheet = Color(0xFF1A222D);
  static const Color _inactiveColor = Color(0xFF8E9BAE);
  static const Color _outlineVariant = Color(0xFFD9DDE2);

  final OmJayStaffNavTab activeTab;
  final VoidCallback onHomeTap;
  final VoidCallback onAttendanceTap;
  final VoidCallback onExpensesTap;
  final VoidCallback onProfileTap;

  const OmJayStitchBottomNav({
    super.key,
    required this.activeTab,
    required this.onHomeTap,
    required this.onAttendanceTap,
    required this.onExpensesTap,
    required this.onProfileTap,
  });

  @override
  Widget build(BuildContext context) {
    final items = <({
      OmJayStaffNavTab tab,
      IconData icon,
      IconData activeIcon,
      String label,
      VoidCallback onTap,
    })>[
      (
        tab: OmJayStaffNavTab.home,
        icon: Icons.home_outlined,
        activeIcon: Icons.home_rounded,
        label: 'Home',
        onTap: onHomeTap,
      ),
      (
        tab: OmJayStaffNavTab.attendance,
        icon: Icons.schedule,
        activeIcon: Icons.schedule,
        label: 'Attendance',
        onTap: onAttendanceTap,
      ),
      (
        tab: OmJayStaffNavTab.expenses,
        icon: Icons.receipt_long_outlined,
        activeIcon: Icons.receipt_long,
        label: 'Expenses',
        onTap: onExpensesTap,
      ),
      (
        tab: OmJayStaffNavTab.profile,
        icon: Icons.person_outline,
        activeIcon: Icons.person,
        label: 'Profile',
        onTap: onProfileTap,
      ),
    ];

    return Material(
      color: _darkSheet,
      child: Container(
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: _outlineVariant, width: 0.6),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: items.map((item) {
                final active = activeTab == item.tab;
                final color = active ? AppColors.white : _inactiveColor;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Material(
                      color: active
                          ? AppColors.secoundPrimary
                          : Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: active
                            ? BorderSide(
                                color: AppColors.white.withValues(alpha: 0.20),
                              )
                            : BorderSide.none,
                      ),
                      child: InkWell(
                        key: ValueKey(
                          'nav_item_${item.tab.name}_${active ? "active" : "inactive"}',
                        ),
                        borderRadius: BorderRadius.circular(12),
                        onTap: item.onTap,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 6,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                active ? item.activeIcon : item.icon,
                                size: 21,
                                color: color,
                              ),
                              const SizedBox(height: 2),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  item.label,
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: color,
                                    fontSize: 11.5,
                                    fontWeight: active
                                        ? FontWeight.bold
                                        : FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fixed dark Stitch top AppBar with an always-centered title/subtitle and
/// symmetric optional leading/trailing actions.
class OmJayStitchAppBar extends StatelessWidget {
  static const Color _darkSheet = Color(0xFF1A222D);
  static const Color _navyTint = Color(0xFFE9F1FF);

  final String title;
  final String subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTitleTap;

  const OmJayStitchAppBar({
    super.key,
    required this.title,
    required this.subtitle,
    this.leading,
    this.trailing,
    this.onTitleTap,
  });

  @override
  Widget build(BuildContext context) {
    final Widget? resolvedLeading =
        leading ?? (trailing != null ? const SizedBox(width: 36) : null);
    final Widget? resolvedTrailing =
        trailing ?? (leading != null ? const SizedBox(width: 36) : null);

    return Container(
      color: _darkSheet,
      padding: EdgeInsets.fromLTRB(
        16,
        MediaQuery.paddingOf(context).top + 12,
        16,
        12,
      ),
      child: Row(
        children: [
          if (resolvedLeading != null) ...[
            resolvedLeading,
            const SizedBox(width: 8),
          ],
          Expanded(
            child: GestureDetector(
              onTap: onTitleTap,
              behavior: HitTestBehavior.opaque,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: _navyTint,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (resolvedTrailing != null) ...[
            const SizedBox(width: 8),
            resolvedTrailing,
          ],
        ],
      ),
    );
  }
}

/// Translucent circular icon button placed inside [OmJayStitchAppBar].
class OmJayStitchHeaderCircleButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  const OmJayStitchHeaderCircleButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.white.withValues(alpha: 0.15),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(
              icon,
              color: AppColors.white,
              size: 19,
            ),
          ),
        ),
      ),
    );
  }
}

/// Circular drawer Menu button for [OmJayStitchAppBar].
///
/// Calls [onTap] when provided, or opens the nearest enclosing [Scaffold]
/// drawer via `Scaffold.maybeOf(context)?.openDrawer()`.
class OmJayStitchMenuButton extends StatelessWidget {
  final VoidCallback? onTap;

  const OmJayStitchMenuButton({super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    return OmJayStitchHeaderCircleButton(
      icon: Icons.menu,
      tooltip: 'Menu',
      onTap: onTap ?? () => Scaffold.maybeOf(context)?.openDrawer(),
    );
  }
}

/// Curved dark Stitch hero container that scrolls beneath [OmJayStitchAppBar].
class OmJayStitchHeroBand extends StatelessWidget {
  static const Color _darkSheet = Color(0xFF1A222D);

  final Widget? child;
  final EdgeInsetsGeometry padding;

  const OmJayStitchHeroBand({
    super.key,
    this.child,
    this.padding = const EdgeInsets.fromLTRB(16, 6, 16, 22),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: _darkSheet,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(30)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: padding,
      child: child ?? const SizedBox.shrink(),
    );
  }
}

/// Circular staff avatar showing [avatarUrl] when available and falling back
/// to [Icons.person].
class OmJayUserAvatar extends StatelessWidget {
  final String? avatarUrl;
  final double radius;
  final Color backgroundColor;
  final Color iconColor;

  const OmJayUserAvatar({
    super.key,
    this.avatarUrl,
    this.radius = 24,
    this.backgroundColor = AppColors.secoundPrimary,
    this.iconColor = AppColors.white,
  });

  @override
  Widget build(BuildContext context) {
    final size = radius * 2;
    final cleanUrl = avatarUrl?.trim();
    final fallback = Icon(
      Icons.person,
      size: radius,
      color: iconColor,
    );

    return CircleAvatar(
      radius: radius,
      backgroundColor: backgroundColor,
      child: (cleanUrl != null && cleanUrl.isNotEmpty)
          ? ClipOval(
              child: Image.network(
                cleanUrl,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => fallback,
              ),
            )
          : fallback,
    );
  }
}
