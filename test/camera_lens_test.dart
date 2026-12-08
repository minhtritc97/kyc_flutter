import 'package:flutter_test/flutter_test.dart';
import 'package:kyc_flutter/src/_internal.dart';

/// A portrait 16:9 analysis frame, as camerawesome streams it.
const Size _image = Size(720, 1280);

/// iPhone 11 and later: ~23 mm equivalent on a 4:3 sensor.
final CameraLens _wide = _lensWithLongSideFov(73.9);

/// iPhone XS / XS Max: ~32 mm equivalent on a 4:3 sensor.
final CameraLens _narrow = _lensWithLongSideFov(56.8);

CameraLens _lensWithLongSideFov(double degrees) {
  const Size frame = Size(1920, 1440);
  return CameraLens(
    focalPx: frame.width / 2 / tan(degrees * pi / 360),
    frameSize: frame,
    source: CameraLensSource.avFoundation,
  );
}

/// A face looking straight at the camera whose bounding box spans [widthPx].
Face _face(double widthPx) => Face(
  boundingBox: Rect.fromLTWH(100, 300, widthPx, widthPx * 1.3),
  landmarks: const {},
  contours: const {},
  headEulerAngleX: 0,
  headEulerAngleY: 0,
);

/// The face a lens sees at [distanceCm], for an average face width.
Face _faceAt(CameraLens lens, double distanceCm) => _face(
  FaceDetectionService.assumedFaceWidthCm * lens.focalFor(_image) / distanceCm,
);

/// Runs one frame through a fresh controller in [phase] and returns the result.
FaceValidationResult _validate(
  Face face, {
  CameraLens? lens,
  bool near = false,
}) {
  final DetectionController controller = DetectionController(
    config: const DetectionConfig(),
    capture: CaptureController(),
    onFinished: (_) {},
  );
  addTearDown(controller.dispose);
  controller
    ..lens = lens
    ..start();
  if (near) controller.debugEnterNearPhase();
  controller.onFaces([face], _image);
  return controller.validation;
}

