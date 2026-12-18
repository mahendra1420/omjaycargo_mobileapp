// lib/services/liveness_service.dart
//
// Wraps ML Kit FaceDetector and SpoofDetectorService for silent passive
// liveness checking, face quality gating, and anti-swap snapshot capture.
// Processes one frame at a time and skips incoming frames while busy.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import 'blink_detector.dart';
import 'face_quality.dart';
import 'image_utils.dart';
import 'liveness_config.dart';
import 'passive_liveness_detector.dart';
import 'spoof_detector_service.dart';

export 'blink_detector.dart'
    show BlinkState, kEyeOpenThreshold, kEyeClosedThreshold;
export 'face_quality.dart' show FaceQuality, FaceQualityIssue;
export 'liveness_config.dart' show LivenessConfig;
export 'passive_liveness_detector.dart'
    show
        PassiveLivenessFailureReason,
        PassiveLivenessResult,
        PassiveLivenessSample,
        PassiveLivenessStep;

/// A captured camera frame paired with ML Kit's detected [Face] in upright
/// coordinates.
class FaceFrameSnapshot {
  final LiveFrame frame;
  final Face face;

  const FaceFrameSnapshot({required this.frame, required this.face});
}

/// Emitted for every processed camera frame during passive liveness verification.
class PassiveLivenessFrameUpdate {
  final List<Face> faces;
  final PassiveLivenessStep step;
  final FaceQualityIssue? qualityIssue;
  final FaceFrameSnapshot? firstGoodSnapshot;
  final FaceFrameSnapshot? bestSnapshot;
  final FaceFrameSnapshot? lastGoodSnapshot;

  const PassiveLivenessFrameUpdate({
    required this.faces,
    required this.step,
    this.qualityIssue,
    this.firstGoodSnapshot,
    this.bestSnapshot,
    this.lastGoodSnapshot,
  });
}

/// Callback fired after a legacy blink liveness frame is processed.
typedef LivenessCallback = void Function(
  List<Face> faces,
  BlinkState blinkState,
  FaceFrameSnapshot? blinkSnapshot,
  FaceQualityIssue? qualityIssue,
);

/// Callback fired as soon as the user closes their eyes to blink.
typedef BlinkStartedCallback = void Function(FaceFrameSnapshot preBlinkSnapshot);

/// Callback fired if the ML Kit detector or spoof model throws an error.
typedef LivenessErrorCallback = void Function(Object error);

class LivenessService {
  static const int _openSnapshotIntervalMs = 150;

  final LivenessConfig config;
  final SpoofDetector _spoofDetector;
  late final FaceDetector _detector;
  final BlinkDetector _blinkDetector = BlinkDetector();
  late final PassiveLivenessDetector _passiveDetector;

  bool _busy = false;
  bool _closed = false;
  int? _lastTrackingId;
  FaceFrameSnapshot? _lastOpenSnapshot;
  int _lastOpenCopyMs = 0;

  FaceFrameSnapshot? _firstGoodSnapshot;
  FaceFrameSnapshot? _bestSnapshot;
  FaceFrameSnapshot? _lastGoodSnapshot;
  double _bestFrameScore = -1.0;

  LivenessService({
    SpoofDetector? spoofDetector,
    this.config = LivenessConfig.defaults,
    FaceDetector? faceDetector,
  }) : _spoofDetector = spoofDetector ?? SpoofDetectorService.instance {
    _passiveDetector = PassiveLivenessDetector(config: config);
    _detector = faceDetector ??
        FaceDetector(
          options: FaceDetectorOptions(
            enableClassification: true,
            enableTracking: true,
            performanceMode: FaceDetectorMode.fast,
          ),
        );
  }

  BlinkState get blinkState => _blinkDetector.state;
  bool get isBlinkDone => _blinkDetector.isDone;
  int? get lastTrackingId => _lastTrackingId;
  FaceFrameSnapshot? get lastOpenSnapshot => _lastOpenSnapshot;
  FaceFrameSnapshot? get firstGoodSnapshot => _firstGoodSnapshot;
  FaceFrameSnapshot? get bestSnapshot => _bestSnapshot;
  FaceFrameSnapshot? get lastGoodSnapshot => _lastGoodSnapshot;
  PassiveLivenessResult? get passiveLivenessResult =>
      _passiveDetector.finalResult;

