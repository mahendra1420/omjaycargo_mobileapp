// lib/services/liveness_config.dart
//
// Centralized configuration for passive liveness, anti-spoofing, anti-swap,
// and face recognition thresholds.

/// Centralized thresholds and model settings for passive liveness & face match.
class LivenessConfig {
  /// Default asset path for the MiniFASNet (Silent-Face-Anti-Spoofing) model.
  static const String defaultSpoofModelAsset = 'assets/models/minifasnet.tflite';

  /// Minimum average "real" probability across collected frames (`0.0`–`1.0`).
  final double spoofThreshold;

  /// Minimum "real" probability allowed on any single frame (`0.0`–`1.0`).
  final double minFrameSpoofScore;

  /// Number of valid consecutive frames to collect before deciding liveness.
  final int requiredFrameCount;

  /// Minimum time span (ms) across the collected frames (~1.5 seconds).
  final int minCollectionDurationMs;

  /// Minimum face bounding-box width ratio relative to frame width (`0.25` = 25%).
  /// Forces phone screens close enough for moiré, glare, and bezel cues to show.
  final double minFaceWidthRatio;

  /// Maximum allowed head yaw (left/right turn, degrees) during frontal check.
  final double maxFrontalYawDegrees;

  /// Maximum allowed head roll (tilt, degrees) during frontal check.
  final double maxRollDegrees;

  /// Maximum allowed bounding-box center shift ratio between consecutive frames.
  final double maxBoxCenterJumpRatio;

  /// Maximum allowed bounding-box width change ratio between consecutive frames.
  final double maxBoxWidthChangeRatio;

  /// Minimum micro-movement score required when spoof score is in the
  /// borderline band ([spoofThreshold] .. [strongSpoofOverrideThreshold]).
  final double minMovementScore;

  /// If average spoof score is at least this high, low movement alone does not
  /// fail the liveness check.
  final double strongSpoofOverrideThreshold;

  /// Minimum cosine similarity between the first and last good frame FaceNet
  /// embeddings to verify the same person stayed in frame throughout.
  final double samePersonSimilarityThreshold;

  /// Minimum cosine similarity between the live FaceNet embedding and the
  /// employee's stored Firestore embeddings.
  final double faceMatchThreshold;

  /// Asset path of the anti-spoofing TFLite model.
  final String spoofModelAsset;

  /// Bounding-box expansion scale expected by MiniFASNetV2 (2.7 for `2.7_80x80`).
  final double spoofCropScale;

  /// Index of the "real" class in multi-class anti-spoof logits (Silent-Face = 1).
  final int spoofRealClassIndex;

  /// Whether the anti-spoof model expects BGR channel order (OpenCV/MiniFASNet).
  final bool spoofInputIsBgr;

  /// Pixel normalization mean & std for the anti-spoof model.
  /// Upstream Silent-Face MiniFASNet (`2.7_80x80_MiniFASNetV2`) takes raw
  /// `0..255` float32 BGR pixels (`mean = 0.0, std = 1.0`).
  final double spoofInputMean;
  final double spoofInputStd;

  /// Whether the model output tensor already contains softmax probabilities
  /// (true for `silentface.tflite` / `minifasnet.tflite` from litert-community).
  final bool spoofOutputIsSoftmax;

  /// Overall timeout (seconds) for passive liveness scan on ClockInScreen.
  final int scanTimeoutSeconds;

  const LivenessConfig({
    this.spoofThreshold = 0.80,
    this.minFrameSpoofScore = 0.50,
    this.requiredFrameCount = 7,
    this.minCollectionDurationMs = 700,
    this.minFaceWidthRatio = 0.25,
    this.maxFrontalYawDegrees = 25.0,
    this.maxRollDegrees = 20.0,
    this.maxBoxCenterJumpRatio = 0.18,
    this.maxBoxWidthChangeRatio = 0.25,
    this.minMovementScore = 0.08,
    this.strongSpoofOverrideThreshold = 0.90,
    this.samePersonSimilarityThreshold = 0.60,
    this.faceMatchThreshold = 0.70,
    this.spoofModelAsset = defaultSpoofModelAsset,
    this.spoofCropScale = 2.7,
    this.spoofRealClassIndex = 1,
    this.spoofInputIsBgr = true,
    this.spoofInputMean = 0.0,
    this.spoofInputStd = 1.0,
    this.spoofOutputIsSoftmax = true,
    this.scanTimeoutSeconds = 12,
  });

  static const LivenessConfig defaults = LivenessConfig();
}