void main() {
  group('reference lens keeps the 0.2.x behaviour', () {
    // 0.2.x: far needs a face 0.28–0.50 of the frame's short side, near ≥ 0.50.
    FaceIssue far(double share) =>
        _validate(_face(share * _image.shortestSide)).issue;
    FaceIssue near(double share) =>
        _validate(_face(share * _image.shortestSide), near: true).issue;

    test('far capture', () {
      expect(far(0.27), FaceIssue.tooFar);
      expect(far(0.29), FaceIssue.none);
      expect(far(0.49), FaceIssue.none);
      expect(far(0.51), FaceIssue.tooClose);
    });

    test('near capture', () {
      expect(near(0.49), FaceIssue.tooFar);
      expect(near(0.51), FaceIssue.none);
    });
  });

  group('distance means the same on every lens', () {
    test('a narrow and a wide front camera estimate the same distance', () {
      for (final double cm in <double>[25, 40, 55]) {
        expect(
          _validate(_faceAt(_narrow, cm), lens: _narrow).distanceCm,
          closeTo(cm, 0.01),
        );
        expect(
          _validate(_faceAt(_wide, cm), lens: _wide).distanceCm,
          closeTo(cm, 0.01),
        );
      }
    });

    test('at 40 cm the far capture passes on both lenses', () {
      expect(
        _validate(_faceAt(_narrow, 40), lens: _narrow).issue,
        FaceIssue.none,
      );
      expect(_validate(_faceAt(_wide, 40), lens: _wide).issue, FaceIssue.none);
    });

    test('without the lens, the narrow camera at 40 cm reads as too close', () {
      // The bug this release fixes: the XS face fills more of the frame.
      expect(_validate(_faceAt(_narrow, 40)).issue, FaceIssue.tooClose);
    });
  });

  group('CameraLens', () {
    test('focalFor keeps the long side of a 4:3 frame cropped to 16:9', () {
      const CameraLens lens = CameraLens(
        focalPx: 3000,
        frameSize: Size(4032, 3024),
        source: CameraLensSource.intrinsicCalibration,
      );
      expect(lens.focalFor(_image), closeTo(3000 * 1280 / 4032, 1e-9));
      // Orientation does not matter.
      expect(lens.focalFor(const Size(1280, 720)), lens.focalFor(_image));
    });

    test('the reference lens is the typical modern front camera', () {
      expect(
        CameraLens.reference(_image).focalPx,
        closeTo(_wide.focalFor(_image), 1),
      );
      expect(_wide.magnificationFor(_image), closeTo(1, 0.01));
      expect(_narrow.magnificationFor(_image), closeTo(1.39, 0.01));
    });

    test('fromMap parses a platform reply', () {
      final CameraLens? lens = CameraLens.fromMap(const {
        'focalPx': 1400.0,
        'frameWidth': 1920.0,
        'frameHeight': 1080.0,
        'source': 'physicalSize',
      });
      expect(lens?.source, CameraLensSource.physicalSize);
      expect(lens?.focalPx, 1400);
    });

    test('fromMap rejects values no front camera has', () {
      expect(CameraLens.fromMap(null), isNull);
      expect(CameraLens.fromMap(const {'focalPx': 'x'}), isNull);
      // Zero focal length, and a focal length in the wrong unit (mm).
      for (final double focal in <double>[0, 4.2]) {
        expect(
          CameraLens.fromMap({
            'focalPx': focal,
            'frameWidth': 1920.0,
            'frameHeight': 1080.0,
          }),
          isNull,
        );
      }
    });
  });

  group('oval', () {
    test('grows with the lens, within the screen', () {
      const Size screen = Size(400, 900);
      expect(
        FaceOverlayLayout.ovalRect(screen).width,
        closeTo(400 * 0.74, 1e-9),
      );
      expect(
        FaceOverlayLayout.ovalRect(screen, scale: 1.1).width,
        closeTo(400 * 0.74 * 1.1, 1e-9),
      );
      expect(
        FaceOverlayLayout.ovalRect(screen, scale: 1.39).width,
        closeTo(400 * 0.9, 1e-9),
      );
    });

    test('never taller than 58% of a short screen', () {
      // iPhone 8 / SE: narrow front camera, short screen. The hint text and
      // the progress bar sit below the oval.
      const Size screen = Size(375, 667);
      final Rect oval = FaceOverlayLayout.ovalRect(screen, scale: 1.39);
      expect(oval.height, closeTo(667 * 0.58, 1e-9));
      expect(oval.width / oval.height, closeTo(1 / 1.32, 1e-9));
    });
  });

  group('CameraLensService', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final TestDefaultBinaryMessenger messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(CameraLensService.channel, null);
    });

    test('reads the lens on iOS and Android', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      messenger.setMockMethodCallHandler(CameraLensService.channel, (
        call,
      ) async {
        expect(call.method, 'frontCameraLens');
        return {
          'focalPx': 1400.0,
          'frameWidth': 1920.0,
          'frameHeight': 1080.0,
          'source': 'intrinsicCalibration',
        };
      });
      final CameraLens? lens = await const CameraLensService()
          .frontCameraLens();
      expect(lens?.source, CameraLensSource.intrinsicCalibration);
    });

    test('never throws', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      messenger.setMockMethodCallHandler(
        CameraLensService.channel,
        (_) async => throw PlatformException(code: 'boom'),
      );
      expect(await const CameraLensService().frontCameraLens(), isNull);
      messenger.setMockMethodCallHandler(CameraLensService.channel, null);
      // No plugin registered at all.
      expect(await const CameraLensService().frontCameraLens(), isNull);
    });

    test('other platforms do not ask', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      messenger.setMockMethodCallHandler(
        CameraLensService.channel,
        (_) async => fail('should not be called'),
      );
      expect(await const CameraLensService().frontCameraLens(), isNull);
    });
  });
}
