# kyc_flutter

A drop-in Flutter KYC / face-liveness screen. Call one method, the package opens
a full-screen camera flow (banking-style oval overlay), guides the user through
framing their face and optional liveness challenges, and returns the captured
images.

<p align="center">
  <img src="https://raw.githubusercontent.com/minhtritc97/kyc_flutter/main/doc/demo.gif" alt="kyc_flutter demo" width="280" />
</p>

## Features

- One-call API: `KycFlutter.instance.startKyc(context, config: ...)`.
- Mandatory **look-straight** framing captures (far, then near) run first.
- Optional liveness challenges: **blink, smile, turn left, turn right**.
- Fully customizable on-screen text (`KycStrings`) — English by default.
- Structured `KycResult` output with images tagged by step.
- **Distance that means the same on every phone**: the face distance is
  estimated from the front camera's focal length (read natively on iOS and
  Android), not from the share of the frame the face fills — front cameras
  differ in field of view by up to ~1.5×.

## Getting started

Add the dependency:

```yaml
dependencies:
  kyc_flutter: ^0.3.1
```

### Permissions

The flow uses the camera, so add the platform permissions:

- **iOS** — in `ios/Runner/Info.plist`:
  ```xml
  <key>NSCameraUsageDescription</key>
  <string>Camera is used for face verification.</string>
  ```
- **Android** — in `android/app/src/main/AndroidManifest.xml`:
  ```xml
  <uses-permission android:name="android.permission.CAMERA" />
  ```

## Usage

```dart
import 'package:kyc_flutter/kyc_flutter.dart';

final KycResult result = await KycFlutter.instance.startKyc(
  context,
  config: const DetectionConfig(
    // Look-straight far + near always run first; add liveness steps here:
    steps: [KycStep.blink, KycStep.smile],
  ),
);

switch (result.status) {
  case KycStatus.success:
    final far = result.farImage;                      // CapturedImage?
    final near = result.nearImage;                    // CapturedImage?
    final blink = result.livenessImages[KycStep.blink]; // CapturedImage?
    // Use result.images for the full ordered list.
    break;
  case KycStatus.cancelled:
    // User closed the screen.
    break;
  case KycStatus.timeout:
    // Detection did not complete in time.
    break;
}
```

### Configuration (`DetectionConfig`)

| Field | Default | Description |
| --- | --- | --- |
| `steps` | `[]` | Liveness challenges after the far/near captures. |
| `maxSecToDetect` | `null` | Timeout (seconds) for the whole flow; `null` = no limit. |
| `allowAfterMaxSec` | `false` | Show a manual capture button after the timeout. |
| `captureButtonColor` | theme | Color of the manual capture button. |
| `strings` | English | All on-screen text — see `KycStrings`. |
| `farMaxDistanceCm` / `nearDistanceCm` | `63` / `35.5` | Estimated face distance (cm): the far capture needs it between the two, the near capture at `nearDistanceCm` or closer. |
| `showDebugInfo` | `false` | Overlay the measured distance and lens, for tuning on real devices. |
| `hapticFeedback` | `true` | A light haptic tick each time a photo is taken. |
| `verifyCapturedPhotos` | `true` | Check each automatic photo after it is saved (eyes open and straight, still smiling, still turned) and retake it silently, up to 3 shots, when it misses. If none passes, the best is kept and the flow goes on. |
| `farStableDuration` / `nearStableDuration` | `2.5s` / `2s` | Hold-steady time before capture. |
| `smileThreshold` | `0.5` | Min smiling probability (0..1) for the smile step. |
| `mirrorFrontCamera` | `true` | Mirror the front camera (selfie-style). Applies to both the preview and the saved photos, so captures match what the user saw. |

### Localization

Every string has an English default; override only what you need:

```dart
const DetectionConfig(
  steps: [KycStep.blink, KycStep.smile],
  strings: KycStrings(
    positionFace: 'Đưa khuôn mặt vào khung',
    moveCloser: 'Đưa mặt lại gần',
    blink: 'Vui lòng chớp mắt',
    smile: 'Vui lòng mỉm cười',
  ),
);
```

## Example

See [`example/`](example/) for a complete, runnable app.
