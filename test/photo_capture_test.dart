import 'package:flutter_test/flutter_test.dart';
import 'package:kyc_flutter/src/_internal.dart';

const Size _image = Size(720, 1280);

Face _face({
  double? leftEye = 0.95,
  double? rightEye = 0.95,
  double? smile = 0.1,
  double yaw = 0,
  double pitch = 0,
  double width = 300,
}) {
  return Face(
    boundingBox: Rect.fromLTWH(100, 300, width, width * 1.2),
    landmarks: const {},
    contours: const {},
    headEulerAngleX: pitch,
    headEulerAngleY: yaw,
    leftEyeOpenProbability: leftEye,
    rightEyeOpenProbability: rightEye,
    smilingProbability: smile,
  );
}

Face _closedEyes() => _face(leftEye: 0.05, rightEye: 0.05);

/// A camera that saves a new temp file for every shot.
class _Camera extends CaptureController {
  _Camera(this.dir, {this.fails = false});

  final Directory dir;
  final bool fails;
  final List<String> shots = [];

  @override
  Future<String?> takePhoto() async {
    if (fails) {
      shots.add('');
      return null;
    }
    final File file = File('${dir.path}/shot_${shots.length}.jpg');
    await file.writeAsBytes(const [1, 2, 3]);
    shots.add(file.path);
    return file.path;
  }
}

/// Answers each shot, in order, with the next queued face list (the last one
/// repeats), or throws when [throws] is set.
class _Verifier extends PhotoVerifier {
  _Verifier(this.answers, {this.throws = false});

  final List<List<Face>> answers;
  final bool throws;
  int calls = 0;

