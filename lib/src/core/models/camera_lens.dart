import 'package:kyc_flutter/src/_internal.dart';

/// Where a [CameraLens] came from.
enum CameraLensSource {
  /// iOS: `AVCaptureDeviceFormat.videoFieldOfView` of the active format.
  avFoundation,

  /// Android: `LENS_INTRINSIC_CALIBRATION` (the calibrated focal length).
  intrinsicCalibration,

  /// Android: `LENS_INFO_AVAILABLE_FOCAL_LENGTHS` over `SENSOR_INFO_PHYSICAL_SIZE`.
  physicalSize,

  /// No lens data: a typical modern front camera is assumed (see
  /// [CameraLens.reference]).
  reference,
}

/// The front camera's focal length, which turns a face size measured in pixels
/// into an angle — and so into a distance that means the same on every phone.
///
/// Why it matters: the share of the frame a face fills depends on the lens as
/// much as on the distance. At the same 40 cm, an iPhone XS front camera (about
/// 32 mm equivalent) shows the face ~1.4× larger than an iPhone 11 or later
/// (about 23 mm), so a threshold expressed as a share of the frame sends XS
/// users much further away than everyone else.
@immutable
class CameraLens {
  const CameraLens({
    required this.focalPx,
    required this.frameSize,
    required this.source,
  });

  /// The focal length, in pixels of [frameSize].
  final double focalPx;

  /// The frame [focalPx] is expressed in, in the sensor's native orientation.
  /// Only its shape matters: [focalFor] rescales to the analysis image.
  final Size frameSize;

  final CameraLensSource source;

  /// Focal length of the assumed "typical" front camera, as a fraction of the
  /// image's long side. It is the iPhone 11-and-later front camera (~23 mm
  /// equivalent on a 4:3 sensor: tan(half long-side FOV) ≈ 0.752), and the
  /// default distances in [DetectionConfig] are derived from it, so a phone
  /// without lens data behaves exactly like the share-of-frame thresholds of
  /// earlier versions did.
  static const double referenceFocalPerLongSide = 0.665;

  /// The assumed lens for an analysis image of [imageSize], used when the
  /// platform reports nothing usable.
  static CameraLens reference(Size imageSize) => CameraLens(
    focalPx: imageSize.longestSide * referenceFocalPerLongSide,
    frameSize: imageSize,
    source: CameraLensSource.reference,
  );

  /// Parses the platform channel reply; `null` when it is missing or not sane.
  static CameraLens? fromMap(Map<Object?, Object?>? map) {
    if (map == null) return null;
    final Object? focal = map['focalPx'];
    final Object? width = map['frameWidth'];
    final Object? height = map['frameHeight'];
    if (focal is! num || width is! num || height is! num) return null;
    final CameraLens lens = CameraLens(
      focalPx: focal.toDouble(),
      frameSize: Size(width.toDouble(), height.toDouble()),
      source: switch (map['source']) {
        'intrinsicCalibration' => CameraLensSource.intrinsicCalibration,
        'physicalSize' => CameraLensSource.physicalSize,
        _ => CameraLensSource.avFoundation,
      },
    );
    return lens.isPlausible ? lens : null;
  }

  /// Rejects values no phone front camera has: some Android HALs report zeros
  /// or a focal length in the wrong unit, and a bad lens is worse than the
  /// reference one. Accepts a long-side field of view of 40°–130°.
  bool get isPlausible {
    if (focalPx <= 0 || frameSize.isEmpty) return false;
    final double fov = longSideFovDegrees;
    return fov >= 40 && fov <= 130;
  }

  /// Field of view across the frame's long side, in degrees.
  double get longSideFovDegrees =>
      2 * atan(frameSize.longestSide / 2 / focalPx) * 180 / pi;

  /// The focal length in pixels of an analysis image of [imageSize].
  ///
  /// The image is assumed to be the frame centre-cropped to the image's aspect
  /// ratio, then scaled: a 16:9 stream from a 4:3 sensor keeps the long side
  /// and crops the short one. Comparing long side to long side makes it
  /// independent of portrait/landscape.
  double focalFor(Size imageSize) {
    if (imageSize.isEmpty) return focalPx;
    final double scale = max(
      imageSize.longestSide / frameSize.longestSide,
      imageSize.shortestSide / frameSize.shortestSide,
    );
    return focalPx * scale;
  }

  /// How much larger a face appears on this lens than on the [reference] one
  /// at the same distance (1.0 == the same). Used to size the on-screen oval.
  double magnificationFor(Size imageSize) {
    if (imageSize.isEmpty) return 1;
    return focalFor(imageSize) / reference(imageSize).focalPx;
  }

  @override
  String toString() =>
      'CameraLens(${source.name}, focal ${focalPx.toStringAsFixed(0)} px of '
      '${frameSize.width.toInt()}×${frameSize.height.toInt()}, '
      '${longSideFovDegrees.toStringAsFixed(1)}° long side)';
}
