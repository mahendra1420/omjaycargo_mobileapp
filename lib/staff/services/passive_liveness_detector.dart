// lib/services/passive_liveness_detector.dart
//
// Pure-Dart passive liveness state machine (unit-testable, zero Flutter UI
// imports). Combines multi-frame anti-spoof scores, micro-movement variance,
// face-size gating, and anti-swap continuity checks without requiring any user
// action (no blink, no smile, no head turn).

import 'dart:math' as math;

import 'liveness_config.dart';

enum PassiveLivenessFailureReason {
  spoofDetected,
  tooSmall,
  multipleFaces,
  faceLost,
  trackingChanged,
  notEnoughFrames,
}

class PassiveLivenessSample {
  final double realScore;
  final double left;
  final double top;
  final double right;
  final double bottom;
  final double frameWidth;
  final double frameHeight;
  final double? headEulerAngleX;
  final double? headEulerAngleY;
  final double? headEulerAngleZ;
  final double? leftEyeOpenProb;
  final double? rightEyeOpenProb;
  final int? trackingId;
  final int timestampMs;

  const PassiveLivenessSample({
    required this.realScore,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    required this.frameWidth,
    required this.frameHeight,
    this.headEulerAngleX,
    this.headEulerAngleY,
    this.headEulerAngleZ,
    this.leftEyeOpenProb,
    this.rightEyeOpenProb,
    this.trackingId,
    required this.timestampMs,
  });

  double get boxWidth => right - left;
  double get boxHeight => bottom - top;
  double get centerX => (left + right) / 2.0;
  double get centerY => (top + bottom) / 2.0;
}

class PassiveLivenessResult {
  final bool passed;
  final double spoofScore;
  final double minFrameSpoofScore;
  final double movementScore;
  final int frameCount;
  final PassiveLivenessFailureReason? failureReason;
  final String? message;

  const PassiveLivenessResult({
    required this.passed,
    required this.spoofScore,
    this.minFrameSpoofScore = 0.0,
    required this.movementScore,
    this.frameCount = 0,
    this.failureReason,
    this.message,
  });
}

class PassiveLivenessStep {
  final bool isCollecting;
  final int collectedCount;
  final int requiredCount;
  final double progress;
  final PassiveLivenessFailureReason? resetReason;
  final PassiveLivenessResult? result;

  const PassiveLivenessStep({
    required this.isCollecting,
    required this.collectedCount,
    required this.requiredCount,
    required this.progress,
    this.resetReason,
    this.result,
  });
}

class PassiveLivenessDetector {
  final LivenessConfig config;

  final List<PassiveLivenessSample> _samples = [];
  int? _expectedTrackingId;
  double? _prevCenterX;
  double? _prevCenterY;
  double? _prevWidth;
  PassiveLivenessResult? _finalResult;

  PassiveLivenessDetector({this.config = LivenessConfig.defaults});

  int get collectedCount => _samples.length;
  bool get isComplete => _finalResult != null;
  PassiveLivenessResult? get finalResult => _finalResult;
  double get progress =>
      (collectedCount / config.requiredFrameCount).clamp(0.0, 1.0);

  /// Handles frames where `faceCount != 1`, resetting any collected streak.
  PassiveLivenessStep handleUnexpectedFaceCount(int faceCount) {
    final reason = faceCount == 0
        ? PassiveLivenessFailureReason.faceLost
        : PassiveLivenessFailureReason.multipleFaces;
    reset();
    return PassiveLivenessStep(
      isCollecting: false,
      collectedCount: 0,
      requiredCount: config.requiredFrameCount,
      progress: 0.0,
      resetReason: reason,
    );
  }