  @override
  Future<List<Face>> detect(String path) async {
    calls++;
    if (throws) throw StateError('detector failed');
    return answers[min(calls - 1, answers.length - 1)];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('kyc_photo_test');
  });
  tearDown(() => dir.delete(recursive: true));

  group('PhotoCheck', () {
    PhotoCheck check(List<Face> faces, PhotoExpectation e) =>
        PhotoCheck.evaluate(faces, e, smileThreshold: 0.5);

    test('eyes open and straight passes', () {
      expect(check([_face()], PhotoExpectation.eyesOpen).passed, isTrue);
    });

    test('closed, half-closed or unknown eyes fail', () {
      expect(check([_closedEyes()], PhotoExpectation.eyesOpen).passed, isFalse);
      expect(
        check([
          _face(leftEye: 0.9, rightEye: 0.3),
        ], PhotoExpectation.eyesOpen).passed,
        isFalse,
      );
      expect(
        check([_face(leftEye: null)], PhotoExpectation.eyesOpen).passed,
        isFalse,
      );
    });

    test('eyes open but looking away fails, and scores lower', () {
      final PhotoCheck away = check([
        _face(yaw: 30),
      ], PhotoExpectation.eyesOpen);
      expect(away.passed, isFalse);
      expect(
        away.score,
        lessThan(check([_face()], PhotoExpectation.eyesOpen).score),
      );
    });

    test('no face fails with the lowest score', () {
      final PhotoCheck none = check([], PhotoExpectation.eyesOpen);
      expect(none.passed, isFalse);
      expect(none.score, 0);
    });

    test('the largest face is the one checked', () {
      // A small face in the background, eyes closed, next to the user's.
      final Face background = Face(
        boundingBox: const Rect.fromLTWH(0, 0, 40, 50),
        landmarks: const {},
        contours: const {},
        leftEyeOpenProbability: 0.05,
        rightEyeOpenProbability: 0.05,
      );
      final Face user = _face(width: 500);
      expect(
        check([background, user], PhotoExpectation.eyesOpen).passed,
        isTrue,
      );
      expect(
        check([user, background], PhotoExpectation.eyesOpen).passed,
        isTrue,
      );
    });

    test('smile passes from 80% of the live threshold', () {
      expect(
        check([_face(smile: 0.41)], PhotoExpectation.smile).passed,
        isTrue,
      );
      expect(
        check([_face(smile: 0.3)], PhotoExpectation.smile).passed,
        isFalse,
      );
    });

    test('a turn counts either way, since the photo may be mirrored', () {
      expect(check([_face(yaw: 28)], PhotoExpectation.turned).passed, isTrue);
      expect(check([_face(yaw: -28)], PhotoExpectation.turned).passed, isTrue);
      expect(check([_face(yaw: 10)], PhotoExpectation.turned).passed, isFalse);
    });
  });

  group('blink step', () {
    late _Camera camera;
    late DetectionController controller;
    late List<KycResult> results;

    setUp(() {
      camera = _Camera(dir);
      results = [];
      controller = DetectionController(
        config: const DetectionConfig(
          steps: [KycStep.blink],
          hapticFeedback: false,
        ),
        capture: camera,
        verifier: _Verifier([
          [_face()],
        ]),
        onFinished: results.add,
      )..debugEnterLiveness();
    });
    tearDown(() => controller.dispose());

    Future<void> openFor(Duration duration) async {
      final Stopwatch watch = Stopwatch()..start();
      while (watch.elapsed < duration) {
        controller.onFaces([_face()], _image);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }

    test('does not shoot on the first open frame after a blink', () async {
      controller.onFaces([_closedEyes()], _image);
      expect(controller.awaitingEyesOpen, isTrue);
      controller.onFaces([_face()], _image);
      await Future<void>.delayed(Duration.zero);
      expect(camera.shots, isEmpty);
    });

    test('shoots once the eyes stayed open', () async {
      controller.onFaces([_closedEyes()], _image);
      await openFor(
        DetectionController.eyesOpenHoldDuration +
            const Duration(milliseconds: 100),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(camera.shots, hasLength(1));
      expect(results.single.images.single.step, KycStep.blink);
    });

    test('blinking again restarts the wait for open eyes', () async {
      controller.onFaces([_closedEyes()], _image);
      for (int i = 0; i < 4; i++) {
        await openFor(const Duration(milliseconds: 200));
        controller.onFaces([_closedEyes()], _image);
      }
      expect(camera.shots, isEmpty);
      expect(controller.awaitingEyesOpen, isTrue);
    });

    test('unknown eyes neither start nor keep the wait', () async {
      controller.onFaces([_face(leftEye: null, rightEye: null)], _image);
      expect(controller.awaitingEyesOpen, isFalse);

      controller.onFaces([_closedEyes()], _image);
      await openFor(const Duration(milliseconds: 250));
      controller.onFaces([_face(leftEye: null)], _image);
      await openFor(const Duration(milliseconds: 200));
      expect(camera.shots, isEmpty);
    });
  });

  group('photo check and retakes', () {
    Future<KycResult> runBlink(
      _Camera camera,
      PhotoVerifier verifier, {
      bool verify = true,
    }) async {
      final List<KycResult> results = [];
      final DetectionController controller = DetectionController(
        config: DetectionConfig(
          steps: const [KycStep.blink],
          hapticFeedback: false,
          verifyCapturedPhotos: verify,
        ),
        capture: camera,
        verifier: verifier,
        onFinished: results.add,
      )..debugEnterLiveness();
      addTearDown(controller.dispose);

      controller.onFaces([_closedEyes()], _image);
      final Stopwatch watch = Stopwatch()..start();
      while (results.isEmpty && watch.elapsed < const Duration(seconds: 3)) {
        if (!controller.isCapturing) controller.onFaces([_face()], _image);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      return results.single;
    }

    test('a closed-eyes shot is retaken and deleted', () async {
      final _Camera camera = _Camera(dir);
      final _Verifier verifier = _Verifier([
        [_closedEyes()],
        [_face()],
      ]);
      final KycResult result = await runBlink(camera, verifier);

      expect(camera.shots, hasLength(2));
      expect(result.images.single.imgPath, camera.shots[1]);
      await Future<void>.delayed(Duration.zero);
      expect(File(camera.shots[0]).existsSync(), isFalse);
    });

    test(
      'when no shot passes, the best one is kept and the flow goes on',
      () async {
        final _Camera camera = _Camera(dir);
        final _Verifier verifier = _Verifier([
          [_face(leftEye: 0.3, rightEye: 0.3)],
          [_face(leftEye: 0.5, rightEye: 0.5)], // best, still under 0.6
          [_closedEyes()],
        ]);
        final KycResult result = await runBlink(camera, verifier);

        expect(result.status, KycStatus.success);
        expect(camera.shots, hasLength(DetectionController.maxPhotoAttempts));
        expect(result.images.single.imgPath, camera.shots[1]);
        await Future<void>.delayed(Duration.zero);
        expect(File(camera.shots[0]).existsSync(), isFalse);
        expect(File(camera.shots[1]).existsSync(), isTrue);
        expect(File(camera.shots[2]).existsSync(), isFalse);
      },
    );

    test('a failing check keeps the shot instead of blocking', () async {
      final _Camera camera = _Camera(dir);
      final KycResult result = await runBlink(
        camera,
        _Verifier(const [], throws: true),
      );
      expect(camera.shots, hasLength(1));
      expect(result.images.single.imgPath, camera.shots.single);
    });

    test('a camera failure is not retried', () async {
      final _Camera camera = _Camera(dir, fails: true);
      final _Verifier verifier = _Verifier([
        [_face()],
      ]);
      final KycResult result = await runBlink(camera, verifier);
      expect(camera.shots, hasLength(1));
      expect(verifier.calls, 0);
      expect(result.images, isEmpty);
    });

    test('verifyCapturedPhotos: false hands over the first shot', () async {
      final _Camera camera = _Camera(dir);
      final _Verifier verifier = _Verifier([
        [_closedEyes()],
      ]);
      final KycResult result = await runBlink(camera, verifier, verify: false);
      expect(camera.shots, hasLength(1));
      expect(verifier.calls, 0);
      expect(result.images.single.imgPath, camera.shots.single);
    });
  });
}
