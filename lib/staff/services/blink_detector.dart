// lib/services/blink_detector.dart
//
// Pure Dart class — no Flutter imports — so it can be unit tested easily.
//
// Blink state machine:
//   waitingOpen -> (left > kEyeOpenThreshold && right > kEyeOpenThreshold)
//   open        -> (left < kEyeClosedThreshold && right < kEyeClosedThreshold)
//   closed      -> (left > kEyeOpenThreshold && right > kEyeOpenThreshold)
//   blinkDone   -> terminal state until reset()

/// Eye-open probability threshold above which eyes are considered open.
const double kEyeOpenThreshold = 0.7;

/// Eye-open probability threshold below which eyes are considered closed.
const double kEyeClosedThreshold = 0.3;

/// Distinct states in the blink check pipeline.
enum BlinkState {
  /// Waiting for the initial "both eyes open" baseline.
  waitingOpen,

  /// Both eyes confirmed open — waiting for eyes to close.
  open,

  /// Both eyes confirmed closed — waiting for eyes to re-open.
  closed,

  /// Blink completed successfully (open -> closed -> open).
  blinkDone,
}

/// Lightweight state machine that tracks a single blink gesture.
///
/// Call [update] on every face frame that arrives.
/// Read [state] to know the current phase.
/// Call [reset] when the face is lost, multiple faces appear, or tracking ID changes.
class BlinkDetector {
  BlinkState _state = BlinkState.waitingOpen;

  BlinkState get state => _state;

  bool get isDone => _state == BlinkState.blinkDone;

  /// Process one frame's eye-open probabilities (0.0–1.0, or null).
  /// Returns the resulting [BlinkState].
  BlinkState update({required double? leftProb, required double? rightProb}) {
    if (leftProb == null || rightProb == null) return _state;

    final bothOpen = leftProb > kEyeOpenThreshold && rightProb > kEyeOpenThreshold;
    final bothClosed =
        leftProb < kEyeClosedThreshold && rightProb < kEyeClosedThreshold;

    switch (_state) {
      case BlinkState.waitingOpen:
        if (bothOpen) {
          _state = BlinkState.open;
        }
      case BlinkState.open:
        if (bothClosed) {
          _state = BlinkState.closed;
        }
      case BlinkState.closed:
        if (bothOpen) {
          _state = BlinkState.blinkDone;
        }
      case BlinkState.blinkDone:
        break;
    }

    return _state;
  }

  /// Reset the state machine back to [BlinkState.waitingOpen].
  void reset() => _state = BlinkState.waitingOpen;
}
