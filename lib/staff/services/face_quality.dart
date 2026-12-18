// lib/services/face_quality.dart
//
// Pure-Dart face framing and pose quality evaluator used during both
// registration and clock-in to keep embeddings clean and consistent.

/// Reason a detected face is not ideal for biometric embedding extraction.
enum FaceQualityIssue {
  tooFar,
  offCenter,
  headTilted,
  notFacingForward,
  eyesClosed,
}

/// Evaluates whether a detected face bounding box and pose are suitable for
/// reliable FaceNet embedding extraction.
class FaceQuality {
  /// Minimum fraction of upright frame width the face box must span.
  static const double minWidthRatio = 0.18;

  /// Maximum allowed head roll (Z tilt) in degrees.
  static const double maxRollDegrees = 20.0;

  /// Maximum allowed head yaw (left/right turn) in degrees for frontal checks.
  static const double maxFrontalYawDegrees = 25.0;

  /// Maximum allowed head yaw for angled registration captures (left / right).
  static const double maxSidePoseYawDegrees = 45.0;

  /// Minimum eye-open probability when eye check is enforced.
  static const double minEyeOpenProb = 0.50;

  /// Returns `null` if the face passes quality checks, or the highest-priority
  /// [FaceQualityIssue] to show to the user.
  static FaceQualityIssue? evaluate({
    required double left,
    required double top,
    required double right,
    required double bottom,
    required double frameWidth,
    required double frameHeight,
    double? headYaw,
    double? headRoll,
    double? leftEyeOpen,
    double? rightEyeOpen,
    bool checkFrontalYaw = true,
    bool requireEyesOpen = false,
  }) {
    if (frameWidth <= 0 || frameHeight <= 0) {
      return FaceQualityIssue.offCenter;
    }

    final faceWidth = right - left;
    final faceHeight = bottom - top;
    if (faceWidth <= 0 || faceHeight <= 0) {
      return FaceQualityIssue.offCenter;
    }

    if (faceWidth < frameWidth * minWidthRatio) {
      return FaceQualityIssue.tooFar;
    }

    // Allow minor edge overhang (15% of face size) without rejecting, while
    // ensuring the face isn't cut off at the frame border.
    final xMargin = faceWidth * 0.15;
    final yMargin = faceHeight * 0.15;
    if (left < -xMargin ||
        right > frameWidth + xMargin ||
        top < -yMargin ||
        bottom > frameHeight + yMargin) {
      return FaceQualityIssue.offCenter;
    }

    if (headRoll != null && headRoll.abs() > maxRollDegrees) {
      return FaceQualityIssue.headTilted;
    }

    if (headYaw != null) {
      final limit =
          checkFrontalYaw ? maxFrontalYawDegrees : maxSidePoseYawDegrees;
      if (headYaw.abs() > limit) {
        return FaceQualityIssue.notFacingForward;
      }
    }

    if (requireEyesOpen &&
        leftEyeOpen != null &&
        rightEyeOpen != null &&
        (leftEyeOpen < minEyeOpenProb || rightEyeOpen < minEyeOpenProb)) {
      return FaceQualityIssue.eyesClosed;
    }

    return null;
  }

  /// User-facing guidance string for a [FaceQualityIssue].
  static String messageFor(FaceQualityIssue issue) => switch (issue) {
        FaceQualityIssue.tooFar => 'Move closer to the camera',
        FaceQualityIssue.offCenter => 'Center your face in the oval',
        FaceQualityIssue.headTilted => 'Keep your head level',
        FaceQualityIssue.notFacingForward => 'Look straight at the camera',
        FaceQualityIssue.eyesClosed => 'Keep both eyes open',
      };
}
