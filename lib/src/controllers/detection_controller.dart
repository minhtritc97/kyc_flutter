import 'dart:async';

import 'package:kyc_flutter/src/_internal.dart';

/// Orchestrates the banking-style face authentication flow.
///
/// The screen only has to: (1) feed detected [Face]s in via [onFaces] on every
/// analysis frame, and (2) rebuild its overlay from this controller's state
/// (it is a [ChangeNotifier]). All sequencing, stability timing, capturing and
/// optional liveness detection live here.
class DetectionController extends ChangeNotifier {
  DetectionController({
    required this.config,
    required this.capture,
    required this.onFinished,
  }) {
    _livenessSteps = List.of(config.steps);
    _stable = StableFaceController(requiredDuration: config.farStableDuration);
    // A display ticker independent of the (slower) camera frame rate so the
    // capture ring fills smoothly and completion is checked promptly.
    _ticker = Timer.periodic(const Duration(milliseconds: 33), (_) => _tick());
  }

  final DetectionConfig config;
  final CaptureController capture;

  /// Called once when the flow ends, with the final [KycResult] (outcome status
  /// plus every captured image, each tagged with its capture type/step).
  final void Function(KycResult result) onFinished;

  //* MARK: - Public State (read by the overlay)
  //? =========================================================
  FacePhase get phase => _phase;
  FaceValidationResult get validation => _validation;
  double get stabilityProgress => _stabilityProgress;
  bool get manualCaptureVisible => _manualCaptureVisible;
  bool get isCapturing => _busy;

  /// The liveness step currently being asked of the user, if in that phase.
  KycStep? get currentLivenessStep =>
      _phase == FacePhase.liveness && _livenessIndex < _livenessSteps.length
      ? _livenessSteps[_livenessIndex]
      : null;

  /// The lens distances are measured with: the platform's, once [lens] is set,
  /// otherwise [CameraLens.reference] for the current analysis image.
  CameraLens get effectiveLens => _lens ?? CameraLens.reference(_imageSize);

  /// The front camera's focal length, set by the screen once the platform has
  /// answered. Until then (and when it never does) distances use the
  /// reference lens, i.e. the share-of-frame behaviour of 0.2.x.
  CameraLens? get lens => _lens;
  set lens(CameraLens? value) {
    if (value == _lens) return;
    _lens = value;
    _notify();
  }

  /// The size of the latest analysis image (zero before the first frame).
  Size get imageSize => _imageSize;

  /// How much to scale the on-screen oval so that "the face fills the oval"
  /// still means "the face is at the expected distance": a narrow lens shows
  /// the face larger at the same distance, so its oval grows with it.
  double get ovalScale => effectiveLens.magnificationFor(_imageSize);

  /// Overall progress across the whole flow (0..1), for a top progress bar.
  double get overallProgress {
    final int total = 2 + _livenessSteps.length; // far + near + liveness steps
    return total == 0 ? 0 : (_completedCaptures / total).clamp(0.0, 1.0);
  }

  //* MARK: - Private State
  //? =========================================================
  FacePhase _phase = FacePhase.initializing;
  FaceValidationResult _validation = const FaceValidationResult.invalid(
    FaceIssue.noFace,
  );
  double _stabilityProgress = 0;
  bool _busy = false;
  bool _finished = false;
  bool _manualCaptureVisible = false;

  final List<CapturedImage> _captured = [];
  int _completedCaptures = 0;
  late final StableFaceController _stable;
  late final Timer _ticker;
  Timer? _timeout;

  late final List<KycStep> _livenessSteps;
  int _livenessIndex = 0;
  bool _didCloseEyes = false;
  Size _imageSize = Size.zero;
  CameraLens? _lens;
  bool _disposed = false;

  //* MARK: - Lifecycle
  //? =========================================================
  /// Begins the flow. Call once the camera preview is ready.
  void start() {
    if (_phase != FacePhase.initializing) return;
    _phase = FacePhase.positioningFar;
    _startTimeout();
    _notify();
  }

  /// Jumps straight to the near phase, as if the far photo had been taken.
  @visibleForTesting
  void debugEnterNearPhase() {
    _phase = FacePhase.moveCloser;
  }

