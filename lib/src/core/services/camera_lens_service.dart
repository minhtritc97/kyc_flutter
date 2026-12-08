import 'package:kyc_flutter/src/_internal.dart';

/// Reads the front camera's focal length from the platform.
///
/// camerawesome does not expose lens data, so the package ships a small native
/// side of its own (`KycFlutterPlugin` on iOS and Android). It answers for the
/// camera camerawesome opens for `SensorPosition.front`: the first front
/// wide-angle `AVCaptureDevice` on iOS, the first front-facing camera id on
/// Android. Call it once the preview is running — on iOS the device reports
/// the format the session actually streams.
///
/// Never throws: no plugin (tests, unsupported platforms), a platform error, or
/// a value no front camera has all come back as `null`, and the caller falls
/// back to [CameraLens.reference].
class CameraLensService {
  const CameraLensService();

  @visibleForTesting
  static const MethodChannel channel = MethodChannel('kyc_flutter/camera_lens');

  Future<CameraLens?> frontCameraLens() async {
    if (kIsWeb) return null;
    if (defaultTargetPlatform != TargetPlatform.iOS &&
        defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }
    try {
      final Map<Object?, Object?>? reply = await channel
          .invokeMethod<Map<Object?, Object?>>('frontCameraLens');
      final CameraLens? lens = CameraLens.fromMap(reply);
      if (kDebugMode) {
        debugPrint('[kyc_flutter] front camera lens: ${lens ?? 'unavailable'}');
      }
      return lens;
    } catch (error) {
      if (kDebugMode) debugPrint('[kyc_flutter] lens lookup failed: $error');
      return null;
    }
  }
}
