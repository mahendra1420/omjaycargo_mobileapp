import 'dart:async';
import 'package:flutter/material.dart';
import 'package:omjaycargo/assets/app_assets.dart';
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/data/repository/app_setting_repository.dart';
import 'package:omjaycargo/data/shared_preference.dart';
import 'package:omjaycargo/helpers/screen_constant.dart';

import 'force_update_screen.dart';
import 'login.dart';

class SplashScreen extends StatefulWidget {
  final Duration delay;
  final AppSettingRepository? appSettingRepository;
  final Future<bool> Function(Uri uri)? storeUrlLauncher;

  const SplashScreen({
    super.key,
    this.delay = const Duration(seconds: 3),
    this.appSettingRepository,
    this.storeUrlLauncher,
  });

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _timer;
  final Completer<void> _delayCompleter = Completer<void>();

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.delay, () {
      if (!_delayCompleter.isCompleted) {
        _delayCompleter.complete();
      }
    });
    _startAppFlow();
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (!_delayCompleter.isCompleted) {
      _delayCompleter.complete();
    }
    super.dispose();
  }

  Future<void> _startAppFlow() async {
    final repository = widget.appSettingRepository ?? AppSettingRepository();
    final results = await Future.wait<dynamic>([
      _delayCompleter.future,
      repository.checkAppVersion(),
    ]);
    if (!mounted) return;

    final versionResult = results[1] as AppVersionCheckResult;
    if (versionResult.requiresForceUpdate) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => ForceUpdateScreen(
            versionInfo: versionResult,
            urlLauncher: widget.storeUrlLauncher,
          ),
        ),
      );
      return;
    }

    _navigateNext();
  }

  void _navigateNext() {
    if (!mounted) return;

    if (PreferenceManager.getIsUserLoggedIn() &&
        PreferenceManager.getUserId() > 0) {
      final userType = PreferenceManager.getUserType().trim().toLowerCase();
      if (userType == 'staff') {
        Navigator.pushReplacementNamed(context, AppScreen.staffHome);
        return;
      }
      Navigator.pushReplacementNamed(context, AppScreen.dashboard);
      return;
    }

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CustomerColors.white,
      body: SizedBox.expand(
        child: Image.asset(
          AppAssets.imgSplash,
          fit: BoxFit.cover,
        ),
      ),
    );
  }
}