  /// Pre-validates face geometry and continuity before running expensive
  /// TFLite anti-spoof inference. Returns `null` when valid, or the
  /// [PassiveLivenessFailureReason] after resetting state.
  PassiveLivenessFailureReason? precheckGeometry({
    required int? trackingId,
    required double left,
    required double top,
    required double right,
    required double bottom,
    required double frameWidth,
    required double frameHeight,
  }) {
    final boxWidth = right - left;
    final boxHeight = bottom - top;
    if (boxWidth <= 0 ||
        boxHeight <= 0 ||
        frameWidth <= 0 ||
        frameHeight <= 0) {
      reset();
      return PassiveLivenessFailureReason.faceLost;
    }

    if ((boxWidth / frameWidth) < config.minFaceWidthRatio) {
      reset();
      return PassiveLivenessFailureReason.tooSmall;
    }

    if (_samples.isNotEmpty) {
      if (_expectedTrackingId != trackingId) {
        reset();
        return PassiveLivenessFailureReason.trackingChanged;
      }

      final centerX = (left + right) / 2.0;
      final centerY = (top + bottom) / 2.0;
      if (_prevCenterX != null &&
          _prevCenterY != null &&
          _prevWidth != null) {
        final dx = (centerX - _prevCenterX!).abs() / frameWidth;
        final dy = (centerY - _prevCenterY!).abs() / frameHeight;
        final centerShift = math.sqrt(dx * dx + dy * dy);
        final widthRatio = (boxWidth - _prevWidth!).abs() / _prevWidth!;
        if (centerShift > config.maxBoxCenterJumpRatio ||
            widthRatio > config.maxBoxWidthChangeRatio) {
          reset();
          return PassiveLivenessFailureReason.trackingChanged;
        }
      }
    }

    return null;
  }

  /// Adds one valid face sample (with its anti-spoof score) to the collection.
  /// Returns a [PassiveLivenessStep] containing either ongoing progress, a
  /// reset reason, or the final [PassiveLivenessResult].
  PassiveLivenessStep addSample(PassiveLivenessSample sample) {
    if (_finalResult != null) {
      return PassiveLivenessStep(
        isCollecting: false,
        collectedCount: _samples.length,
        requiredCount: config.requiredFrameCount,
        progress: 1.0,
        result: _finalResult,
      );
    }

    final geomError = precheckGeometry(
      trackingId: sample.trackingId,
      left: sample.left,
      top: sample.top,
      right: sample.right,
      bottom: sample.bottom,
      frameWidth: sample.frameWidth,
      frameHeight: sample.frameHeight,
    );
    if (geomError != null) {
      return PassiveLivenessStep(
        isCollecting: false,
        collectedCount: 0,
        requiredCount: config.requiredFrameCount,
        progress: 0.0,
        resetReason: geomError,
      );
    }

    if (_samples.isEmpty) {
      _expectedTrackingId = sample.trackingId;
    }
    _prevCenterX = sample.centerX;
    _prevCenterY = sample.centerY;
    _prevWidth = sample.boxWidth;

    _samples.add(sample);

    final elapsedMs =
        _samples.last.timestampMs - _samples.first.timestampMs;
    final hasEnoughFrames = _samples.length >= config.requiredFrameCount;
    final hasEnoughDuration = elapsedMs >= config.minCollectionDurationMs;

    if (hasEnoughFrames && hasEnoughDuration) {
      final result = _evaluate();
      _finalResult = result;
      return PassiveLivenessStep(
        isCollecting: false,
        collectedCount: _samples.length,
        requiredCount: config.requiredFrameCount,
        progress: 1.0,
        result: result,
      );
    }

    return PassiveLivenessStep(
      isCollecting: true,
      collectedCount: _samples.length,
      requiredCount: config.requiredFrameCount,
      progress: progress,
    );
  }

  /// Evaluates collected samples if a timeout occurs before completion.
  PassiveLivenessResult finalizeOnTimeout() {
    if (_finalResult != null) return _finalResult!;
    if (_samples.length < config.requiredFrameCount) {
      final result = PassiveLivenessResult(
        passed: false,
        spoofScore: _averageSpoofScore(),
        minFrameSpoofScore: _minSpoofScore(),
        movementScore: computeMovementScore(_samples),
        frameCount: _samples.length,
        failureReason: PassiveLivenessFailureReason.notEnoughFrames,
        message: 'Not enough clear frames collected before timeout.',
      );
      _finalResult = result;
      return result;
    }
    final result = _evaluate();
    _finalResult = result;
    return result;
  }

  double _averageSpoofScore() {
    if (_samples.isEmpty) return 0.0;
    double sum = 0.0;
    for (final s in _samples) {
      sum += s.realScore;
    }
    return sum / _samples.length;
  }

