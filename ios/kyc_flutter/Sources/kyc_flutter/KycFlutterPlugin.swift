import AVFoundation
import Flutter

/// Reports the front camera's focal length so the Dart side can turn a face's
/// size in pixels into a distance that means the same on every iPhone.
///
/// The share of the frame a face fills depends on the lens: the iPhone XS front
/// camera (~32 mm equivalent) shows a face ~1.4× larger than iPhone 11 and later
/// (~23 mm) at the same distance.
public class KycFlutterPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "kyc_flutter/camera_lens",
      binaryMessenger: registrar.messenger()
    )
    registrar.addMethodCallDelegate(KycFlutterPlugin(), channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "frontCameraLens":
      result(Self.frontCameraLens())
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// The focal length, in pixels of the active format, of the camera
  /// camerawesome opens for `SensorPosition.front`: the first front
  /// `builtInWideAngleCamera`. `AVCaptureDevice` instances are shared, so while
  /// camerawesome's session is running `activeFormat` is the format it streams.
  static func frontCameraLens() -> [String: Any]? {
    let discovery = AVCaptureDevice.DiscoverySession(
      deviceTypes: [.builtInWideAngleCamera],
      mediaType: .video,
      position: .front
    )
    guard let device = discovery.devices.first else { return nil }

    let format = device.activeFormat
    let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
    // Horizontal field of view across the format's width. Distortion
    // correction crops the image slightly, and the format reports that too.
    var fieldOfView = format.videoFieldOfView
    if device.isGeometricDistortionCorrectionEnabled,
       format.geometricDistortionCorrectedVideoFieldOfView > 0 {
      fieldOfView = format.geometricDistortionCorrectedVideoFieldOfView
    }
    guard fieldOfView > 0, dimensions.width > 0, dimensions.height > 0 else {
      return nil
    }

    let width = Double(dimensions.width)
    let halfAngle = Double(fieldOfView) * .pi / 360
    // Zoom crops the sensor, which lengthens the effective focal length.
    let focal = width / 2 / tan(halfAngle) * Double(device.videoZoomFactor)
    return [
      "focalPx": focal,
      "frameWidth": width,
      "frameHeight": Double(dimensions.height),
      "source": "avFoundation",
    ]
  }
}
