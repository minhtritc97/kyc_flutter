import 'package:kyc_flutter/src/_internal.dart';

/// Single source of truth for the geometry of the face oval.
///
/// Both the overlay painter (mask + border + progress ring) and any hit-testing
/// logic read the oval from here so they always agree.
class FaceOverlayLayout {
  const FaceOverlayLayout._();

  /// Fraction of the available width the oval spans.
  static const double _widthFactor = 0.74;

  /// Height/width ratio of the oval (portrait, slightly taller than a face).
  static const double _aspectRatio = 1.32;

  /// Vertical bias so the oval sits a little above the exact center, leaving
  /// room for the hint text underneath.
  static const double _verticalBias = -0.04;

  /// Bounds for the width factor once [ovalRect]'s `scale` is applied: below
  /// the minimum the oval reads as a target for a child, above the maximum its
  /// border runs off the screen edge.
  static const double _minWidthFactor = 0.6;
  static const double _maxWidthFactor = 0.9;

  /// The oval never takes more than this share of the screen height: the hint
  /// text sits below it and the progress bar below that. On a short screen
  /// (iPhone 8 / SE) a lens-scaled oval would otherwise run into both.
  static const double _maxHeightFactor = 0.58;

  /// Computes the oval [Rect] for a given [size] (usually the screen size).
  ///
  /// [scale] is the lens magnification ([CameraLens.magnificationFor]): on a
  /// narrow front camera a face at the expected distance looks larger, so the
  /// oval grows to keep "fill the oval" meaning "stand at the right distance".
  static Rect ovalRect(Size size, {double scale = 1}) {
    final double factor = (_widthFactor * scale).clamp(
      _minWidthFactor,
      _maxWidthFactor,
    );
    final double height = min(
      size.width * factor * _aspectRatio,
      size.height * _maxHeightFactor,
    );
    final double width = height / _aspectRatio;
    final double left = (size.width - width) / 2;
    final double top = (size.height - height) / 2 + size.height * _verticalBias;
    return Rect.fromLTWH(left, top, width, height);
  }
}
