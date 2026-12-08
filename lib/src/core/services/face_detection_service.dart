import 'package:kyc_flutter/src/_internal.dart';

/// Thin wrapper around ML Kit's [FaceDetector] plus the pure geometry helpers
/// used by the banking flow to reason about a face (distance & pose).
///
/// This class holds no UI or flow state; it only turns pixels into [Face]s and
/// exposes stateless measurements over a [Face].
class FaceDetectionService {
  FaceDetectionService();

  final FaceDetector _detector = FaceDetector(
    options: FaceDetectorOptions(
      // Only the bounding box, head angles and the eye/smile probabilities
      // are read. Landmarks and tracking cost time on every frame for nothing
      // — most on the older phones that are already the slowest.
      enableContours: false,
      enableClassification: true,
      enableTracking: false,
      enableLandmarks: false,
      performanceMode: FaceDetectorMode.accurate,
      // Keep this small so faces are detected at a comfortable arm's length,
      // not only when they already fill the frame.
      minFaceSize: 0.15,
    ),
  );

  /// Detects all faces in [image].
  Future<List<Face>> detect(InputImage image) => _detector.processImage(image);

  /// Releases the underlying detector. Safe to call more than once.
  Future<void> dispose() => _detector.close();

  /// Average adult face width as ML Kit's bounding box measures it, in cm.
  /// Only the absolute scale of [estimateDistanceCm] depends on it; whether a
  /// face passes is decided against thresholds derived with the same value.
  static const double assumedFaceWidthCm = 15;

  /// Estimated camera-to-face distance in centimetres, or `null` when the face
  /// or the image has no size.
  ///
  /// Pinhole model: a face [assumedFaceWidthCm] wide at distance `d` spans
  /// `focal * width / d` pixels. The focal length is what makes it the same on
  /// every phone: a share-of-the-frame measure changes with the lens, so a
  /// narrow front camera (iPhone XS) reads "too close" at a distance a wide one
  /// (iPhone 11+) calls fine.
  static double? estimateDistanceCm(
    Face face,
    Size imageSize,
    CameraLens lens,
  ) {
    final double faceWidth = face.boundingBox.width;
    if (faceWidth <= 0 || imageSize.isEmpty) return null;
    return assumedFaceWidthCm * lens.focalFor(imageSize) / faceWidth;
  }

  /// Whether [face] is looking roughly straight at the camera within [tolerance]
  /// degrees of yaw (Y) and pitch (X).
  static bool isStraight(Face face, {double tolerance = 12}) {
    final double yaw = (face.headEulerAngleY ?? 0).abs();
    final double pitch = (face.headEulerAngleX ?? 0).abs();
    return yaw <= tolerance && pitch <= tolerance;
  }
}
