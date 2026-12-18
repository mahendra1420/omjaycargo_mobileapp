// lib/screens/register_screen.dart
//
// Online employee registration:
//  1. Collect Full Name, unique Employee ID, and Password.
//  2. Show biometric consent checkbox.
//  3. Capture 3 photos (front, slightly left, slightly right) via front camera.
//  4. Validate each photo has exactly one quality face and compute FaceNet
//     embeddings in memory; delete temp photos immediately.
//  5. Create Firebase Auth account + save employee profile & embeddings to
//     Cloud Firestore.

import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:omjaycargo/assets/app_colors.dart';

import '../models/employee.dart';
import '../services/auth_service.dart';
import '../services/camera_service.dart';
import '../services/face_match_service.dart';
import '../services/face_quality.dart';
import '../services/firestore_service.dart';
import '../services/image_utils.dart';
import '../widgets/face_guide_painter.dart';
import '../widgets/staff_ui.dart';

class RegisterScreen extends StatefulWidget {
  final bool keepCurrentSession;

  /// When provided, enrolls/updates face embeddings for this logged-in staff
  /// member directly without requiring a password.
  final Employee? existingEmployee;

  const RegisterScreen({
    super.key,
    this.keepCurrentSession = false,
    this.existingEmployee,
  });

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

enum _Step { form, consent, capturing, done }

class _RegisterScreenState extends State<RegisterScreen>
    with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _idCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();

  final _cameraService = CameraService();
  final _faceMatchService = FaceMatchService.instance;
  final _authService = AuthService();

  late final FaceDetector _faceDetector;

  _Step _step = _Step.form;
  bool _consentGiven = false;
  bool _obscurePassword = true;
  int _photoIndex = 0;

  static const List<String> _imageIds = ['front', 'left', 'right'];
  static const List<String> _photoLabels = [
    'Look straight at the camera',
    'Turn slightly LEFT',
    'Turn slightly RIGHT',
  ];

