import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/category_picker_sheet.dart';
import '../../../core/widgets/paste_ingredients_sheet.dart';
import '../../../data/models/parsed_scan_payload.dart';
import '../../../data/models/product_mode.dart';
import '../../../data/models/scan_request.dart';
import '../../../data/services/mlkit_ocr_service.dart';
import '../../../data/services/pipeline_interfaces.dart';
import '../providers/scanner_provider.dart';
import '../widgets/edit_verify_sheet.dart';
import '../widgets/scanner_focus_overlay.dart';
import '../widgets/scanning_overlay.dart';

/// Smart back-label scanner screen (Part 2):
/// - Live camera preview with rounded Ingredient Focus Frame overlay
/// - Top badge confirming selected mode & category
/// - Torch/flashlight toggle, Shutter capture button, Gallery upload button
/// - 100% offline Google ML Kit OCR + noise-cleaning [IngredientParser]
/// - Quick Edit / Verify bottom sheet before passing to Part 3 Scoring Engine
class ScannerScreen extends StatelessWidget {
  const ScannerScreen({
    super.key,
    required this.request,
    this.ocrService,
  });

  final ScanRequest request;

  /// Optional override used by tests to inject a fake OCR engine.
  final LocalOcrService? ocrService;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<ScannerProvider>(
      create: (_) => ScannerProvider(
        request: request,
        ocrService: ocrService ?? MlKitOcrService(),
      ),
      child: _ScannerView(request: request),
    );
  }
}

class _ScannerView extends StatefulWidget {
  const _ScannerView({required this.request});

  final ScanRequest request;

  @override
  State<_ScannerView> createState() => _ScannerViewState();
}

class _ScannerViewState extends State<_ScannerView> with WidgetsBindingObserver {
  CameraController? _cameraController;
  final ImagePicker _imagePicker = ImagePicker();

