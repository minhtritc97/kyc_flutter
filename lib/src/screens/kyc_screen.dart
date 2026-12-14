import 'package:kyc_flutter/src/_internal.dart';

/// Public entry point kept for backwards compatibility. Wraps
/// [KycView] in a [Scaffold].
class KycScreen extends StatelessWidget {
  final DetectionConfig config;

  const KycScreen({required this.config, super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: KycView(config: config),
    );
  }
}

/// Banking-style face authentication screen.
///
/// Owns the camerawesome preview and pipes each analysis frame into a
/// [DetectionController], which drives the whole flow (position -> hold ->
/// capture far -> move closer -> hold -> capture near -> optional liveness
/// steps). The UI is rebuilt from the controller's state.
///
/// The camera setup mirrors the original working implementation: camerawesome
/// with `previewFit: contain` and a 16:9 sensor. `contain` matters — it keeps
/// the analysis image un-cropped so the NV21 -> InputImage conversion stays
/// valid (a `cover` fit crops the analysis buffer and breaks ML Kit).
class KycView extends StatefulWidget {
  final DetectionConfig config;

  const KycView({required this.config, super.key});

  @override
  State<KycView> createState() => _KycViewState();
}

class _KycViewState extends State<KycView> {
  //* MARK: - Private Variables
  //? =========================================================
  final FaceDetectionService _faceService = FaceDetectionService();
  final CaptureController _captureController = CaptureController();
  final PhotoVerifier _photoVerifier = PhotoVerifier();
  final CameraLensService _lensService = const CameraLensService();
  late final DetectionController _controller;

  bool _isAnalysing = false;

  /// Set once this screen has popped itself, so a finish and a close tap
  /// landing in the same frame cannot pop twice (the second pop would close
  /// the caller's route).
  bool _popped = false;

  /// Whether the lens lookup has been started. It runs once, on the first
  /// analysis frame: only then is the session streaming, so the device reports
  /// the format actually in use.
  bool _lensRequested = false;

  //* MARK: - Life Cycle Methods
  //? =========================================================
  @override
  void initState() {
    super.initState();
    _controller = DetectionController(
      config: widget.config,
      capture: _captureController,
      verifier: _photoVerifier,
      onFinished: _onFinished,
    );
  }

  @override
  void dispose() {
    // Closed here, not in `deactivate`: a widget can be deactivated and then
    // re-inserted (a route moved, a GlobalKey reparented), and a closed
    // detector fails every frame after that.
    _faceService.dispose();
    _photoVerifier.dispose();
    // Left without a result (system back, swipe-back, a pushed route
    // replacing this one): the photos already taken are not handed to anyone,
    // so they must not be left behind in the temp directory.
    if (!_popped) _controller.discardCaptures();
    _controller.dispose();
    super.dispose();
  }

  //* MARK: - Analysis
  //? =========================================================
  Future<void> _processCameraImage(AnalysisImage img) async {
    // While a photo is taken and checked, the controller ignores frames
    // anyway: skipping their detection leaves the CPU to the capture and the
    // photo check, which matters most on slower phones.
    if (_isAnalysing ||
        _controller.isCapturing ||
        _controller.phase == FacePhase.completed) {
      return;
    }
    _isAnalysing = true;
    _requestLens();
    try {
      final InputImage inputImage = img.toInputImage();
      final List<Face> faces = await _faceService.detect(inputImage);
      _controller.onFaces(faces, inputImage.metadata?.size ?? img.size);
    } catch (error) {
      debugPrint('Face analysis error: $error');
    } finally {
      _isAnalysing = false;
    }
  }

  void _requestLens() {
    if (_lensRequested) return;
    _lensRequested = true;
    _lensService.frontCameraLens().then((CameraLens? lens) {
      if (mounted && lens != null) _controller.lens = lens;
    });
  }

  //* MARK: - Flow Result
  //? =========================================================
  void _onFinished(KycResult result) {
    if (!mounted || _popped) return;
    _popped = true;
    Navigator.of(context).pop(result);
  }

  void _cancel() {
    if (!mounted || _popped) return;
    _popped = true;
    _controller.discardCaptures();
    Navigator.of(context).pop(const KycResult(status: KycStatus.cancelled));
  }

