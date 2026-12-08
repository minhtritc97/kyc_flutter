/// Tracks how long a face has continuously satisfied the current phase and
/// exposes that as a 0..1 progress value used to drive the capture ring.
///
/// It is purely time-based: feed it a validity signal every frame via [update],
/// and read [progress] on a display ticker for a smooth fill regardless of the
/// (slower) camera analysis frame rate.
class StableFaceController {
  StableFaceController({required this.requiredDuration});

  /// How long the face must stay valid before [isComplete] becomes true.
  Duration requiredDuration;

  /// Monotonic: a wall clock can jump (time sync, the user changing the
  /// time), and a jump mid-hold would fire or stall the capture.
  final Stopwatch _hold = Stopwatch();

  /// Feeds the latest validity signal. A `true` starts (or continues) the hold;
  /// a `false` cancels it immediately.
  void update(bool isValid) {
    if (!isValid) {
      reset();
    } else if (!_hold.isRunning) {
      _hold.start();
    }
  }

  /// Cancels any in-progress hold.
  void reset() => _hold
    ..stop()
    ..reset();

  /// Current hold progress in the range 0..1.
  double get progress {
    if (!_hold.isRunning) return 0;
    final int required = requiredDuration.inMilliseconds;
    if (required <= 0) return 1;
    return (_hold.elapsedMilliseconds / required).clamp(0.0, 1.0);
  }

  /// Whether the face has been held valid for [requiredDuration].
  bool get isComplete => progress >= 1.0;
}
