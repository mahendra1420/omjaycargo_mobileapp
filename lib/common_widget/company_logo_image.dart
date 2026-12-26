import 'package:flutter/material.dart';
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/helpers/helper.dart';

/// Displays the logged-in company logo from [logoUrl] and falls back to the
/// bundled OmJay Cargo asset logo when unavailable or on network errors.
class CompanyLogoImage extends StatelessWidget {
  final String? logoUrl;
  final double? maxHeight;
  final double? assetHeight;
  final double loadingHeight;
  final EdgeInsetsGeometry networkPadding;
  final Widget Function(BuildContext, Object, StackTrace?)? assetErrorBuilder;

  const CompanyLogoImage({
    super.key,
    this.logoUrl,
    this.maxHeight,
    this.assetHeight,
    this.loadingHeight = 64,
    this.networkPadding = EdgeInsets.zero,
    this.assetErrorBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final fallbackLogo = Image.asset(
      'assets/images/img_logo.png',
      height: assetHeight,
      fit: BoxFit.contain,
      errorBuilder: assetErrorBuilder,
    );

    final resolvedUrl = Helper.resolveCompanyLogoUrl(logoUrl);
    if (resolvedUrl == null) {
      return fallbackLogo;
    }

    Widget networkImage = Image.network(
      resolvedUrl,
      fit: BoxFit.contain,
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) return child;
        return SizedBox(
          height: loadingHeight,
          child: const Center(
            child: CircularProgressIndicator(
              color: AppColors.secoundPrimary,
              strokeWidth: 2.5,
            ),
          ),
        );
      },
      errorBuilder: (_, __, ___) => fallbackLogo,
    );

    if (maxHeight != null) {
      networkImage = ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight!),
        child: networkImage,
      );
    }

    if (networkPadding != EdgeInsets.zero) {
      networkImage = Padding(
        padding: networkPadding,
        child: networkImage,
      );
    }

    return networkImage;
  }
}