  double _minSpoofScore() {
    if (_samples.isEmpty) return 0.0;
    double minVal = 1.0;
    for (final s in _samples) {
      if (s.realScore < minVal) minVal = s.realScore;
    }
    return minVal;
  }

  PassiveLivenessResult _evaluate() {
    final avgSpoof = _averageSpoofScore();
    final minSpoof = _minSpoofScore();
    final movement = computeMovementScore(_samples);

    if (avgSpoof < config.spoofThreshold ||
        minSpoof < config.minFrameSpoofScore) {
      return PassiveLivenessResult(
        passed: false,
        spoofScore: avgSpoof,
        minFrameSpoofScore: minSpoof,
        movementScore: movement,
        frameCount: _samples.length,
        failureReason: PassiveLivenessFailureReason.spoofDetected,
        message: 'Anti-spoof score below threshold.',
      );
    }

    // Supporting micro-movement check: a completely static signal combined with
    // borderline anti-spoof scores indicates a mounted photo or frozen frame.
    if (movement <= config.minMovementScore &&
        avgSpoof < config.strongSpoofOverrideThreshold) {
      return PassiveLivenessResult(
        passed: false,
        spoofScore: avgSpoof,
        minFrameSpoofScore: minSpoof,
        movementScore: movement,
        frameCount: _samples.length,
        failureReason: PassiveLivenessFailureReason.spoofDetected,
        message: 'Zero micro-movement with borderline anti-spoof confidence.',
      );
    }

    return PassiveLivenessResult(
      passed: true,
      spoofScore: avgSpoof,
      minFrameSpoofScore: minSpoof,
      movementScore: movement,
      frameCount: _samples.length,
    );
  }

  /// Computes a normalized micro-movement score in `[0.0, 1.0]` from head
  /// Euler angle variance, bounding-box jitter, and eye-open variance.
  static double computeMovementScore(List<PassiveLivenessSample> samples) {
    if (samples.length < 2) return 0.0;

    final yawStd = _stdDev(samples.map((s) => s.headEulerAngleY));
    final pitchStd = _stdDev(samples.map((s) => s.headEulerAngleX));
    final rollStd = _stdDev(samples.map((s) => s.headEulerAngleZ));

    final cxStd = _stdDev(samples.map((s) => s.centerX / s.frameWidth));
    final cyStd = _stdDev(samples.map((s) => s.centerY / s.frameHeight));
    final wStd = _stdDev(samples.map((s) => s.boxWidth / s.frameWidth));

    final leftEyeStd = _stdDev(samples.map((s) => s.leftEyeOpenProb));
    final rightEyeStd = _stdDev(samples.map((s) => s.rightEyeOpenProb));

    // Scale each physiological jitter cue into ~[0, 1].
    // Real faces held in front of a camera naturally exhibit ~0.3-2.5 deg pose
    // micro-motion, ~0.002-0.015 box jitter, and ~0.01-0.08 eye-open variance.
    final poseSignal =
        ((yawStd + pitchStd + rollStd) / 3.0 / 1.5).clamp(0.0, 1.0);
    final boxSignal =
        (((cxStd + cyStd + wStd) / 3.0) / 0.008).clamp(0.0, 1.0);
    final eyeSignal =
        (((leftEyeStd + rightEyeStd) / 2.0) / 0.04).clamp(0.0, 1.0);

    return (0.40 * poseSignal + 0.35 * boxSignal + 0.25 * eyeSignal)
        .clamp(0.0, 1.0);
  }

  static double _stdDev(Iterable<double?> values) {
    final valid = <double>[];
    for (final v in values) {
      if (v != null) valid.add(v);
    }
    if (valid.length < 2) return 0.0;

    final first = valid.first;
    bool allEqual = true;
    double sum = 0.0;
    for (final v in valid) {
      if (v != first) allEqual = false;
      sum += v;
    }
    if (allEqual) return 0.0;
    final mean = sum / valid.length;

    double sqDiffSum = 0.0;
    for (final v in valid) {
      final d = v - mean;
      sqDiffSum += d * d;
    }
    return math.sqrt(sqDiffSum / valid.length);
  }

  void reset() {
    _samples.clear();
    _expectedTrackingId = null;
    _prevCenterX = null;
    _prevCenterY = null;
    _prevWidth = null;
    _finalResult = null;
  }
}
