import 'package:flutter/material.dart';
import 'package:omjaycargo/assets/app_colors.dart';

import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'services/auth_service.dart';
import 'services/face_match_service.dart';
import 'services/spoof_detector_service.dart';

/// Entry wrapper for the Staff Attendance module launched after login when
/// `data.type == "staff"`. Initializes the face-match and anti-spoof engines
/// before rendering [HomeScreen].
class StaffModuleScreen extends StatefulWidget {
  final Widget? homeOverride;

  const StaffModuleScreen({super.key, this.homeOverride});

  @override
  State<StaffModuleScreen> createState() => _StaffModuleScreenState();
}

class _StaffModuleScreenState extends State<StaffModuleScreen> {
  bool _initializing = true;
  String? _faceInitError;

  @override
  void initState() {
    super.initState();
    _initEngines();
  }

  Future<void> _initEngines() async {
    String? faceError;
    try {
      await FaceMatchService.instance.init();
    } catch (e) {
      faceError = e.toString();
    }

    // Missing anti-spoof model asset is surfaced cleanly on ClockInScreen.
    try {
      await SpoofDetectorService.instance.init();
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _faceInitError = faceError;
      _initializing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.homeOverride != null) return widget.homeOverride!;
    if (_initializing) {
      return const Scaffold(
        backgroundColor: AppColors.allScreenBGColor,
        body: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    if (AuthService().currentUser == null) {
      return LoginScreen(
        faceEngineError: _faceInitError,
        onRetryFaceEngine: _initEngines,
      );
    }

    return HomeScreen(initialError: _faceInitError);
  }
}

class FaceClockInApp extends StatelessWidget {
  final Widget? homeOverride;

  const FaceClockInApp({super.key, this.homeOverride});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OmJay Cargo Staff',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        scaffoldBackgroundColor: AppColors.allScreenBGColor,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.secoundPrimary,
          primary: AppColors.secoundPrimary,
          secondary: AppColors.primary,
        ),
        useMaterial3: true,
      ),
      home: StaffModuleScreen(homeOverride: homeOverride),
    );
  }
}