  //* MARK: - UI
  //? =========================================================
  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        _buildCamera(),
        AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => BankingFaceOverlay(
            strings: widget.config.strings,
            phase: _controller.phase,
            issue: _controller.validation.issue,
            isValid: _controller.validation.isValid,
            stabilityProgress: _controller.stabilityProgress,
            overallProgress: _controller.overallProgress,
            currentLivenessStep: _controller.currentLivenessStep,
            isCapturing: _controller.isCapturing,
            awaitingEyesOpen: _controller.awaitingEyesOpen,
            ovalScale: _controller.ovalScale,
          ),
        ),
        if (widget.config.showDebugInfo) _buildDebugInfo(),
        _buildManualCapture(),
        _buildCloseButton(),
      ],
    );
  }

  Widget _buildCamera() {
    return CameraAwesomeBuilder.custom(
      // camerawesome's default is a `CircularProgressIndicator` centred on the
      // whole screen: it takes the host app's theme colour and sits below the
      // oval's centre. The overlay's bottom bar already shows the loading state
      // (indeterminate while [FacePhase.initializing]), so render nothing here.
      progressIndicator: const SizedBox.shrink(),
      previewFit: CameraPreviewFit.contain,
      mirrorFrontCamera: widget.config.mirrorFrontCamera,
      sensorConfig: SensorConfig.single(
        aspectRatio: CameraAspectRatios.ratio_16_9,
        flashMode: FlashMode.none,
        sensor: Sensor.position(SensorPosition.front),
      ),
      onImageForAnalysis: _processCameraImage,
      imageAnalysisConfig: AnalysisConfig(
        autoStart: true,
        maxFramesPerSecond: 10,
      ),
      builder: (state, preview) {
        _captureController.attach(state);
        // Kick off the flow once the preview is live.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _controller.start();
        });
        return const SizedBox.shrink();
      },
      saveConfig: SaveConfig.photo(
        // The builder's flag only mirrors the preview; the saved photo is
        // mirrored separately, so keep both in sync.
        mirrorFrontCamera: widget.config.mirrorFrontCamera,
        pathBuilder: (_) async {
          final String dir = await getTemporaryDirectory().then(
            (value) => value.path,
          );
          final String fileName = '${Utils.generate()}.jpg';
          return SingleCaptureRequest(
            '$dir/$fileName',
            Sensor.position(SensorPosition.front),
          );
        },
      ),
    );
  }

  /// Measured distance and lens, for tuning thresholds on real devices.
  Widget _buildDebugInfo() {
    return SafeArea(
      child: Align(
        alignment: Alignment.topLeft,
        child: Padding(
          padding: const EdgeInsets.only(left: 12, top: 12),
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final CameraLens lens = _controller.effectiveLens;
              final Size image = _controller.imageSize;
              final double? distance = _controller.validation.distanceCm;
              return DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    [
                      'distance: ${distance?.toStringAsFixed(1) ?? '–'} cm',
                      'lens: ${lens.source.name}',
                      'FOV (long side): '
                          '${lens.longSideFovDegrees.toStringAsFixed(1)}°',
                      'focal: ${lens.focalFor(image).toStringAsFixed(0)} px '
                          'of ${image.width.toInt()}×${image.height.toInt()}',
                      'oval scale: ${_controller.ovalScale.toStringAsFixed(2)}',
                    ].join('\n'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildManualCapture() {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        if (!_controller.manualCaptureVisible) return const SizedBox.shrink();
        return Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 48),
            child: MaterialButton(
              onPressed: _controller.manualCapture,
              color:
                  widget.config.captureButtonColor ??
                  Theme.of(context).primaryColor,
              textColor: Colors.white,
              padding: const EdgeInsets.all(20),
              shape: const CircleBorder(),
              child: const Icon(Icons.camera_alt, size: 28),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCloseButton() {
    return SafeArea(
      child: Align(
        alignment: Alignment.topRight,
        child: Padding(
          padding: const EdgeInsets.only(right: 12, top: 12),
          child: CircleAvatar(
            radius: 20,
            backgroundColor: Colors.black54,
            child: IconButton(
              onPressed: _cancel,
              tooltip: widget.config.strings.close,
              icon: const Icon(
                Icons.close_rounded,
                size: 20,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