  /// A capture awaits the camera for up to 5 s, and the screen can close in
  /// the meantime: notifying a disposed [ChangeNotifier] throws.
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker.cancel();
    _timeout?.cancel();
    super.dispose();
  }

  //* MARK: - Frame Handling
  //? =========================================================
  /// Feeds the faces detected in the latest analysis frame, along with the
  /// [imageSize] they were detected in (needed to normalise the distance).
  void onFaces(List<Face> faces, Size imageSize) {
    _imageSize = imageSize;
    if (_finished || _busy) return;
    switch (_phase) {
      case FacePhase.initializing:
      case FacePhase.completed:
        return;
      case FacePhase.positioningFar:
      case FacePhase.stabilizingFar:
        _handleDistancePhase(faces, isNear: false);
        break;
      case FacePhase.moveCloser:
      case FacePhase.stabilizingNear:
        _handleDistancePhase(faces, isNear: true);
        break;
      case FacePhase.liveness:
        _handleLiveness(faces);
        break;
    }
    _notify();
  }

  /// Drives the far and near capture phases, which share the same shape:
  /// validate -> update the hold -> the ticker fires the capture.
  void _handleDistancePhase(List<Face> faces, {required bool isNear}) {
    _stable.requiredDuration = isNear
        ? config.nearStableDuration
        : config.farStableDuration;
    final FaceValidationResult result = _validate(faces, isNear: isNear);
    _validation = result;
    _stable.update(result.isValid);

    final FacePhase holding = isNear
        ? FacePhase.stabilizingNear
        : FacePhase.stabilizingFar;
    final FacePhase waiting = isNear
        ? FacePhase.moveCloser
        : FacePhase.positioningFar;
    _phase = result.isValid ? holding : waiting;
  }

  /// Validates the current [faces] against the requirements of a distance phase.
  FaceValidationResult _validate(List<Face> faces, {required bool isNear}) {
    if (faces.isEmpty) {
      return const FaceValidationResult.invalid(FaceIssue.noFace);
    }
    if (faces.length > 1) {
      return const FaceValidationResult.invalid(FaceIssue.multipleFaces);
    }
    final Face face = faces.first;
    final double? distance = FaceDetectionService.estimateDistanceCm(
      face,
      _imageSize,
      effectiveLens,
    );
    if (distance == null) {
      return const FaceValidationResult.invalid(FaceIssue.noFace);
    }

    if (!FaceDetectionService.isStraight(face, tolerance: isNear ? 22 : 18)) {
      return FaceValidationResult.invalid(
        FaceIssue.notStraight,
        distanceCm: distance,
      );
    }

    if (isNear) {
      if (distance > config.nearDistanceCm) {
        return FaceValidationResult.invalid(
          FaceIssue.tooFar,
          distanceCm: distance,
        );
      }
      return FaceValidationResult.valid(distance);
    }

    // Far phase: face must be clearly present but not already too close, so the
    // "move closer" gesture into the near phase is meaningful.
    if (distance > config.farMaxDistanceCm) {
      return FaceValidationResult.invalid(
        FaceIssue.tooFar,
        distanceCm: distance,
      );
    }
    if (distance <= config.nearDistanceCm) {
      return FaceValidationResult.invalid(
        FaceIssue.tooClose,
        distanceCm: distance,
      );
    }
    return FaceValidationResult.valid(distance);
  }

  //* MARK: - Ticker (smooth ring + capture trigger)
  //? =========================================================
  void _tick() {
    if (_finished || _busy) return;
    if (_phase == FacePhase.stabilizingFar ||
        _phase == FacePhase.stabilizingNear) {
      _stabilityProgress = _stable.progress;
      if (_stable.isComplete) {
        _capture(isNear: _phase == FacePhase.stabilizingNear);
        return;
      }
      // Drive the capture ring smoothly at the ticker rate.
      _notify();
    } else if (_stabilityProgress != 0) {
      _stabilityProgress = 0;
      _notify();
    }
  }

  //* MARK: - Capture
  //? =========================================================
  Future<void> _capture({required bool isNear}) async {
    if (_busy || _finished) return;
    _busy = true;
    _stable.reset();
    _stabilityProgress = 1;
    _notify();

    final String? path = await capture.takePhoto();
    _addCapture(
      path,
      type: isNear ? KycCaptureType.near : KycCaptureType.far,
      auto: true,
    );
    if (_finished) return;

    _stabilityProgress = 0;
    _stable.reset();

    if (!isNear) {
      _phase = FacePhase.moveCloser;
      _validation = const FaceValidationResult.invalid(FaceIssue.tooFar);
    } else {
      _advanceAfterNear();
    }
    _busy = false;
    _notify();
  }

  void _advanceAfterNear() {
    if (_livenessSteps.isEmpty) {
      _finish(KycStatus.success);
    } else {
      _phase = FacePhase.liveness;
      _livenessIndex = 0;
      _didCloseEyes = false;
    }
  }

  //* MARK: - Liveness Steps
  //? =========================================================
  void _handleLiveness(List<Face> faces) {
    if (faces.length != 1) {
      _validation = FaceValidationResult.invalid(
        faces.isEmpty ? FaceIssue.noFace : FaceIssue.multipleFaces,
      );
      return;
    }
    final Face face = faces.first;
    _validation = const FaceValidationResult.valid();
    final KycStep step = _livenessSteps[_livenessIndex];

    switch (step) {
      case KycStep.blink:
        _detectBlink(face);
        break;
      case KycStep.smile:
        if (FaceDetectionService.isStraight(face, tolerance: 16) &&
            (face.smilingProbability ?? 0) > config.smileThreshold) {
          _completeLivenessStep();
        }
        break;
      case KycStep.turnLeft:
        _detectTurn(face, toLeft: true);
        break;
      case KycStep.turnRight:
        _detectTurn(face, toLeft: false);
        break;
    }
  }

  void _detectBlink(Face face) {
    const double closed = 0.25;
    const double open = 0.75;
    final double left = face.leftEyeOpenProbability ?? 1.0;
    final double right = face.rightEyeOpenProbability ?? 1.0;
    if (!_didCloseEyes) {
      if (left < closed && right < closed) {
        _didCloseEyes = true;
      }
    } else if (left > open && right > open) {
      _didCloseEyes = false;
      _completeLivenessStep();
    }
  }

  void _detectTurn(Face face, {required bool toLeft}) {
    // On iOS the front-camera yaw sign is mirrored relative to Android.
    final bool mirrored = Platform.isIOS;
    final bool wantPositiveYaw = toLeft ? !mirrored : mirrored;
    final double yaw = face.headEulerAngleY ?? 0;
    const double threshold = 32;
    final bool turned = wantPositiveYaw ? yaw > threshold : yaw < -threshold;
    if (turned) _completeLivenessStep();
  }

  Future<void> _completeLivenessStep() async {
    if (_busy || _finished) return;
    _busy = true;
    _notify();

    final String? path = await capture.takePhoto();
    _addCapture(
      path,
      type: KycCaptureType.liveness,
      auto: true,
      step: _livenessSteps[_livenessIndex],
    );
    if (_finished) return;
    _didCloseEyes = false;
    _livenessIndex++;

    if (_livenessIndex >= _livenessSteps.length) {
      _busy = false;
      _finish(KycStatus.success);
    } else {
      _busy = false;
      _notify();
    }
  }

  //* MARK: - Manual Capture Fallback & Timeout
  //? =========================================================
  void _startTimeout() {
    final int? maxSec = config.maxSecToDetect;
    if (maxSec == null) return; // No time limit.
    _timeout = Timer(Duration(seconds: maxSec), () {
      if (_finished) return;
      if (config.allowAfterMaxSec) {
        _manualCaptureVisible = true;
        _notify();
      } else {
        _finish(KycStatus.timeout);
      }
    });
  }

  /// Captures the current frame on the user's demand (manual fallback button).
  Future<void> manualCapture() async {
    if (_busy || _finished) return;
    _busy = true;
    _notify();
    final String? path = await capture.takePhoto();
    _addCapture(path, type: KycCaptureType.manual, auto: false);
    _busy = false;
    _finish(KycStatus.success);
  }

  //* MARK: - Completion
  //? =========================================================
  /// Records a captured image (skipping failed captures) and advances the
  /// overall-progress counter.
  void _addCapture(
    String? path, {
    required KycCaptureType type,
    required bool auto,
    KycStep? step,
  }) {
    if (_finished) {
      // The photo landed after the flow ended (closed or timed out while the
      // camera was still saving it): nobody will receive it.
      if (path != null && path.isNotEmpty) File(path).delete().ignore();
      return;
    }
    _completedCaptures++;
    if (path != null && path.isNotEmpty) {
      if (config.hapticFeedback) HapticFeedback.lightImpact();
      _captured.add(
        CapturedImage(
          imgPath: path,
          didCaptureAutomatically: auto,
          type: type,
          step: step,
        ),
      );
    }
  }

  /// Deletes every photo taken so far. For flows that end without handing the
  /// photos to the caller (closed, swiped back): they sit in the temp
  /// directory, which the OS only clears when it runs short of space.
  void discardCaptures() {
    if (_finished) return;
    _finished = true;
    for (final CapturedImage image in _captured) {
      File(image.imgPath).delete().ignore();
    }
    _captured.clear();
  }

  void _finish(KycStatus status) {
    if (_finished) return;
    _finished = true;
    _phase = FacePhase.completed;
    _timeout?.cancel();
    _notify();
    onFinished(KycResult(status: status, images: List.unmodifiable(_captured)));
  }
}
