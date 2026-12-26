// lib/screens/clock_in_screen.dart
//
// Online 1:1 Passive Liveness + Face Match Clock-In:
//  1. Loads the logged-in employee's profile and FaceNet embeddings from Cloud
//     Firestore (and ensures the anti-spoof TFLite model is ready).
//  2. Opens the front camera with an oval guide and runs silent PASSIVE
//     liveness detection (no blink, no smile, no head turn):
//     - Enforces >=25% face width so phone screens must be held close.
//     - Runs MiniFASNet TFLite anti-spoofing off the UI thread across ~1.5s
//       (~12 frames), plus micro-movement and anti-swap tracking guards.
//  3. Pre-computes the first good frame's FaceNet embedding, checks consistency
//     against the last good frame (>= 0.60), and matches the best frame 1:1
//     against Firestore embeddings (>= 0.70).
//  4. Writes at most one daily clock-in in Cloud Firestore (unless
//     [testMatchOnly] is true).

import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:omjaycargo/assets/app_colors.dart';

import '../models/employee.dart';
import '../services/auth_service.dart';
import '../services/camera_service.dart';
import '../services/face_match_service.dart';
import '../services/firestore_service.dart';
import '../services/liveness_service.dart';
import '../services/spoof_detector_service.dart';
import '../widgets/face_guide_painter.dart';
import '../widgets/staff_ui.dart';

enum AttendanceAction { clockIn, clockOut }

enum _ClockState {
  loadingProfile,
  initialisingCamera,
  permissionDenied,
  noCamera,
  scanning,
  verifying,
  matched,
  alreadyClockedIn,
  notClockedIn,
  noMatch,
  spoofBlocked,
  timedOut,
  error,
}

class ClockInScreen extends StatefulWidget {
  final Employee? initialEmployee;
  final AuthService? authService;
  final FirestoreService? firestoreService;
  final FaceMatchService? faceMatchService;
  final SpoofDetector? spoofDetector;
  final LivenessConfig config;
  final AttendanceAction action;

  /// When true, performs repeated 1:1 live face verification with score
  /// feedback without creating/blocking on a daily Firestore clock-in record.
  final bool testMatchOnly;

  const ClockInScreen({
    super.key,
    this.initialEmployee,
    this.authService,
    this.firestoreService,
    this.faceMatchService,
    this.spoofDetector,
    this.config = LivenessConfig.defaults,
    this.action = AttendanceAction.clockIn,
    this.testMatchOnly = false,
  });

  @override
  State<ClockInScreen> createState() => _ClockInScreenState();
}

