## Unreleased

* Photos are checked after they are saved, and retaken when they miss. The
  shutter fires a few hundred ms after the frame that decided it — long enough
  for a blink — so a user who blinks a lot could end up with closed eyes in
  the far, near or blink photo, or a smile / head turn could be over by the
  time the photo was taken. Each automatic photo now runs through face
  detection and is retaken (up to 3 shots, ~150 ms apart) when it does not
  show eyes open and looking straight (far, near, blink), a smile (smile), or
  a turned head (turns). The user redoes nothing; when no shot passes, the
  best one is kept and the flow goes on. Rejected shots are deleted. Turn it
  off with `DetectionConfig.verifyCapturedPhotos: false`.
* The blink step no longer shoots on the first open frame after a blink: the
  eyes must stay open (and the face straight) for 350 ms, so a user who
  blinks repeatedly is photographed between blinks. An eye state ML Kit could
  not read no longer counts as open.
* New subtitles: `KycStrings.keepEyesOpen` once a blink is seen, and
  `holdStill` while a smile / turn photo is taken.
* Face detection on preview frames pauses while a photo is taken and checked,
  leaving the CPU to the capture.

## 0.3.0

* **Breaking:** `DetectionConfig.farThreshold` / `nearThreshold` (share of the
  frame) are replaced by `farMaxDistanceCm` / `nearDistanceCm` (estimated
  distance). The distance comes from the face size **and the front camera's
  focal length**, so it means the same on every phone. Before, a narrow front
  camera — e.g. iPhone XS / XS Max, ~1.4× narrower than iPhone 11 and later —
  showed the face larger at the same distance and asked users to hold the
  phone much further away. The defaults (`63` / `35.5` cm) match the old
  `0.28` / `0.50` on a typical modern front camera.
* The package now has a small native side (iOS: `AVCaptureDeviceFormat`
  field of view; Android: `LENS_INTRINSIC_CALIBRATION`, falling back to focal
  length over physical sensor size). It is plain Swift / Java, no new
  dependencies. When the platform reports nothing usable the flow falls back to
  a reference lens, i.e. the 0.2.x behaviour.
* The face oval scales with the lens, so "fill the oval" still means "stand at
  the right distance" on narrow cameras.
* Added `DetectionConfig.showDebugInfo` to overlay the measured distance and
  lens while tuning on devices.
* Added `DetectionConfig.hapticFeedback` (default `true`): a light tick each
  time a photo is taken, the one signal a user looking at the camera gets.
* Added `KycStrings.close`, the close button's tooltip / accessibility label.
* Fixed: photos already taken were left in the temp directory when the user
  closed the screen or swiped back; they are now deleted. A photo the camera
  delivers after the flow ended is deleted too.
* Fixed: closing the screen while a photo was being saved could notify a
  disposed controller, and a finish and a close tap in the same frame could
  pop twice (closing the caller's route).
* Fixed: the face detector was closed in `deactivate`, so a screen that got
  re-inserted (route moved, GlobalKey reparented) failed every frame after.
* The oval never takes more than 58% of the screen height, so on short
  screens it no longer runs into the hint text and the progress bar.
* Face detection no longer computes landmarks or tracking, which nothing
  read — less work per frame, most noticeable on older phones.
* The hold-steady timer uses a monotonic clock, so a wall-clock change
  mid-hold can no longer fire or stall a capture.

## 0.2.3

* Added `DetectionConfig.mirrorFrontCamera` (default `true`). It is applied to
  both the live preview and the saved photos, fixing captured images coming out
  horizontally flipped compared to what the user saw in the preview.

## 0.2.2

* The camera loading state now uses the overlay's bottom progress bar
  (indeterminate while the camera starts) instead of camerawesome's default
  `CircularProgressIndicator`, which picked up the host app's theme colour and
  sat off-centre from the face oval.
* Removed the Android troubleshooting note about AGP 9.x: the face-detection
  flow has been verified working on AGP 9.3.1.

## 0.2.1

* Added `topics` (kyc, camera, face-detection, liveness, biometrics) to
  `pubspec.yaml` to improve discoverability on pub.dev.
* Cleaned up the placeholder copyright line in `LICENSE` so pub.dev correctly
  detects the MIT license instead of showing "unknown".

## 0.2.0

* **Breaking:** renamed the `KYC`-prefixed public types to `Kyc` for naming
  consistency — `KYCFlutter` → `KycFlutter`, `KYCStep` → `KycStep`. Update call
  sites, e.g. `KycFlutter.instance.startKyc(...)` and `steps: [KycStep.blink]`.
* Removed the `uuid` dependency — captured-image file names are now generated
  internally, shrinking the package's dependency footprint.
* Added an Android troubleshooting note: AGP 9.x breaks the ML Kit
  face-detection native library; pin AGP to the stable 8.x line.
* Added a demo GIF to the README.

## 0.1.0

Initial release.

* One-call API: `KycFlutter.instance.startKyc(context, config: ...)`.
* Mandatory look-straight framing captures (far, then near) run first.
* Optional liveness challenges: blink, smile, turn left, turn right.
* Structured `KycResult` output with a status (`success` / `cancelled` /
  `timeout`) and images tagged by capture type and liveness step.
* Fully customizable on-screen text via `KycStrings` (English by default).
* Configurable thresholds and hold durations via `DetectionConfig`, including
  `smileThreshold`.
