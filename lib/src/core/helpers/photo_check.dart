import 'package:kyc_flutter/src/_internal.dart';

/// What a captured photo has to show for the step it was taken for.
enum PhotoExpectation {
  /// Looking at the camera with both eyes open: the far and near captures,
  /// and the photo taken after a blink.
  eyesOpen,

  /// Still smiling when the shutter fired.
  smile,

  /// Still turned to the side when the shutter fired.
  turned;

  /// The expectation for a liveness [step].
  static PhotoExpectation forStep(KycStep step) {
    switch (step) {
      case KycStep.blink:
        return PhotoExpectation.eyesOpen;
      case KycStep.smile:
        return PhotoExpectation.smile;
      case KycStep.turnLeft:
      case KycStep.turnRight:
        return PhotoExpectation.turned;
    }
  }
}

/// How well a saved photo matches its [PhotoExpectation].
///
/// The live analysis frame a capture is decided on is already ~100–250 ms old,
/// and the still lands a few hundred ms after that: long enough for a blink, or
/// for a smile or a head turn to end. So the saved photo itself is checked.
/// The thresholds are looser than the live ones: the live check proved the
/// gesture, this one only asks that the photo still shows it.
class PhotoCheck {
  const PhotoCheck({required this.passed, required this.score});

  /// Whether the photo shows what its step asked for.
  final bool passed;

  /// 0..1, higher is better. Picks the best photo when none passes.
  final double score;

  /// Minimum ML Kit eye-open probability, for each eye, of an open eye.
  /// Open eyes typically read above 0.9, a squint around 0.4–0.6.
  static const double eyesOpenThreshold = 0.6;

  /// Max yaw / pitch, in degrees, of a photo that counts as looking straight.
  static const double straightTolerance = 22;

  /// Min absolute yaw, in degrees, of a photo that still shows a head turn
  /// (the live check asks for 32).
  static const double turnedYaw = 25;

  /// Share of [DetectionConfig.smileThreshold] the photo's smile must reach.
  static const double smileRatio = 0.8;

  /// Checks the faces ML Kit found in a photo against [expectation].
  ///
  /// The largest face is the user's: the live flow already insisted on one
  /// face, and a still may pick up a small one in the background.
  factory PhotoCheck.evaluate(
    List<Face> faces,
    PhotoExpectation expectation, {
    required double smileThreshold,
  }) {
    if (faces.isEmpty) return const PhotoCheck(passed: false, score: 0);
    final Face face = faces.reduce((a, b) => _area(b) > _area(a) ? b : a);

    switch (expectation) {
      case PhotoExpectation.eyesOpen:
        // Unknown (null) counts as closed: nothing says the eyes are open.
        final double eyes = min(
          face.leftEyeOpenProbability ?? 0,
          face.rightEyeOpenProbability ?? 0,
        );
        final bool straight = FaceDetectionService.isStraight(
          face,
          tolerance: straightTolerance,
        );
        return PhotoCheck(
          passed: straight && eyes >= eyesOpenThreshold,
          score: straight ? eyes : eyes / 2,
        );
      case PhotoExpectation.smile:
        final double smile = face.smilingProbability ?? 0;
        return PhotoCheck(
          passed: smile >= smileThreshold * smileRatio,
          score: smile,
        );
      case PhotoExpectation.turned:
        // Absolute: the saved photo may be mirrored, which flips the sign.
        final double yaw = (face.headEulerAngleY ?? 0).abs();
        return PhotoCheck(
          passed: yaw >= turnedYaw,
          score: (yaw / turnedYaw).clamp(0.0, 1.0),
        );
    }
  }

  static double _area(Face face) =>
      face.boundingBox.width * face.boundingBox.height;

  @override
  String toString() => 'PhotoCheck(passed: $passed, score: $score)';
}
