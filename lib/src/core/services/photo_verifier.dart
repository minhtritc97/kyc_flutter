import 'package:kyc_flutter/src/_internal.dart';

/// Runs face detection on a saved photo, so the flow can check it shows what
/// its step asked for (see [PhotoCheck]).
///
/// It has its own detector: the live one is busy with analysis frames, and
/// this one sees full-resolution stills. It is created on first use.
class PhotoVerifier {
  PhotoVerifier();

  FaceDetector? _detector;
  bool _closed = false;

  /// Detects the faces in the photo at [path]. ML Kit reads the file's EXIF
  /// orientation on both platforms, so the faces come out upright.
  Future<List<Face>> detect(String path) {
    if (_closed) throw StateError('PhotoVerifier is closed');
    final FaceDetector detector = _detector ??= FaceDetector(
      options: FaceDetectorOptions(
        enableClassification: true,
        performanceMode: FaceDetectorMode.accurate,
        minFaceSize: 0.15,
      ),
    );
    return detector.processImage(InputImage.fromFilePath(path));
  }

  /// Releases the detector. Safe to call more than once.
  Future<void> dispose() async {
    _closed = true;
    await _detector?.close();
    _detector = null;
  }
}