  /// Processes a single camera frame for silent passive liveness detection.
  /// No user action is required; frames are checked for size, pose, tracking
  /// continuity, anti-spoof TFLite score (off UI thread), and micro-movement.
  Future<void> processPassiveLivenessFrame(
    InputImage inputImage,
    LiveFrame liveFrame, {
    required void Function(PassiveLivenessFrameUpdate update) onResult,
    void Function(FaceFrameSnapshot firstSnapshot)? onFirstGoodCaptured,
    LivenessErrorCallback? onError,
  }) async {
    if (_busy || _closed || _passiveDetector.isComplete) return;
    _busy = true;
    try {
      final faces = await _detector.processImage(inputImage);
      if (_closed) return;

      if (faces.length != 1) {
        _clearPassiveSnapshots();
        final step = _passiveDetector.handleUnexpectedFaceCount(faces.length);
        onResult(PassiveLivenessFrameUpdate(faces: faces, step: step));
        return;
      }

      final face = faces.first;
      final box = face.boundingBox;
      final frameW = liveFrame.uprightWidth.toDouble();
      final frameH = liveFrame.uprightHeight.toDouble();

      final geomError = _passiveDetector.precheckGeometry(
        trackingId: face.trackingId,
        left: box.left,
        top: box.top,
        right: box.right,
        bottom: box.bottom,
        frameWidth: frameW,
        frameHeight: frameH,
      );
      if (geomError != null) {
        _clearPassiveSnapshots();
        onResult(
          PassiveLivenessFrameUpdate(
            faces: faces,
            step: PassiveLivenessStep(
              isCollecting: false,
              collectedCount: 0,
              requiredCount: config.requiredFrameCount,
              progress: 0.0,
              resetReason: geomError,
            ),
          ),
        );
        return;
      }

      final qualityIssue = FaceQuality.evaluate(
        left: box.left,
        top: box.top,
        right: box.right,
        bottom: box.bottom,
        frameWidth: frameW,
        frameHeight: frameH,
        headYaw: face.headEulerAngleY,
        headRoll: face.headEulerAngleZ,
        requireEyesOpen: false,
      );
      if (qualityIssue != null) {
        onResult(
          PassiveLivenessFrameUpdate(
            faces: faces,
            step: PassiveLivenessStep(
              isCollecting: _passiveDetector.collectedCount > 0,
              collectedCount: _passiveDetector.collectedCount,
              requiredCount: config.requiredFrameCount,
              progress: _passiveDetector.progress,
            ),
            qualityIssue: qualityIssue,
          ),
        );
        return;
      }

      // Copy camera bytes only for frames that pass face/geometry/quality checks.
      final frameCopy = liveFrame.copyBytes();

      // Run MiniFASNet TFLite anti-spoofing off the UI thread.
      final realScore = await _spoofDetector.scoreLiveFrame(
        frame: frameCopy,
        faceBox: box,
      );
      if (_closed) return;

      final sample = PassiveLivenessSample(
        realScore: realScore,
        left: box.left,
        top: box.top,
        right: box.right,
        bottom: box.bottom,
        frameWidth: frameW,
        frameHeight: frameH,
        headEulerAngleX: face.headEulerAngleX,
        headEulerAngleY: face.headEulerAngleY,
        headEulerAngleZ: face.headEulerAngleZ,
        leftEyeOpenProb: face.leftEyeOpenProbability,
        rightEyeOpenProb: face.rightEyeOpenProbability,
        trackingId: face.trackingId,
        timestampMs: DateTime.now().millisecondsSinceEpoch,
      );

      final step = _passiveDetector.addSample(sample);
      debugPrint(
        '[PassiveLiveness] frame=${step.collectedCount}/${step.requiredCount} '
        'real=${realScore.toStringAsFixed(3)} '
        'box=${box.width.toStringAsFixed(0)}/${frameW.toStringAsFixed(0)} '
        'reset=${step.resetReason} '
        'final=${step.result?.passed} '
        'avgSpoof=${step.result?.spoofScore.toStringAsFixed(3)} '
        'move=${step.result?.movementScore.toStringAsFixed(3)} '
        'reason=${step.result?.failureReason}',
      );
      if (step.resetReason != null) {
        _clearPassiveSnapshots();
      } else {
        final snapshot = FaceFrameSnapshot(frame: frameCopy, face: face);
        if (_firstGoodSnapshot == null) {
          _firstGoodSnapshot = snapshot;
          onFirstGoodCaptured?.call(snapshot);
        }
        _lastGoodSnapshot = snapshot;

        // Prefer highest anti-spoof "real" score, with mild preference for
        // frontal alignment so FaceNet receives the sharpest live frame.
        final yawPenalty = (face.headEulerAngleY?.abs() ?? 0.0) * 0.002;
        final frameRank = realScore - yawPenalty;
        if (_bestSnapshot == null || frameRank > _bestFrameScore) {
          _bestFrameScore = frameRank;
          _bestSnapshot = snapshot;
        }
      }

      onResult(
        PassiveLivenessFrameUpdate(
          faces: faces,
          step: step,
          firstGoodSnapshot: _firstGoodSnapshot,
          bestSnapshot: _bestSnapshot,
          lastGoodSnapshot: _lastGoodSnapshot,
        ),
      );
    } catch (e) {
      if (!_closed) {
        onError?.call(e);
      }
    } finally {
      _busy = false;
    }
  }

