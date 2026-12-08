package com.minhtritc97.kyc_flutter;

import android.content.Context;
import android.graphics.Rect;
import android.hardware.camera2.CameraAccessException;
import android.hardware.camera2.CameraCharacteristics;
import android.hardware.camera2.CameraManager;
import android.os.Build;
import android.util.Size;
import android.util.SizeF;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;

import java.util.HashMap;
import java.util.Map;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/**
 * Reports the front camera's focal length so the Dart side can turn a face's
 * size in pixels into a distance that means the same on every phone.
 *
 * <p>Front cameras differ in field of view by up to ~1.5×, and the share of the
 * frame a face fills changes with it.
 */
public class KycFlutterPlugin implements FlutterPlugin, MethodChannel.MethodCallHandler {
  private static final String CHANNEL = "kyc_flutter/camera_lens";

  @Nullable private MethodChannel channel;
  @Nullable private Context context;

  @Override
  public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
    context = binding.getApplicationContext();
    channel = new MethodChannel(binding.getBinaryMessenger(), CHANNEL);
    channel.setMethodCallHandler(this);
  }

  @Override
  public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
    if (channel != null) channel.setMethodCallHandler(null);
    channel = null;
    context = null;
  }

  @Override
  public void onMethodCall(@NonNull MethodCall call, @NonNull MethodChannel.Result result) {
    if (!"frontCameraLens".equals(call.method)) {
      result.notImplemented();
      return;
    }
    try {
      result.success(frontCameraLens());
    } catch (Exception e) {
      // A lens the Dart side cannot use is the same as no lens: it falls back
      // to its reference camera.
      result.success(null);
    }
  }

  /**
   * The camera camerawesome opens for {@code SensorPosition.front}: CameraX's
   * {@code DEFAULT_FRONT_CAMERA}, i.e. the first front-facing, backward
   * compatible camera in {@link CameraManager#getCameraIdList()} order.
   */
  @Nullable
  private Map<String, Object> frontCameraLens() throws CameraAccessException {
    if (context == null) return null;
    CameraManager manager = (CameraManager) context.getSystemService(Context.CAMERA_SERVICE);
    if (manager == null) return null;
    for (String id : manager.getCameraIdList()) {
      CameraCharacteristics characteristics = manager.getCameraCharacteristics(id);
      Integer facing = characteristics.get(CameraCharacteristics.LENS_FACING);
      if (facing == null || facing != CameraCharacteristics.LENS_FACING_FRONT) continue;
      if (!isBackwardCompatible(characteristics)) continue;
      return lensOf(characteristics);
    }
    return null;
  }

  private static boolean isBackwardCompatible(CameraCharacteristics characteristics) {
    int[] capabilities =
        characteristics.get(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES);
    if (capabilities == null) return true;
    for (int capability : capabilities) {
      if (capability
          == CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES_BACKWARD_COMPATIBLE) {
        return true;
      }
    }
    return false;
  }

  /**
   * The focal length in pixels of the sensor's active array. Prefers the
   * calibrated value (API 28+, in pre-correction active array pixels), then
   * the nominal focal length over the physical sensor width.
   */
  @Nullable
  private static Map<String, Object> lensOf(CameraCharacteristics characteristics) {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
      float[] intrinsics = characteristics.get(CameraCharacteristics.LENS_INTRINSIC_CALIBRATION);
      Rect preCorrection =
          characteristics.get(CameraCharacteristics.SENSOR_INFO_PRE_CORRECTION_ACTIVE_ARRAY_SIZE);
      if (intrinsics != null
          && intrinsics.length >= 2
          && intrinsics[0] > 0
          && preCorrection != null
          && !preCorrection.isEmpty()) {
        return reply(intrinsics[0], preCorrection.width(), preCorrection.height(),
            "intrinsicCalibration");
      }
    }

    float[] focalLengths =
        characteristics.get(CameraCharacteristics.LENS_INFO_AVAILABLE_FOCAL_LENGTHS);
    SizeF physical = characteristics.get(CameraCharacteristics.SENSOR_INFO_PHYSICAL_SIZE);
    Size pixelArray = characteristics.get(CameraCharacteristics.SENSOR_INFO_PIXEL_ARRAY_SIZE);
    Rect active = characteristics.get(CameraCharacteristics.SENSOR_INFO_ACTIVE_ARRAY_SIZE);
    if (focalLengths == null
        || focalLengths.length == 0
        || focalLengths[0] <= 0
        || physical == null
        || physical.getWidth() <= 0
        || pixelArray == null
        || pixelArray.getWidth() <= 0
        || active == null
        || active.isEmpty()) {
      return null;
    }
    // The physical size covers the whole pixel array: millimetres per pixel
    // turns the focal length in mm into pixels of the active array.
    double focalPx = focalLengths[0] / physical.getWidth() * pixelArray.getWidth();
    return reply(focalPx, active.width(), active.height(), "physicalSize");
  }

  private static Map<String, Object> reply(
      double focalPx, int frameWidth, int frameHeight, String source) {
    Map<String, Object> map = new HashMap<>();
    map.put("focalPx", focalPx);
    map.put("frameWidth", (double) frameWidth);
    map.put("frameHeight", (double) frameHeight);
    map.put("source", source);
    return map;
  }
}
