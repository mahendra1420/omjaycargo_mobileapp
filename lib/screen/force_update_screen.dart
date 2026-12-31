import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/data/repository/app_setting_repository.dart';
import 'package:omjaycargo/helpers/helper.dart';
import 'package:url_launcher/url_launcher.dart';

class ForceUpdateScreen extends StatefulWidget {
  final AppVersionCheckResult versionInfo;
  final Future<bool> Function(Uri uri)? urlLauncher;

  const ForceUpdateScreen({
    super.key,
    required this.versionInfo,
    this.urlLauncher,
  });

  @override
  State<ForceUpdateScreen> createState() => _ForceUpdateScreenState();
}

class _ForceUpdateScreenState extends State<ForceUpdateScreen> {
  bool _isLaunching = false;

  String get _title {
    final custom = widget.versionInfo.updateTitle?.trim() ?? '';
    return custom.isNotEmpty ? custom : 'New Update Available';
  }

  String get _message {
    final custom = widget.versionInfo.updateMessage?.trim() ?? '';
    return custom.isNotEmpty
        ? custom
        : 'A new version of OmJay Cargo is available. Please update the app to continue.';
  }

  String _formatVersionLabel(String? versionName, int? versionCode) {
    final name = (versionName ?? '').trim();
    if (name.isNotEmpty && versionCode != null) {
      return 'v$name ($versionCode)';
    }
    if (name.isNotEmpty) {
      return 'v$name';
    }
    if (versionCode != null) {
      return 'Build $versionCode';
    }
    return '-';
  }

  Future<void> _openStoreLink() async {
    if (_isLaunching) return;

    final packageName = widget.versionInfo.packageName.trim();
    if (packageName.isEmpty) {
      Helper.showSnackBar(
        'Error',
        'Package name is unavailable',
        backgroundColor: CustomerColors.black,
      );
      return;
    }

    final uri = widget.versionInfo.storeUri;
    setState(() => _isLaunching = true);

    try {
      bool launched = false;
      final customLauncher = widget.urlLauncher;
      if (customLauncher != null) {
        launched = await customLauncher(uri);
      } else {
        if (await canLaunchUrl(uri)) {
          launched = await launchUrl(
            uri,
            mode: LaunchMode.externalApplication,
          );
        }
        if (!launched) {
          launched = await launchUrl(
            uri,
            mode: LaunchMode.platformDefault,
          );
        }
      }

      if (!launched && mounted) {
        Helper.showSnackBar(
          'Error',
          'Could not open the app store link',
          backgroundColor: CustomerColors.black,
        );
      }
    } catch (e) {
      if (mounted) {
        Helper.showSnackBar(
          'Error',
          'Could not open the app store link',
          backgroundColor: CustomerColors.black,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLaunching = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentVersionLabel = _formatVersionLabel(
      widget.versionInfo.installedVersionName,
      widget.versionInfo.installedVersionCode,
    );
    final latestVersionLabel = _formatVersionLabel(
      widget.versionInfo.latestVersionName,
      widget.versionInfo.latestVersionCode,
    );

    return PopScope(
      canPop: false,
      child: Scaffold(
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [
                CustomerColors.white,
                Color(0xFFF4F8FC),
                CustomerColors.softBlueTint,
              ],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 24,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: math.max(0.0, constraints.maxHeight - 48),
                    ),
                    child: IntrinsicHeight(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const SizedBox(height: 12),
                          Image.asset(
                            'assets/images/img_logo.png',
                            height: 60,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => const Text(
                              'OmJay Cargo',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: CustomerColors.primaryBlue,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Container(
                            width: 132,
                            height: 132,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: CustomerColors.primaryBlue
                                  .withValues(alpha: 0.1),
                            ),
                            child: Center(
                              child: Container(
                                width: 92,
                                height: 92,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: CustomerColors.black
                                      .withValues(alpha: 0.08),
                                ),
                                child: const Icon(
                                  Icons.system_update_rounded,
                                  size: 48,
                                  color: CustomerColors.primaryBlue,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 28),
                          Text(
                            _title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.bold,
                              color: CustomerColors.textBlack,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _message,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 15,
                              height: 1.5,
                              color: CustomerColors.darkText,
                            ),
                          ),
                          const SizedBox(height: 28),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 16,
                            ),
                            decoration: BoxDecoration(
                              color: CustomerColors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: CustomerColors.border,
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: CustomerColors.cardShadow,
                                  blurRadius: 14,
                                  offset: Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _VersionColumn(
                                    label: 'Installed Version',
                                    value: currentVersionLabel,
                                    valueColor: CustomerColors.mutedText,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: const BoxDecoration(
                                    color: CustomerColors.softBlueTint,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 18,
                                    color: CustomerColors.primaryBlue,
                                  ),
                                ),
                                Expanded(
                                  child: _VersionColumn(
                                    label: 'Required Version',
                                    value: latestVersionLabel,
                                    valueColor: CustomerColors.primaryBlue,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Spacer(),
                          const SizedBox(height: 24),
                          SizedBox(
                            width: double.infinity,
                            height: 54,
                            child: ElevatedButton.icon(
                              onPressed: _isLaunching ? null : _openStoreLink,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: CustomerColors.primaryBlue,
                                foregroundColor: CustomerColors.white,
                                elevation: 2,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: _isLaunching
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: CustomerColors.white,
                                      ),
                                    )
                                  : const Icon(Icons.open_in_new_rounded),
                              label: Text(
                                _isLaunching ? 'Opening Store...' : 'Update Now',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Please update to continue using OmJay Cargo',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: CustomerColors.mutedText
                                  .withValues(alpha: 0.9),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _VersionColumn extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;

  const _VersionColumn({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 12,
            color: CustomerColors.mutedText,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: valueColor,
          ),
        ),
      ],
    );
  }
}