  /// Evaluates collected passive-liveness samples if the scan timer expires.
  PassiveLivenessResult finalizePassiveLivenessOnTimeout() =>
      _passiveDetector.finalizeOnTimeout();

  /// Resets the passive liveness session and captured frame snapshots.
  void resetLiveChallenge() => resetPassiveLiveness();

  /// Resets the passive liveness detector and clears cached snapshots.
  void resetPassiveLiveness() {
    _passiveDetector.reset();
    _clearPassiveSnapshots();
  }

  void _clearPassiveSnapshots() {
    _firstGoodSnapshot = null;
    _bestSnapshot = null;
    _lastGoodSnapshot = null;
    _bestFrameScore = -1.0;
  }

  /// Process a single camera frame during blink liveness detection.
  /// Skips frames while another frame is being processed or after blink finishes.
  Future<void> processFrame(
    InputImage inputImage,
    LiveFrame liveFrame,
    LivenessCallback onResult, {
    BlinkStartedCallback? onBlinkStarted,
    LivenessErrorCallback? onError,
  }) async {
    if (_busy || _closed || isBlinkDone) return;
    _busy = true;
    try {
      final prevState = _blinkDetector.state;
      final nowMs = DateTime.now().millisecondsSinceEpoch;

      final shouldCopyForOpen = (prevState == BlinkState.waitingOpen ||
              prevState == BlinkState.open) &&
          (_lastOpenSnapshot == null ||
              nowMs - _lastOpenCopyMs >= _openSnapshotIntervalMs);
      if (shouldCopyForOpen) {
        _lastOpenCopyMs = nowMs;
      }
      final LiveFrame? candidateCopy =
          (prevState == BlinkState.closed || shouldCopyForOpen)
              ? liveFrame.copyBytes()
              : null;

      final faces = await _detector.processImage(inputImage);
      if (_closed) return;

      if (faces.length != 1) {
        _resetBlink();
        onResult(faces, _blinkDetector.state, null, null);
        return;
      }

      final face = faces.first;
      final trackingId = face.trackingId;

      if (_lastTrackingId != null && trackingId != _lastTrackingId) {
        _resetBlink();
      }
      _lastTrackingId = trackingId;

      final box = face.boundingBox;
      final qualityIssue = FaceQuality.evaluate(
        left: box.left,
        top: box.top,
        right: box.right,
        bottom: box.bottom,
        frameWidth: liveFrame.uprightWidth.toDouble(),
        frameHeight: liveFrame.uprightHeight.toDouble(),
        headYaw: face.headEulerAngleY,
        headRoll: face.headEulerAngleZ,
      );

      if (_blinkDetector.state == BlinkState.waitingOpen &&
          qualityIssue != null) {
        onResult(faces, _blinkDetector.state, null, qualityIssue);
        return;
      }

      final nextState = _blinkDetector.update(
        leftProb: face.leftEyeOpenProbability,
        rightProb: face.rightEyeOpenProbability,
      );

      final leftOpen = face.leftEyeOpenProbability;
      final rightOpen = face.rightEyeOpenProbability;
      if (nextState == BlinkState.open &&
          candidateCopy != null &&
          qualityIssue == null &&
          leftOpen != null &&
          rightOpen != null &&
          leftOpen > kEyeOpenThreshold &&
          rightOpen > kEyeOpenThreshold) {
        _lastOpenSnapshot = FaceFrameSnapshot(frame: candidateCopy, face: face);
      }

      if (prevState == BlinkState.open &&
          nextState == BlinkState.closed &&
          _lastOpenSnapshot != null) {
        onBlinkStarted?.call(_lastOpenSnapshot!);
      }

      final blinkSnapshot =
          nextState == BlinkState.blinkDone && candidateCopy != null
              ? FaceFrameSnapshot(frame: candidateCopy, face: face)
              : null;

      onResult(faces, nextState, blinkSnapshot, qualityIssue);
    } catch (e) {
      if (!_closed) {
        onError?.call(e);
      }
    } finally {
      _busy = false;
    }
  }

