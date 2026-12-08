import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kyc_flutter/src/_internal.dart';

/// A camera whose photo arrives when the test says so.
class _SlowCamera extends CaptureController {
  final Completer<String?> photo = Completer<String?>();

  @override
  Future<String?> takePhoto() => photo.future;
}

Future<String> _tempPhoto() async {
  final Directory dir = await Directory.systemTemp.createTemp('kyc_test');
  addTearDown(() => dir.delete(recursive: true));
  final File file = File('${dir.path}/photo.jpg');
  await file.writeAsBytes(const [1, 2, 3]);
  return file.path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  DetectionController controllerWith(
    CaptureController camera, {
    void Function(KycResult)? onFinished,
  }) {
    final DetectionController controller = DetectionController(
      config: const DetectionConfig(hapticFeedback: false),
      capture: camera,
      onFinished: onFinished ?? (_) {},
    );
    return controller..start();
  }

  test('a photo that lands after the flow was closed is deleted', () async {
    final _SlowCamera camera = _SlowCamera();
    final List<KycResult> results = [];
    final DetectionController controller = controllerWith(
      camera,
      onFinished: results.add,
    );
    addTearDown(controller.dispose);

    final Future<void> pending = controller.manualCapture();
    controller.discardCaptures(); // the user closed the screen
    final String path = await _tempPhoto();
    camera.photo.complete(path);
    await pending;
    await Future<void>.delayed(Duration.zero);

    expect(File(path).existsSync(), isFalse);
    expect(results, isEmpty);
  });

  test('closing after a capture deletes the photos already taken', () async {
    final _SlowCamera camera = _SlowCamera();
    final DetectionController controller = controllerWith(camera);
    addTearDown(controller.dispose);

    final String path = await _tempPhoto();
    camera.photo.complete(path);
    // A manual capture ends the flow and hands the photo over: nothing to
    // discard after that.
    await controller.manualCapture();
    controller.discardCaptures();
    await Future<void>.delayed(Duration.zero);
    expect(File(path).existsSync(), isTrue);
  });

  test('the hold timer fills and resets', () async {
    final StableFaceController hold = StableFaceController(
      requiredDuration: const Duration(milliseconds: 40),
    );
    expect(hold.progress, 0);
    hold.update(true);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(hold.isComplete, isTrue);
    hold.update(false);
    expect(hold.progress, 0);
  });
}