class _ClockInScreenState extends State<ClockInScreen>
    with WidgetsBindingObserver {
  final _camera = CameraService();
  late final LivenessService _faceStream;
  late final AuthService _auth;
  late final FirestoreService _firestore;
  late final FaceMatchService _faceMatch;
  late final SpoofDetector _spoofDetector;

  _ClockState _state = _ClockState.loadingProfile;
  FaceQualityIssue? _qualityIssue;
  PassiveLivenessFailureReason? _resetReason;
  int _faceCount = 0;
  int _collectedCount = 0;
  double _livenessProgress = 0.0;
  bool _handlingVerified = false;
  bool _isDisposed = false;
  late bool _testMatchOnly;

  Timer? _timeoutTimer;
  late int _secondsLeft;

  Employee? _targetEmployee;
  List<List<double>> _targetEmbeddings = const [];
  List<double>? _targetCentroid;

  FaceFrameSnapshot? _firstCapturedSnapshot;
  Future<List<double>>? _firstEmbFuture;

  double? _matchScore;
  double? _spoofScore;
  String? _matchedName;
  String? _matchedId;
  DateTime? _clockedAt;
  int? _verifyDurationMs;
  String? _errorMessage;
  String? _noMatchMessage;
  String? _actionMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _spoofDetector = widget.spoofDetector ?? SpoofDetectorService.instance;
    _faceStream = LivenessService(
      spoofDetector: _spoofDetector,
      config: widget.config,
    );
    _auth = widget.authService ?? AuthService();
    _firestore = widget.firestoreService ?? FirestoreService();
    _faceMatch = widget.faceMatchService ?? FaceMatchService.instance;
    _testMatchOnly = widget.testMatchOnly;
    _secondsLeft = widget.config.scanTimeoutSeconds;

    _loadTargetEmployeeAndStart();
  }

  @override
  void dispose() {
    _isDisposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _cancelTimeout();
    _camera.dispose();
    _faceStream.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _cancelTimeout();
      _camera.dispose();
    } else if (state == AppLifecycleState.resumed &&
        (_state == _ClockState.scanning || _state == _ClockState.verifying) &&
        _targetEmployee != null) {
      _initCameraAndScan();
    }
  }

  // ─── Step 1: Load logged-in employee & ensure anti-spoof model ready ───────

  Future<void> _loadTargetEmployeeAndStart() async {
    setState(() {
      _state = _ClockState.loadingProfile;
      _errorMessage = null;
    });

    try {
      Employee? emp = widget.initialEmployee;
      if (emp == null) {
        final user = _auth.currentUser;
        if (user == null) {
          if (!mounted) return;
          setState(() {
            _errorMessage = 'You must be signed in to clock in.';
            _state = _ClockState.error;
          });
          return;
        }
        emp = await _firestore.getEmployeeByUid(user.uid);
      }

      if (!mounted || _isDisposed) return;

      if (emp == null) {
        setState(() {
          _errorMessage =
              'No employee profile found in Firestore for your account.';
          _state = _ClockState.error;
        });
        return;
      }

      final embeddings = emp.embeddingList
          .map(FaceMatchService.l2Normalize)
          .toList(growable: false);
      if (embeddings.isEmpty) {
        setState(() {
          _errorMessage =
              'Employee "${emp!.name}" (${emp.id}) has no registered face embeddings.';
          _state = _ClockState.error;
        });
        return;
      }

      if (!_spoofDetector.isInitialized || !_spoofDetector.isModelAvailable) {
        await _spoofDetector.init(modelAsset: widget.config.spoofModelAsset);
      }
      if (!mounted || _isDisposed) return;

      if (!_spoofDetector.isModelAvailable) {
        setState(() {
          _errorMessage = _spoofDetector.initError ??
              SpoofModelMissingException(widget.config.spoofModelAsset).message;
          _state = _ClockState.error;
        });
        return;
      }

      _targetEmployee = emp;
      _targetEmbeddings = embeddings;
      _targetCentroid = FaceMatchService.computeCentroid(embeddings);

      await _initCameraAndScan();
    } catch (e) {
      if (!mounted || _isDisposed) return;
      setState(() {
        _errorMessage = 'Failed to load online employee data: $e';
        _state = _ClockState.error;
      });
    }
  }

  // ─── Step 2: Camera + Silent Passive Liveness Scan ─────────────────────────

  Future<void> _initCameraAndScan() async {
    if (_isDisposed || _targetEmployee == null) return;
    setState(() {
      _state = _ClockState.initialisingCamera;
      _errorMessage = null;
      _noMatchMessage = null;
      _qualityIssue = null;
      _resetReason = null;
      _matchScore = null;
      _spoofScore = null;
      _collectedCount = 0;
      _livenessProgress = 0.0;
      _handlingVerified = false;
      _firstCapturedSnapshot = null;
      _firstEmbFuture = null;
    });

    try {
      try {
        await _camera.initFrontCamera(preset: ResolutionPreset.medium);
      } on CameraException {
        await _camera.initFrontCamera(preset: ResolutionPreset.low);
      }
    } on CameraPermissionException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message;
        _state = _ClockState.permissionDenied;
      });
      return;
    } on NoFrontCameraException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message;
        _state = _ClockState.noCamera;
      });
      return;
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Camera error: $e';
        _state = _ClockState.error;
      });
      return;
    }

    if (!mounted || _isDisposed) return;
    await _startPassiveScan();
  }

  Future<void> _startPassiveScan() async {
    _faceStream.resetPassiveLiveness();
    _handlingVerified = false;
    _firstCapturedSnapshot = null;
    _firstEmbFuture = null;

    setState(() {
      _state = _ClockState.scanning;
      _qualityIssue = null;
      _resetReason = null;
      _faceCount = 0;
      _collectedCount = 0;
      _livenessProgress = 0.0;
      _secondsLeft = widget.config.scanTimeoutSeconds;
    });

    _startTimeout();

    try {
      await _camera.startImageStream((inputImage, liveFrame) {
        if (_isDisposed || _handlingVerified || _state != _ClockState.scanning) {
          return;
        }

        _faceStream.processPassiveLivenessFrame(
          inputImage,
          liveFrame,
          onFirstGoodCaptured: _onFirstGoodCaptured,
          onResult: (update) {
            if (!mounted ||
                _isDisposed ||
                _handlingVerified ||
                _state != _ClockState.scanning) {
              return;
            }

            final step = update.step;
            if (step.resetReason != null) {
              _firstCapturedSnapshot = null;
              _firstEmbFuture = null;
            }

            setState(() {
              _faceCount = update.faces.length;
              _qualityIssue = update.qualityIssue;
              _resetReason = step.resetReason;
              _collectedCount = step.collectedCount;
              _livenessProgress = step.progress;
            });

            final result = step.result;
            if (result != null) {
              _handlingVerified = true;
              if (result.passed) {
                _onPassiveLivenessPassed(
                  firstSnapshot: update.firstGoodSnapshot,
                  bestSnapshot: update.bestSnapshot,
                  lastSnapshot: update.lastGoodSnapshot,
                  result: result,
                );
              } else {
                _onPassiveLivenessFailed(result);
              }
            }
          },
          onError: (e) {
            if (!mounted || _isDisposed || _handlingVerified) return;
            _cancelTimeout();
            _camera.stopImageStream();
            setState(() {
              _errorMessage = e is SpoofModelMissingException
                  ? e.message
                  : 'Face verification error: $e';
              _state = _ClockState.error;
            });
          },
        );
      });
    } catch (e) {
      _cancelTimeout();
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Camera stream error: $e';
        _state = _ClockState.error;
      });
    }
  }

  void _onFirstGoodCaptured(FaceFrameSnapshot firstSnapshot) {
    _firstCapturedSnapshot = firstSnapshot;
    _firstEmbFuture = _faceMatch.extractEmbeddingFromLiveFrame(
      frame: firstSnapshot.frame,
      faceBox: firstSnapshot.face.boundingBox,
    );
  }

  void _startTimeout() {
    _cancelTimeout();
    _timeoutTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _state != _ClockState.scanning) {
        t.cancel();
        return;
      }
      if (_secondsLeft <= 1) {
        t.cancel();
        _onTimeout();
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  void _cancelTimeout() {
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
  }

  // ─── Step 3: Anti-Swap Cross-Check & 1:1 Face Verification ─────────────────

  Future<void> _onPassiveLivenessFailed(PassiveLivenessResult result) async {
    _cancelTimeout();
    await _camera.stopImageStream();
    if (!mounted || _isDisposed) return;

    setState(() {
      _spoofScore = result.spoofScore;
      if (result.failureReason == PassiveLivenessFailureReason.spoofDetected) {
        _state = _ClockState.spoofBlocked;
      } else {
        _state = _ClockState.timedOut;
      }
    });
  }

  Future<void> _onPassiveLivenessPassed({
    required FaceFrameSnapshot? firstSnapshot,
    required FaceFrameSnapshot? bestSnapshot,
    required FaceFrameSnapshot? lastSnapshot,
    required PassiveLivenessResult result,
  }) async {
    _cancelTimeout();
    final target = _targetEmployee;
    final uid = target?.uid ?? _auth.currentUser?.uid;
    if (target == null || uid == null || _targetEmbeddings.isEmpty) {
      await _camera.stopImageStream();
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Missing employee profile or embeddings.';
        _state = _ClockState.error;
      });
      return;
    }

    setState(() {
      _spoofScore = result.spoofScore;
      _state = _ClockState.verifying;
    });
    final stopwatch = Stopwatch()..start();

    final stopCameraFuture = _camera.stopImageStream();

    try {
      final Future<List<double>?> firstFuture = _firstEmbFuture != null
          ? _firstEmbFuture!.then<List<double>?>((v) => v, onError: (_) => null)
          : firstSnapshot != null
              ? _faceMatch
                  .extractEmbeddingFromLiveFrame(
                    frame: firstSnapshot.frame,
                    faceBox: firstSnapshot.face.boundingBox,
                  )
                  .then<List<double>?>((v) => v, onError: (_) => null)
              : Future<List<double>?>.value(null);

      final bool lastSameAsFirst = lastSnapshot != null &&
          (identical(lastSnapshot, _firstCapturedSnapshot) ||
              identical(lastSnapshot, firstSnapshot));
      final Future<List<double>?> lastFuture = lastSnapshot == null
          ? Future<List<double>?>.value(null)
          : lastSameAsFirst
              ? firstFuture
              : _faceMatch
                  .extractEmbeddingFromLiveFrame(
                    frame: lastSnapshot.frame,
                    faceBox: lastSnapshot.face.boundingBox,
                  )
                  .then<List<double>?>((v) => v, onError: (_) => null);

      final bool bestSameAsFirst = bestSnapshot != null &&
          (identical(bestSnapshot, _firstCapturedSnapshot) ||
              identical(bestSnapshot, firstSnapshot));
      final bool bestSameAsLast =
          bestSnapshot != null && identical(bestSnapshot, lastSnapshot);
      final Future<List<double>?> bestFuture = bestSnapshot == null
          ? Future<List<double>?>.value(null)
          : bestSameAsFirst
              ? firstFuture
              : bestSameAsLast
                  ? lastFuture
                  : _faceMatch
                      .extractEmbeddingFromLiveFrame(
                        frame: bestSnapshot.frame,
                        faceBox: bestSnapshot.face.boundingBox,
                      )
                      .then<List<double>?>((v) => v, onError: (_) => null);

      final results = await Future.wait<Object?>([
        firstFuture,
        lastFuture,
        bestFuture,
        stopCameraFuture,
      ]);
      stopwatch.stop();
      if (!mounted || _isDisposed) return;

      final firstEmb = results[0] as List<double>?;
      final lastEmb = results[1] as List<double>?;
      final bestEmb = results[2] as List<double>?;

      final probeEmb = bestEmb ?? firstEmb ?? lastEmb;
      if (probeEmb == null) {
        setState(() {
          _noMatchMessage =
              'Could not extract a clear face frame. Please retry.';
          _state = _ClockState.noMatch;
        });
        return;
      }

      // Cross-check first and last frames to confirm the same live person
      // remained in frame throughout passive liveness collection.
      if (firstEmb != null && lastEmb != null) {
        final consistency =
            FaceMatchService.cosineSimilarity(firstEmb, lastEmb);
        if (consistency < widget.config.samePersonSimilarityThreshold) {
          setState(() {
            _noMatchMessage =
                'Face changed during live verification. Keep your own live face in frame and retry.';
            _state = _ClockState.noMatch;
          });
          return;
        }
      }

      final score = FaceMatchService.bestSimilarity(
        probeEmb,
        _targetEmbeddings,
        centroid: _targetCentroid,
      );

      final matchThreshold = widget.config.faceMatchThreshold;
      if (score < matchThreshold) {
        final scorePct = (score.clamp(0.0, 1.0) * 100).toStringAsFixed(1);
        final reqPct = (matchThreshold * 100).toStringAsFixed(0);
        setState(() {
          _matchScore = score;
          _noMatchMessage =
              'Face did not match ${target.name} (${target.id}).\n'
              'Similarity: $scorePct% (required $reqPct%).\n'
              'Look straight at the camera in even lighting and retry.';
          _state = _ClockState.noMatch;
        });
        return;
      }

      if (_testMatchOnly) {
        setState(() {
          _matchedName = target.name;
          _matchedId = target.id;
          _matchScore = score;
          _clockedAt = DateTime.now();
          _verifyDurationMs = stopwatch.elapsedMilliseconds;
          _state = _ClockState.matched;
        });
        return;
      }

      final effectiveEmployeeId =
          int.tryParse(uid.trim()) != null ? uid.trim() : target.id;
      final AttendanceSubmitResult submitResult =
          widget.action == AttendanceAction.clockOut
              ? await _firestore.submitClockOut(
                  uid: uid,
                  employeeId: effectiveEmployeeId,
                  employeeName: target.name,
                )
              : await _firestore.submitClockIn(
                  uid: uid,
                  employeeId: effectiveEmployeeId,
                  employeeName: target.name,
                );

      if (!mounted || _isDisposed) return;

      _matchedName = target.name;
      _matchedId = target.id;
      _matchScore = score;
      _verifyDurationMs = stopwatch.elapsedMilliseconds;
      _actionMessage = submitResult.message;

      if (submitResult.status == AttendanceSubmitStatus.alreadyCompleted) {
        setState(() {
          _clockedAt = submitResult.record?.clockOutAt ??
              submitResult.record?.clockedAt ??
              DateTime.now();
          _state = _ClockState.alreadyClockedIn;
        });
      } else if (submitResult.status == AttendanceSubmitStatus.notClockedIn) {
        setState(() {
          _state = _ClockState.notClockedIn;
        });
      } else {
        setState(() {
          _clockedAt = widget.action == AttendanceAction.clockOut
              ? (submitResult.record?.clockOutAt ?? DateTime.now())
              : (submitResult.record?.clockedAt ?? DateTime.now());
          _state = _ClockState.matched;
        });
      }
    } catch (e) {
      await _camera.stopImageStream();
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Verification error: $e';
        _state = _ClockState.error;
      });
    }
  }

  Future<void> _onTimeout() async {
    if (_handlingVerified) return;
    _handlingVerified = true;
    final result = _faceStream.finalizePassiveLivenessOnTimeout();
    if (result.passed) {
      await _onPassiveLivenessPassed(
        firstSnapshot: _faceStream.firstGoodSnapshot,
        bestSnapshot: _faceStream.bestSnapshot,
        lastSnapshot: _faceStream.lastGoodSnapshot,
        result: result,
      );
      return;
    }
    await _onPassiveLivenessFailed(result);
  }

  Future<void> _retryScan({bool asTestMode = false}) async {
    if (asTestMode) {
      _testMatchOnly = true;
    }
    await _camera.stopImageStream();
    if (_targetEmployee == null || !_spoofDetector.isModelAvailable) {
      await _loadTargetEmployeeAndStart();
    } else {
      await _initCameraAndScan();
    }
  }

  // ─── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isClockOut =
        !_testMatchOnly && widget.action == AttendanceAction.clockOut;
    return Scaffold(
      backgroundColor: AppColors.allScreenBGColor,
      appBar: omJayStaffAppBar(
        context,
        title: _testMatchOnly
            ? 'Test Face Match'
            : isClockOut
                ? 'Clock Out'
                : 'Clock In',
      ),
      body: SafeArea(
        child: switch (_state) {
          _ClockState.loadingProfile ||
          _ClockState.initialisingCamera =>
            const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          _ClockState.permissionDenied => _buildMessage(
              icon: Icons.camera_alt_outlined,
              iconColor: Colors.orange,
              title: 'Camera Permission Denied',
              body: _errorMessage ??
                  'Please allow camera access in device Settings and try again.',
              showRetry: true,
            ),
          _ClockState.noCamera => _buildMessage(
              icon: Icons.no_photography,
              iconColor: Colors.red,
              title: 'No Front Camera',
              body: _errorMessage ?? 'A front-facing camera is required.',
              showRetry: false,
            ),
          _ClockState.scanning || _ClockState.verifying => _buildCameraView(),
          _ClockState.matched => _buildSuccess(),
          _ClockState.alreadyClockedIn => _buildAlreadyClockedIn(),
          _ClockState.notClockedIn => _buildMessage(
              icon: Icons.info_outline,
              iconColor: Colors.orange,
              title: 'Not Clocked In Yet',
              body: _actionMessage ??
                  'Please clock in first before clocking out today.',
              showRetry: false,
            ),
          _ClockState.noMatch => _buildMessage(
              icon: Icons.face_retouching_off,
              iconColor: Colors.red,
              title: 'Face not recognized',
              body: _noMatchMessage ??
                  'Your face did not match your registered ID. Please try again.',
              showRetry: true,
            ),
          _ClockState.spoofBlocked => _buildMessage(
              icon: Icons.gpp_bad_outlined,
              iconColor: Colors.red,
              title: 'Live Face Not Detected',
              body:
                  'Live face not detected. Please use your real face, not a photo or screen.',
              showRetry: true,
            ),
          _ClockState.timedOut => _buildMessage(
              icon: Icons.timer_off,
              iconColor: Colors.orange,
              title: 'Verification Timed Out',
              body:
                  'Could not verify a live face within ${widget.config.scanTimeoutSeconds} seconds. Look straight at the camera in even lighting and retry.',
              showRetry: true,
            ),
          _ClockState.error => _buildMessage(
              icon: Icons.error_outline,
              iconColor: Colors.red,
              title: 'Error',
              body: _errorMessage ?? 'An unexpected error occurred.',
              showRetry: true,
            ),
        },
      ),
    );
  }

  String _scanInstruction() {
    if (_faceCount == 0) return 'Look straight at the camera';
    if (_faceCount > 1) return 'Only one person at a time';
    if (_resetReason == PassiveLivenessFailureReason.tooSmall) {
      return 'Move closer';
    }
    if (_qualityIssue != null) {
      return FaceQuality.messageFor(_qualityIssue!);
    }
    return 'Look straight at the camera';
  }

  Widget _buildCameraView() {
    final ctrl = _camera.controller;
    final cameraReady = ctrl != null && ctrl.value.isInitialized;
    final isVerifying = _state == _ClockState.verifying;

    final instruction = isVerifying ? 'Verifying...' : _scanInstruction();
    final hasFramingWarning = _faceCount != 1 ||
        _resetReason == PassiveLivenessFailureReason.tooSmall ||
        _qualityIssue != null;

    final guideColor = isVerifying
        ? Colors.lightBlueAccent
        : hasFramingWarning
            ? Colors.orangeAccent
            : _collectedCount > 0
                ? Colors.greenAccent
                : Colors.white;

    final target = _targetEmployee;

    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (cameraReady)
            Center(
              child: CameraPreview(
                ctrl,
                child: CustomPaint(
                  painter: FaceGuidePainter(strokeColor: guideColor),
                ),
              ),
            ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              color: Colors.black54,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (target != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.badge,
                            color: Colors.white70,
                            size: 16,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _testMatchOnly
                                  ? 'Testing match: ${target.name} (${target.id})'
                                  : 'Logged in: ${target.name} (${target.id})',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              instruction,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            if (isVerifying)
                              const Text(
                                'Live face verified — matching your ID…',
                                style: TextStyle(
                                  color: Colors.lightBlueAccent,
                                  fontSize: 13,
                                ),
                              )
                            else if (_faceCount == 0)
                              const Text(
                                'Position your face inside the oval',
                                style: TextStyle(
                                  color: Colors.redAccent,
                                  fontSize: 13,
                                ),
                              )
                            else if (_faceCount > 1)
                              const Text(
                                'Multiple faces — only one person allowed',
                                style: TextStyle(
                                  color: Colors.orangeAccent,
                                  fontSize: 13,
                                ),
                              )
                            else if (_resetReason ==
                                PassiveLivenessFailureReason.tooSmall)
                              const Text(
                                'Bring your face closer to the camera',
                                style: TextStyle(
                                  color: Colors.orangeAccent,
                                  fontSize: 13,
                                ),
                              )
                            else if (_qualityIssue != null)
                              const Text(
                                'Hold steady facing forward',
                                style: TextStyle(
                                  color: Colors.orangeAccent,
                                  fontSize: 13,
                                ),
                              )
                            else
                              Text(
                                _collectedCount > 0
                                    ? 'Checking live face ($_collectedCount/${widget.config.requiredFrameCount})…'
                                    : 'Hold steady — passive live check active',
                                style: const TextStyle(
                                  color: Colors.greenAccent,
                                  fontSize: 13,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      if (isVerifying)
                        const SizedBox(
                          width: 40,
                          height: 40,
                          child: CircularProgressIndicator(
                            strokeWidth: 3,
                            color: Colors.lightBlueAccent,
                          ),
                        )
                      else
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: _secondsLeft <= 3
                                ? Colors.red.withValues(alpha: 0.85)
                                : Colors.black.withValues(alpha: 0.6),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white38),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '$_secondsLeft',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (!isVerifying && _collectedCount > 0) ...[
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: _livenessProgress,
                      backgroundColor: Colors.white24,
                      color: Colors.greenAccent,
                      minHeight: 4,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScoreText(BuildContext context) {
    final score = _matchScore;
    if (score == null) return const SizedBox.shrink();
    final pct = (score.clamp(0.0, 1.0) * 100).toStringAsFixed(1);
    final req = (widget.config.faceMatchThreshold * 100).toStringAsFixed(0);
    final spoofPct = _spoofScore != null
        ? ' • Liveness ${(_spoofScore!.clamp(0.0, 1.0) * 100).toStringAsFixed(0)}%'
        : '';
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        'Similarity: $pct% (threshold $req%)$spoofPct',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: Colors.green.shade700,
            ),
        textAlign: TextAlign.center,
      ),
    );
  }

  Widget _buildSuccess() {
    final timeStr =
        _clockedAt != null ? DateFormat('h:mm a').format(_clockedAt!) : '';
    final dateStr =
        _clockedAt != null ? DateFormat('EEE, d MMM y').format(_clockedAt!) : '';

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
                size: 88,
                color: AppColors.bookingStatusSettled,
              ),
              const SizedBox(height: 14),
              Text(
                _testMatchOnly
                    ? 'Face Matched! (${_matchedName ?? ''})'
                    : 'Welcome, ${_matchedName ?? ''}!',
                style: const TextStyle(
                  color: AppColors.secoundPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                'ID: ${_matchedId ?? ''}',
                style: const TextStyle(
                  color: AppColors.dullBlackColor,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              if (_testMatchOnly)
                const Text(
                  'Live face verified',
                  style: TextStyle(
                    color: AppColors.bookingStatusSettled,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                )
              else ...[
                Text(
                  widget.action == AttendanceAction.clockOut
                      ? 'Clocked out at $timeStr'
                      : 'Clocked in at $timeStr',
                  style: const TextStyle(
                    color: AppColors.bookingStatusSettled,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(dateStr, style: Theme.of(context).textTheme.bodyMedium),
                if (_actionMessage != null && _actionMessage!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    _actionMessage!,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
              _buildScoreText(context),
              if (_verifyDurationMs != null) ...[
                const SizedBox(height: 6),
                Text(
                  _testMatchOnly
                      ? 'Matched in $_verifyDurationMs ms'
                      : 'Matched & saved online in $_verifyDurationMs ms',
                  style: const TextStyle(
                    color: AppColors.dullBlackColor,
                    fontSize: 12,
                  ),
                ),
              ],
              const SizedBox(height: 22),
              FilledButton.icon(
                style: omJayPrimaryButtonStyle(color: AppColors.secoundPrimary),
                onPressed: () => _retryScan(asTestMode: true),
                icon: const Icon(Icons.refresh),
                label: const Text('Test Face Again'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.primary, width: 1.5),
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => Navigator.pop(context, !_testMatchOnly),
                child: const Text(
                  'Done',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAlreadyClockedIn() {
    final timeStr =
        _clockedAt != null ? DateFormat('h:mm a').format(_clockedAt!) : '';
    final isClockOut = widget.action == AttendanceAction.clockOut;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: OmJayBottomAccentCard(
          accentColor: AppColors.bookingStatusApproved,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.info_outline,
                size: 76,
                color: AppColors.bookingStatusApproved,
              ),
              const SizedBox(height: 14),
              Text(
                isClockOut
                    ? '${_matchedName ?? ''} already clocked out today'
                    : '${_matchedName ?? ''} already clocked in today',
                style: const TextStyle(
                  color: AppColors.secoundPrimary,
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                'ID: ${_matchedId ?? ''}',
                style: const TextStyle(color: AppColors.dullBlackColor),
              ),
              const SizedBox(height: 6),
              Text(
                _actionMessage?.isNotEmpty == true
                    ? _actionMessage!
                    : 'Earlier time: $timeStr',
                style: const TextStyle(
                  color: AppColors.darkBlack,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
              _buildScoreText(context),
              if (_verifyDurationMs != null) ...[
                const SizedBox(height: 6),
                Text(
                  'Verified in $_verifyDurationMs ms',
                  style: const TextStyle(
                    color: AppColors.dullBlackColor,
                    fontSize: 12,
                  ),
                ),
              ],
              const SizedBox(height: 22),
              FilledButton.icon(
                style: omJayPrimaryButtonStyle(color: AppColors.secoundPrimary),
                onPressed: () => _retryScan(asTestMode: true),
                icon: const Icon(Icons.refresh),
                label: const Text('Test Face Again'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.primary, width: 1.5),
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => Navigator.pop(context),
                child: const Text(
                  'Done',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMessage({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String body,
    required bool showRetry,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: OmJayBottomAccentCard(
          accentColor: iconColor,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 76, color: iconColor),
              const SizedBox(height: 14),
              Text(
                title,
                style: const TextStyle(
                  color: AppColors.secoundPrimary,
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                body,
                style: const TextStyle(
                  color: AppColors.darkBlack,
                  fontSize: 14.5,
                  height: 1.35,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              if (showRetry) ...[
                FilledButton.icon(
                  style: omJayPrimaryButtonStyle(),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                  onPressed: () => _retryScan(),
                ),
                const SizedBox(height: 10),
              ],
              TextButton(
                onPressed: () => Navigator.pop(context),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.secoundPrimary,
                ),
                child: const Text(
                  'Back',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
