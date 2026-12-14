import 'package:kyc_flutter/src/_internal.dart';

class DetectionConfig {
  /// Optional liveness challenges to run after the mandatory "look straight"
  /// far and near captures, in the given order. Leave empty for face framing
  /// only (no extra challenges).
  final List<KycStep> steps;

  /// Timeout (in seconds) for the whole detection flow. When it elapses, the
  /// flow either shows a manual capture button ([allowAfterMaxSec] is `true`)
  /// or ends with [KycStatus.timeout].
  ///
  /// `null` (the default) means **no time limit** — the flow runs until the
  /// user completes or cancels it.
  final int? maxSecToDetect;

  /// A boolean value that deinfes whether to allow the user to click the selfie even if the face is not detected.
  final bool allowAfterMaxSec;

  /// Icon color of the button that will come after the [maxSecToDetect] is completed.
  final Color? captureButtonColor;

  /// All user-facing strings shown during the flow. Defaults to English; pass a
  /// customized [KycStrings] to localize or reword the on-screen guidance.
  final KycStrings strings;

  /// The furthest the face may be for the *far* capture, in centimetres.
  /// Further than this the user is asked to move closer. Default *63*.
  ///
  /// Distances are estimated from the face's size **and the camera's focal
  /// length**, so the same value means the same distance on every phone — a
  /// share-of-the-frame threshold does not, because front cameras differ in
  /// field of view by up to ~1.5×. The estimate assumes an average adult face
  /// width, so for one person it can be off by ±10–15%, the same on every
  /// device. The defaults match the share-of-frame thresholds of 0.2.x
  /// (0.28 / 0.50 of the frame's short side) on a typical modern front camera.
  final double farMaxDistanceCm;

  /// The boundary between the two captures, in centimetres: the *far* capture
  /// needs the face further than this (closer and the user is asked to back
  /// off), the *near* capture needs it at this distance or closer.
  /// Default *35.5*.
  final double nearDistanceCm;

  /// Shows the measured distance and the camera lens the estimate is based on,
  /// on top of the preview. For tuning [farMaxDistanceCm] / [nearDistanceCm]
  /// on real devices; leave it off in production. Default *false*.
  final bool showDebugInfo;

  /// How long a valid far face must be held steady before it is captured.
  /// Default *2.5s*.
  final Duration farStableDuration;

  /// How long a valid near face must be held steady before it is captured.
  /// Default *2s*.
  final Duration nearStableDuration;

  /// Minimum ML Kit `smilingProbability` (0..1) required to pass the
  /// [KycStep.smile] step. Higher == the user must smile more clearly.
  /// Default *0.5*.
  final double smileThreshold;

  /// Whether the front camera is mirrored (selfie-style). Applied to both the
  /// live preview and the saved photos, so captured images match exactly what
  /// the user saw on screen. Default *true*.
  final bool mirrorFrontCamera;

  /// A light haptic tick whenever a photo is taken. The user is holding still
  /// and looking at the camera, not the screen, so this is the one signal they
  /// get that a capture happened. Default *true*.
  final bool hapticFeedback;

  /// Checks each automatic photo after it is saved, and retakes it (up to 3
  /// shots in all) when it does not show what its step asked for: eyes open
  /// and looking straight for the far, near and blink photos, a smile for the
  /// smile step, a turned head for the turn steps.
  ///
  /// The shutter fires a few hundred ms after the frame that decided it, long
  /// enough for a blink, so without this a user who blinks a lot can end up
  /// with closed eyes in the photo. A retake costs one more shot and happens
  /// without the user redoing anything. When no shot passes, the best one is
  /// kept and the flow goes on: the gesture was already proven live.
  ///
  /// Turn it off to hand over the first shot as is. Default *true*.
  final bool verifyCapturedPhotos;

  const DetectionConfig({
    this.steps = const [],
    this.maxSecToDetect,
    this.allowAfterMaxSec = false,
    this.captureButtonColor,
    this.strings = const KycStrings(),
    this.farMaxDistanceCm = 63,
    this.nearDistanceCm = 35.5,
    this.showDebugInfo = false,
    this.farStableDuration = const Duration(milliseconds: 2500),
    this.nearStableDuration = const Duration(milliseconds: 2000),
    this.smileThreshold = 0.5,
    this.mirrorFrontCamera = true,
    this.hapticFeedback = true,
    this.verifyCapturedPhotos = true,
  }) : assert(
         nearDistanceCm > 0 && farMaxDistanceCm > nearDistanceCm,
         'farMaxDistanceCm must be greater than nearDistanceCm',
       );
}