  final Map<String, List<double>> _capturedEmbeddings = {};
  String? _error;
  bool _busy = false;
  bool _cameraReady = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final existing = widget.existingEmployee;
    if (existing != null) {
      _nameCtrl.text = existing.name;
      _idCtrl.text = existing.id;
      _step = _Step.consent;
    }
    _faceDetector = FaceDetector(
      options: FaceDetectorOptions(
        enableClassification: true,
        performanceMode: FaceDetectorMode.accurate,
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _nameCtrl.dispose();
    _idCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    _faceDetector.close();
    _cameraService.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_step != _Step.capturing) return;

    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      if (mounted) setState(() => _cameraReady = false);
      _cameraService.dispose();
    } else if (state == AppLifecycleState.resumed) {
      _reinitCamera();
    }
  }

  Future<void> _initCameraForCapture() async {
    try {
      await _cameraService.initFrontCamera(preset: ResolutionPreset.high);
    } on CameraException {
      await _cameraService.initFrontCamera(preset: ResolutionPreset.medium);
    }
  }

  Future<void> _reinitCamera() async {
    try {
      await _initCameraForCapture();
      if (!mounted) return;
      setState(() {
        _cameraReady = true;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cameraReady = false;
        _error = e.toString();
      });
    }
  }

  // ─── Form step ────────────────────────────────────────────────────────────

  void _onFormSubmit() {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _error = null;
      _step = _Step.consent;
    });
  }

  // ─── Consent step ─────────────────────────────────────────────────────────

  Future<void> _onConsentContinue() async {
    if (!_consentGiven || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await _initCameraForCapture();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _cameraReady = true;
        _step = _Step.capturing;
      });
    } on CameraPermissionException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    } on NoFrontCameraException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Camera error: $e';
      });
    }
  }

  // ─── Capture & online save step ───────────────────────────────────────────

  Future<void> _capturePhoto() async {
    if (_busy || !_cameraReady) return;
    setState(() {
      _busy = true;
      _error = null;
    });

    String? tempPath;
    final employeeId = _idCtrl.text.trim();
    final employeeName = _nameCtrl.text.trim();

    try {
      final xFile = await _cameraService.takePicture();
      final capturedPath = xFile.path;
      tempPath = capturedPath;

      final prepared = await ImageUtils.prepareUprightImageFile(capturedPath);
      final inputImage = InputImage.fromFilePath(capturedPath);
      final faces = await _faceDetector.processImage(inputImage);

      if (faces.isEmpty) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _error = 'No face detected. Position your face clearly in the oval.';
        });
        return;
      }
      if (faces.length > 1) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _error = 'Multiple faces detected. Only one person should be in frame.';
        });
        return;
      }

      final face = faces.first;
      final qualityIssue = FaceQuality.evaluate(
        left: face.boundingBox.left,
        top: face.boundingBox.top,
        right: face.boundingBox.right,
        bottom: face.boundingBox.bottom,
        frameWidth: prepared.width.toDouble(),
        frameHeight: prepared.height.toDouble(),
        headYaw: face.headEulerAngleY,
        headRoll: face.headEulerAngleZ,
        leftEyeOpen: face.leftEyeOpenProbability,
        rightEyeOpen: face.rightEyeOpenProbability,
        checkFrontalYaw: _photoIndex == 0,
        requireEyesOpen: _photoIndex == 0,
      );
      if (qualityIssue != null) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _error = FaceQuality.messageFor(qualityIssue);
        });
        return;
      }

      final embedding = await _faceMatchService.extractEmbeddingFromImageBytes(
        imageBytes: prepared.bytes,
        faceBox: face.boundingBox,
      );

      _capturedEmbeddings[_imageIds[_photoIndex]] =
          FaceMatchService.l2Normalize(embedding);

      final nextIndex = _photoIndex + 1;
      if (nextIndex >= _imageIds.length) {
        final existing = widget.existingEmployee;
        if (existing != null) {
          await FirestoreService().saveEmployeeProfile(
            uid: existing.uid,
            employeeId: existing.id,
            name: employeeName.isNotEmpty ? employeeName : existing.name,
            embeddings: Map<String, List<double>>.from(_capturedEmbeddings),
          );
        } else {
          await _authService.registerEmployee(
            employeeId: employeeId,
            name: employeeName,
            password: _passwordCtrl.text,
            embeddings: Map<String, List<double>>.from(_capturedEmbeddings),
            keepCurrentSession: widget.keepCurrentSession,
          );
        }
        await _cameraService.dispose();

        if (!mounted) return;
        setState(() {
          _photoIndex = nextIndex;
          _cameraReady = false;
          _busy = false;
          _step = _Step.done;
        });
      } else {
        if (!mounted) return;
        setState(() {
          _photoIndex = nextIndex;
          _busy = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    } finally {
      if (tempPath != null) {
        await _deleteTempFile(tempPath);
      }
    }
  }

  Future<void> _deleteTempFile(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  Future<void> _cancelCapture() async {
    if (_busy) return;
    _capturedEmbeddings.clear();
    await _cameraService.dispose();
    if (mounted) Navigator.pop(context);
  }

  // ─── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step != _Step.capturing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step == _Step.capturing) {
          _cancelCapture();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.allScreenBGColor,
        appBar: omJayStaffAppBar(
          context,
          title: widget.existingEmployee != null
              ? 'Enroll Face Data'
              : 'Register Employee',
          onBack: _step == _Step.capturing
              ? _cancelCapture
              : () => Navigator.pop(context, _step == _Step.done),
        ),
        body: SafeArea(
          child: switch (_step) {
            _Step.form => _buildForm(),
            _Step.consent => _buildConsent(),
            _Step.capturing => _buildCapture(),
            _Step.done => _buildDone(),
          },
        ),
      ),
    );
  }

  Widget _buildForm() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Create Online Employee Account',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'You will use your Employee ID & Password to sign in, then verify your face to clock in.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 24),
            TextFormField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Full Name *',
                prefixIcon: Icon(Icons.person),
                border: OutlineInputBorder(),
              ),
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              validator: (v) {
                final trimmed = v?.trim() ?? '';
                if (trimmed.isEmpty) return 'Name is required';
                if (trimmed.length > 80) return 'Name must be under 80 characters';
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _idCtrl,
              decoration: const InputDecoration(
                labelText: 'Employee ID *',
                prefixIcon: Icon(Icons.badge),
                border: OutlineInputBorder(),
                hintText: 'Unique ID, e.g. EMP001',
              ),
              textInputAction: TextInputAction.next,
              validator: (v) {
                final trimmed = v?.trim() ?? '';
                if (trimmed.isEmpty) return 'Employee ID is required';
                if (!AuthService.isValidEmployeeId(trimmed)) {
                  return 'Use only letters, numbers, ".", "_", or "-" (max 32 chars)';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _passwordCtrl,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Password *',
                prefixIcon: const Icon(Icons.lock_outline),
                border: const OutlineInputBorder(),
                helperText: 'At least 6 characters',
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
              ),
              validator: (v) {
                if (v == null || v.isEmpty) return 'Password is required';
                if (v.length < 6) {
                  return 'Password must be at least 6 characters';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _confirmPasswordCtrl,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _onFormSubmit(),
              decoration: const InputDecoration(
                labelText: 'Confirm Password *',
                prefixIcon: Icon(Icons.lock_outline),
                border: OutlineInputBorder(),
              ),
              validator: (v) {
                if (v != _passwordCtrl.text) {
                  return 'Passwords do not match';
                }
                return null;
              },
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 28),
            FilledButton(
              onPressed: _busy ? null : _onFormSubmit,
              style: omJayPrimaryButtonStyle(),
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConsent() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: OmJayBottomAccentCard(
        accentColor: AppColors.secoundPrimary,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.privacy_tip_outlined,
              size: 64,
              color: AppColors.secoundPrimary,
            ),
            const SizedBox(height: 16),
            const Text(
              'Biometric Consent',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.secoundPrimary,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'This app will capture 3 photos to compute numeric face embeddings '
              '(without uploading raw photos) and store them securely for your '
              'staff profile linked to your Employee ID.\n\n'
              'You can delete your face data at any time from your Profile screen.',
              style: TextStyle(color: AppColors.darkBlack, height: 1.4),
            ),
            const SizedBox(height: 20),
            CheckboxListTile(
              value: _consentGiven,
              activeColor: AppColors.primary,
              onChanged: (v) => setState(() => _consentGiven = v ?? false),
              title: const Text(
                'I understand and consent to the above',
                style: TextStyle(
                  color: AppColors.secoundPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              controlAffinity: ListTileControlAffinity.leading,
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(color: AppColors.errorColor),
                textAlign: TextAlign.center,
              ),
            ],
            const Spacer(),
            FilledButton(
              onPressed: _consentGiven && !_busy ? _onConsentContinue : null,
              style: omJayPrimaryButtonStyle(),
              child: _busy
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.white,
                      ),
                    )
                  : const Text('Start Capture'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCapture() {
    final ctrl = _cameraService.controller;
    final isFinalStep = _photoIndex == _imageIds.length - 1;
    return Column(
      children: [
        LinearProgressIndicator(
          value: _photoIndex / _imageIds.length,
          color: AppColors.primary,
          backgroundColor: Colors.grey.shade300,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          child: Text(
            'Photo ${_photoIndex + 1} of ${_imageIds.length} — ${_photoLabels[_photoIndex]}',
            style: const TextStyle(
              color: AppColors.secoundPrimary,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: !_cameraReady || ctrl == null || !ctrl.value.isInitialized
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  )
                : Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: CameraPreview(
                        ctrl,
                        child: const CustomPaint(
                          painter: FaceGuidePainter(),
                        ),
                      ),
                    ),
                  ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              _error!,
              style: const TextStyle(color: AppColors.errorColor),
              textAlign: TextAlign.center,
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.secoundPrimary,
                  side: const BorderSide(color: AppColors.secoundPrimary),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: _busy ? null : _cancelCapture,
                icon: const Icon(Icons.cancel_outlined),
                label: const Text('Cancel'),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: (_busy || !_cameraReady) ? null : _capturePhoto,
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.white,
                        ),
                      )
                    : const Icon(Icons.camera_alt),
                label: Text(
                  _busy && isFinalStep ? 'Saving Online…' : 'Capture',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDone() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: OmJayBottomAccentCard(
          accentColor: AppColors.bookingStatusSettled,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.check_circle,
                size: 80,
                color: AppColors.bookingStatusSettled,
              ),
              const SizedBox(height: 16),
              Text(
                widget.existingEmployee != null
                    ? '${_nameCtrl.text.trim()} face data saved!'
                    : '${_nameCtrl.text.trim()} registered online!',
                style: const TextStyle(
                  color: AppColors.secoundPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Employee ID: ${_idCtrl.text.trim()}',
                style: const TextStyle(
                  color: AppColors.primary,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 28),
              FilledButton(
                style: omJayPrimaryButtonStyle(color: AppColors.secoundPrimary),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Done'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