  /// Evaluates a post-blink live frame for recovery verification.
  Future<FaceFrameSnapshot?> captureRecoverySnapshot(
    InputImage inputImage,
    LiveFrame liveFrame, {
    int? expectedTrackingId,
  }) async {
    if (_busy || _closed) return null;
    _busy = true;
    try {
      final frameCopy = liveFrame.copyBytes();
      final faces = await _detector.processImage(inputImage);
      if (_closed || faces.length != 1) return null;

      final face = faces.first;
      if (expectedTrackingId != null &&
          face.trackingId != expectedTrackingId) {
        return null;
      }

      final box = face.boundingBox;
      final qualityIssue = FaceQuality.evaluate(
        left: box.left,
        top: box.top,
        right: box.right,
        bottom: box.bottom,
        frameWidth: frameCopy.uprightWidth.toDouble(),
        frameHeight: frameCopy.uprightHeight.toDouble(),
        headYaw: face.headEulerAngleY,
        headRoll: face.headEulerAngleZ,
        leftEyeOpen: face.leftEyeOpenProbability,
        rightEyeOpen: face.rightEyeOpenProbability,
        requireEyesOpen: true,
      );
      if (qualityIssue != null) return null;

      final leftOpen = face.leftEyeOpenProbability;
      final rightOpen = face.rightEyeOpenProbability;
      if (leftOpen == null ||
          rightOpen == null ||
          leftOpen <= kEyeOpenThreshold ||
          rightOpen <= kEyeOpenThreshold) {
        return null;
      }

      return FaceFrameSnapshot(frame: frameCopy, face: face);
    } catch (_) {
      return null;
    } finally {
      _busy = false;
    }
  }

  /// Processes a single camera frame for direct face matching.
  Future<void> processDirectFaceFrame(
    InputImage inputImage,
    LiveFrame liveFrame, {
    required void Function(
      List<Face> faces,
      FaceFrameSnapshot? validSnapshot,
      FaceQualityIssue? qualityIssue,
    ) onResult,
    LivenessErrorCallback? onError,
  }) async {
    if (_busy || _closed) return;
    _busy = true;
    try {
      final frameCopy = liveFrame.copyBytes();
      final faces = await _detector.processImage(inputImage);
      if (_closed) return;

      if (faces.length != 1) {
        onResult(faces, null, null);
        return;
      }

      final face = faces.first;
      final box = face.boundingBox;
      final qualityIssue = FaceQuality.evaluate(
        left: box.left,
        top: box.top,
        right: box.right,
        bottom: box.bottom,
        frameWidth: frameCopy.uprightWidth.toDouble(),
        frameHeight: frameCopy.uprightHeight.toDouble(),
        headYaw: face.headEulerAngleY,
        headRoll: face.headEulerAngleZ,
        requireEyesOpen: false,
      );

      if (qualityIssue != null) {
        onResult(faces, null, qualityIssue);
        return;
      }

      onResult(
        faces,
        FaceFrameSnapshot(frame: frameCopy, face: face),
        null,
      );
    } catch (e) {
      if (!_closed) {
        onError?.call(e);
      }
    } finally {
      _busy = false;
    }
  }

  void _resetBlink() {
    _blinkDetector.reset();
    _lastTrackingId = null;
    _lastOpenSnapshot = null;
    _lastOpenCopyMs = 0;
  }

  void resetBlink() => _resetBlink();

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _detector.close();
  }
}