  bool _isInitializingCamera = true;
  bool _isCameraReady = false;
  bool _isTorchOn = false;
  String? _cameraError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disposeCamera();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) {
      if (state == AppLifecycleState.resumed && !_isCameraReady) {
        _initCamera();
      }
      return;
    }

    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _isTorchOn = false;
      _disposeCamera();
    } else if (state == AppLifecycleState.resumed) {
      _initCamera();
    }
  }

  Future<void> _initCamera() async {
    if (!mounted) return;
    setState(() {
      _isInitializingCamera = true;
      _cameraError = null;
    });

    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (!mounted) return;
        setState(() {
          _isCameraReady = false;
          _cameraError =
              'No camera detected on this device. You can still scan saved ingredient photos from the gallery.';
        });
        return;
      }

      final backCamera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      CameraController controller;
      try {
        controller = CameraController(
          backCamera,
          ResolutionPreset.veryHigh,
          enableAudio: false,
          imageFormatGroup: ImageFormatGroup.jpeg,
        );
        await controller.initialize();
      } on CameraException {
        controller = CameraController(
          backCamera,
          ResolutionPreset.high,
          enableAudio: false,
          imageFormatGroup: ImageFormatGroup.jpeg,
        );
        await controller.initialize();
      }
      await controller.setFlashMode(FlashMode.off);
      try {
        await controller.setFocusMode(FocusMode.auto);
        await controller.setExposureMode(ExposureMode.auto);
      } catch (_) {
        // Not supported on every device.
      }

      if (!mounted) {
        await controller.dispose();
        return;
      }

      _cameraController = controller;
      setState(() {
        _isCameraReady = true;
        _isTorchOn = false;
      });
    } on CameraException catch (e) {
      if (!mounted) return;
      final denied = e.code == 'CameraAccessDenied' ||
          e.code == 'CameraAccessDeniedWithoutPrompt' ||
          e.code == 'CameraAccessRestricted';
      setState(() {
        _isCameraReady = false;
        _cameraError = denied
            ? 'Camera permission is needed to scan labels live. Allow access in settings or upload a label photo from your gallery.'
            : 'Camera could not start (${e.description ?? e.code}). You can upload a photo from your gallery instead.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isCameraReady = false;
        _cameraError =
            'Live camera is unavailable here. Use the Gallery button below to test offline OCR.';
      });
    } finally {
      if (mounted) {
        setState(() => _isInitializingCamera = false);
      }
    }
  }

  Future<void> _disposeCamera() async {
    final controller = _cameraController;
    _cameraController = null;
    _isCameraReady = false;
    if (controller != null) {
      await controller.dispose();
    }
  }

  Future<void> _toggleTorch() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;

    final next = !_isTorchOn;
    try {
      await controller.setFlashMode(next ? FlashMode.torch : FlashMode.off);
      HapticFeedback.selectionClick();
      if (mounted) setState(() => _isTorchOn = next);
    } on CameraException {
      if (!mounted) return;
      _showToast('Flashlight is not supported on this camera.');
    }
  }

  Future<void> _captureFromCamera() async {
    final controller = _cameraController;
    final provider = context.read<ScannerProvider>();
    if (provider.isProcessing) return;

    if (controller == null || !controller.value.isInitialized) {
      _showToast('Camera is not ready. Try uploading from gallery.');
      return;
    }

    try {
      HapticFeedback.mediumImpact();
      final photo = await controller.takePicture();
      if (_isTorchOn) {
        unawaited(controller.setFlashMode(FlashMode.off));
        if (mounted) setState(() => _isTorchOn = false);
      }
      await _runOcrAndVerify(photo.path, ScanSource.camera);
    } on CameraException {
      if (!mounted) return;
      _showToast('Could not capture photo. Please try again.');
    }
  }

  Future<void> _pickFromGallery() async {
    final provider = context.read<ScannerProvider>();
    if (provider.isProcessing) return;

    try {
      final XFile? file = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 100,
      );
      if (file == null || !mounted) return;

      await _runOcrAndVerify(file.path, ScanSource.gallery);
    } catch (_) {
      if (!mounted) return;
      _showToast('Could not open gallery. Please try again.');
    }
  }

  Future<void> _runOcrAndVerify(String imagePath, ScanSource source) async {
    final provider = context.read<ScannerProvider>();
    final payload = await provider.processImage(
      imagePath: imagePath,
      source: source,
    );

    if (!mounted) return;

    if (payload == null) {
      if (provider.errorMessage != null) {
        _showToast(provider.errorMessage!);
        provider.clearError();
      }
      return;
    }

    // Pro Designer Fallback: quick 2-second Edit/Verify before scoring.
    final verifiedPayload = await EditVerifySheet.show(
      context,
      payload: payload,
    );

    if (!mounted || verifiedPayload == null) return;

    Navigator.of(context).pushNamed(
      AppRoutes.dashboard,
      arguments: verifiedPayload,
    );
  }

  Future<void> _switchCategory() async {
    final provider = context.read<ScannerProvider>();
    final current = provider.request;
    final picked = await CategoryPickerSheet.show(
      context,
      mode: current.mode,
      selectedCategory: current.category,
    );
    if (picked == null || !mounted) return;
    provider.updateCategory(picked);
  }

  Future<void> _openPasteIngredients() async {
    final provider = context.read<ScannerProvider>();
    if (provider.isProcessing) return;

    final pastedPayload = await PasteIngredientsSheet.show(
      context,
      request: provider.request,
    );
    if (!mounted || pastedPayload == null) return;

    final verifiedPayload = await EditVerifySheet.show(
      context,
      payload: pastedPayload,
    );
    if (!mounted || verifiedPayload == null) return;

    Navigator.of(context).pushNamed(
      AppRoutes.dashboard,
      arguments: verifiedPayload,
    );
  }

  Future<void> _handleTapToFocus(TapUpDetails details, BoxConstraints box) async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;
    final x = (details.localPosition.dx / box.maxWidth).clamp(0.0, 1.0);
    final y = (details.localPosition.dy / box.maxHeight).clamp(0.0, 1.0);
    try {
      await controller.setFocusPoint(Offset(x, y));
      await controller.setExposurePoint(Offset(x, y));
      HapticFeedback.selectionClick();
    } catch (_) {
      // Some emulators/devices do not support manual focus point.
    }
  }

  void _showToast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pureCheckColors;
    final scannerProvider = context.watch<ScannerProvider>();
    final activeRequest = scannerProvider.request;
    final isFood = activeRequest.mode == ProductMode.food;
    final accent = isFood ? colors.safe : colors.cosmeticAccent;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.black,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Live camera feed (with tap-to-focus) or clean fallback state.
            LayoutBuilder(
              builder: (context, constraints) => GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTapUp: _isCameraReady
                    ? (details) => _handleTapToFocus(details, constraints)
                    : null,
                child: _buildCameraLayer(accent),
              ),
            ),

            // Rounded Ingredient Focus Frame overlay + helper tip.
            if (_isCameraReady)
              ScannerFocusOverlay(
                accentColor: accent,
                isScanning: scannerProvider.isProcessing,
              ),

            // Top bar pinned explicitly to top edge (never floats mid-screen).
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.72),
                      Colors.black.withValues(alpha: 0.0),
                    ],
                  ),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppConstants.spaceMd,
                      AppConstants.spaceSm,
                      AppConstants.spaceMd,
                      AppConstants.spaceMd,
                    ),
                    child: Row(
                      children: [
                        _RoundIconControl(
                          icon: Icons.arrow_back_rounded,
                          tooltip: 'Back to Home',
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        const SizedBox(width: AppConstants.spaceSm),
                        Expanded(
                          child: Center(
                            child: Tooltip(
                              message: 'Switch category',
                              child: Material(
                                color: Colors.black.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(
                                  AppConstants.radiusPill,
                                ),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(
                                    AppConstants.radiusPill,
                                  ),
                                  onTap: _switchCategory,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(
                                        AppConstants.radiusPill,
                                      ),
                                      border: Border.all(
                                        color: accent.withValues(alpha: 0.75),
                                        width: 1.2,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 8,
                                          height: 8,
                                          decoration: BoxDecoration(
                                            color: accent,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(
                                            '${activeRequest.mode.label} • ${activeRequest.category.label}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        const Icon(
                                          Icons.keyboard_arrow_down_rounded,
                                          color: Colors.white70,
                                          size: 16,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppConstants.spaceSm),
                        _RoundIconControl(
                          icon: Icons.content_paste_rounded,
                          tooltip: 'Paste ingredients',
                          onPressed: _openPasteIngredients,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Bottom controls bar: Gallery, Capture shutter, Torch toggle.
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.88),
                      Colors.black.withValues(alpha: 0.0),
                    ],
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppConstants.spaceXl,
                      AppConstants.spaceLg,
                      AppConstants.spaceXl,
                      AppConstants.spaceXl,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        // Gallery Upload button.
                        _LabeledControl(
                          icon: Icons.photo_library_rounded,
                          label: 'Gallery',
                          isActive: false,
                          accent: accent,
                          onPressed: scannerProvider.isProcessing
                              ? null
                              : _pickFromGallery,
                        ),

                        // Primary Capture shutter button.
                        Semantics(
                          button: true,
                          label: 'Capture ingredient label',
                          child: GestureDetector(
                            onTap: (scannerProvider.isProcessing ||
                                    !_isCameraReady)
                                ? null
                                : _captureFromCamera,
                            child: Opacity(
                              opacity: _isCameraReady ? 1 : 0.45,
                              child: Container(
                                width: 78,
                                height: 78,
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 3.5,
                                  ),
                                ),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: accent,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.document_scanner_rounded,
                                    color: Colors.white,
                                    size: 30,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),

                        // Flashlight / Torch toggle.
                        _LabeledControl(
                          icon: _isTorchOn
                              ? Icons.flash_on_rounded
                              : Icons.flash_off_rounded,
                          label: _isTorchOn ? 'Flash On' : 'Flash',
                          isActive: _isTorchOn,
                          accent: colors.caution,
                          onPressed:
                              (!_isCameraReady || scannerProvider.isProcessing)
                                  ? null
                                  : _toggleTorch,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Clean "Scanning..." overlay during ML Kit OCR & parsing.
            if (scannerProvider.isProcessing)
              ScanningOverlay(
                accentColor: accent,
                message:
                    scannerProvider.statusMessage ?? 'Reading label offline...',
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCameraLayer(Color accent) {
    final controller = _cameraController;
    if (_isInitializingCamera) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(accent),
            ),
            const SizedBox(height: AppConstants.spaceMd),
            const Text(
              'Starting camera...',
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
          ],
        ),
      );
    }

    if (_isCameraReady && controller != null && controller.value.isInitialized) {
      return FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: controller.value.previewSize?.height ?? 1,
          height: controller.value.previewSize?.width ?? 1,
          child: CameraPreview(controller),
        ),
      );
    }

    // Friendly fallback (permission denied, emulator, or desktop).
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppConstants.spaceXl),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 380),
          padding: const EdgeInsets.all(AppConstants.spaceXl),
          decoration: BoxDecoration(
            color: const Color(0xFF161E1C),
            borderRadius: BorderRadius.circular(AppConstants.radiusXl),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.no_photography_outlined,
                size: 46,
                color: accent,
              ),
              const SizedBox(height: AppConstants.spaceMd),
              const Text(
                'Camera Preview Unavailable',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppConstants.spaceSm),
              Text(
                _cameraError ??
                    'Upload an ingredient label image from your gallery to scan offline.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 13.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: AppConstants.spaceLg),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.3),
                      ),
                    ),
                    onPressed: _initCamera,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Retry Camera'),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accent,
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: _pickFromGallery,
                    icon: const Icon(Icons.photo_library_rounded, size: 18),
                    label: const Text('Upload Label'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundIconControl extends StatelessWidget {
  const _RoundIconControl({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withValues(alpha: 0.56),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, color: Colors.white, size: 22),
          ),
        ),
      ),
    );
  }
}

class _LabeledControl extends StatelessWidget {
  const _LabeledControl({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.accent,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool isActive;
  final Color accent;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;

    return Opacity(
      opacity: enabled ? 1 : 0.42,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: isActive
                ? accent.withValues(alpha: 0.28)
                : Colors.white.withValues(alpha: 0.16),
            shape: CircleBorder(
              side: BorderSide(
                color: isActive
                    ? accent
                    : Colors.white.withValues(alpha: 0.28),
              ),
            ),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onPressed,
              child: SizedBox(
                width: 52,
                height: 52,
                child: Icon(
                  icon,
                  color: isActive ? accent : Colors.white,
                  size: 23,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              color: isActive ? accent : Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
