import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:camera/camera.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../models/ocr_fallback_context.dart';
import '../../theme/app_theme.dart';
import '../../widgets/scan/scanner_overlay_widget.dart';
import '../../widgets/kyb_loading_widget.dart';
import '../../services/api_service.dart';
import '../../services/ocr_recognizer.dart';

class OcrScannerScreen extends StatefulWidget {
  final OcrFallbackContext? fallbackContext;

  /// Test hook allowing widget tests to exercise the Web paste/type fallback
  /// without running inside a browser environment.
  final bool? forceWebFallback;

  const OcrScannerScreen({
    super.key,
    this.fallbackContext,
    this.forceWebFallback,
  });

  @override
  State<OcrScannerScreen> createState() => _OcrScannerScreenState();
}

class _OcrScannerScreenState extends State<OcrScannerScreen>
    with WidgetsBindingObserver {
  CameraController? _cameraController;
  final ImagePicker _imagePicker = ImagePicker();
  TextRecognizer? _textRecognizer;

  PermissionStatus _cameraStatus = PermissionStatus.denied;
  bool _isCheckingPermission = true;
  bool _useManualTextFallback = false;

  File? _capturedImage;
  bool _isProcessingImage = false;
  String? _extractedText;
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _textEditingController = TextEditingController();

  bool _showTips = false;

  bool get _isWebFallback => kIsWeb || (widget.forceWebFallback ?? false);

  @override
  void initState() {
    super.initState();
    final initialName = widget.fallbackContext?.productName ?? '';
    if (initialName.isNotEmpty) {
      _nameController.text = initialName;
    }

    if (kIsWeb) {
      // Web label OCR is photo based: launch the browser camera/file capture
      // control instead of keeping a live scanner preview open.
      _isCheckingPermission = false;
      _useManualTextFallback = true;
    } else if (widget.forceWebFallback == true) {
      _isCheckingPermission = false;
      _useManualTextFallback = true;
    } else {
      WidgetsBinding.instance.addObserver(this);
      _checkPermissionAndInit();
    }
  }

  Future<void> _checkPermissionAndInit() async {
    try {
      final status = await Permission.camera.request();
      if (mounted) {
        setState(() {
          _cameraStatus = status;
          _isCheckingPermission = false;
        });
      }
      if (status.isGranted) {
        _initCamera();
      }
    } catch (_) {
      // Safe fallback if camera permissions plugin is unavailable
      if (mounted) {
        setState(() {
          _isCheckingPermission = false;
          _useManualTextFallback = true;
        });
      }
    }
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) return;

      final backCamera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      _cameraController = CameraController(
        backCamera,
        ResolutionPreset.high,
        enableAudio: false,
      );

      await _cameraController!.initialize();
      if (mounted) setState(() {
        _isCheckingPermission = false;
        _cameraStatus = PermissionStatus.granted;
        _useManualTextFallback = false;
      });
    } catch (e) {
      debugPrint('Camera block error: $e');
      if (mounted) setState(() {
        _isCheckingPermission = false;
        _useManualTextFallback = true;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_isWebFallback ||
        _cameraController == null ||
        !_cameraController!.value.isInitialized) {
      return;
    }

    if (state == AppLifecycleState.inactive) {
      _cameraController?.dispose();
    } else if (state == AppLifecycleState.resumed) {
      if (_cameraStatus.isGranted && _capturedImage == null) {
        _initCamera();
      }
    }
  }

  @override
  void dispose() {
    if (kIsWeb || widget.forceWebFallback != true) {
      WidgetsBinding.instance.removeObserver(this);
    }
    _cameraController?.dispose();
    _textRecognizer?.close();
    _nameController.dispose();
    _textEditingController.dispose();
    super.dispose();
  }

  Future<void> _captureFromCamera() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return;
    }

    try {
      HapticFeedback.mediumImpact();
      final XFile image = await _cameraController!.takePicture();
      if (kIsWeb) {
        await _processWebImage(image);
        return;
      }
      _cropImage(File(image.path));
    } catch (e) {
      _showError('Failed to capture image');
    }
  }

  Future<void> _pickFromGallery() async {
    try {
      final XFile? image =
          await _imagePicker.pickImage(source: ImageSource.gallery);
      if (image != null) {
        if (kIsWeb || widget.forceWebFallback == true) {
          await _processWebImage(image);
          return;
        }
        _cropImage(File(image.path));
      }
    } catch (e) {
      _showError('Failed to pick from gallery');
    }
  }

  Future<void> _captureWebImage() async {
    try {
      final bytes = await captureLabelPhoto();
      await _processWebBytes(bytes);
    } catch (_) {
      _showError(
          'Could not open the browser camera. Try choosing a photo or typing the label.');
    }
  }

  Future<void> _processWebImage(XFile image) async {
    await _processWebBytes(await image.readAsBytes());
  }

  Future<void> _processWebBytes(Uint8List bytes) async {
    setState(() => _isProcessingImage = true);
    try {
      final text = await recognizeLabel(bytes);
      if (!mounted) return;
      setState(() {
        _textEditingController.text =
            text.replaceAll(RegExp(r'\s+'), ' ').trim();
        _extractedText = _textEditingController.text;
        _isProcessingImage = false;
      });
      if (_textEditingController.text.isEmpty)
        _showError(
            'No text was detected. Retake the photo in better light or type the ingredients.');
    } catch (_) {
      if (mounted) {
        setState(() => _isProcessingImage = false);
        _showError(
            'Browser OCR failed. Try a clearer photo or type the ingredients.');
      }
    }
  }

  Future<void> _cropImage(File imageFile) async {
    try {
      final croppedFile = await ImageCropper().cropImage(
        sourcePath: imageFile.path,
        uiSettings: [
          AndroidUiSettings(
              toolbarTitle: 'Crop Label',
              toolbarColor: AppColors.primary,
              toolbarWidgetColor: Colors.white,
              initAspectRatio: CropAspectRatioPreset.original,
              lockAspectRatio: false),
          IOSUiSettings(
            title: 'Crop Label',
          ),
          WebUiSettings(
            context: context,
            presentStyle: WebPresentStyle.dialog,
          ),
        ],
      );

      if (croppedFile != null) {
        _processImage(File(croppedFile.path));
      } else {
        // User cancelled cropping, resume preview
        _retakePhoto();
      }
    } catch (e) {
      _showError('Failed to crop image');
      _retakePhoto();
    }
  }

  Future<void> _processImage(File imageFile) async {
    if (!mounted || _isWebFallback) return;
    setState(() {
      _capturedImage = imageFile;
      _isProcessingImage = true;
    });

    try {
      _textRecognizer ??= TextRecognizer();
      final inputImage = InputImage.fromFile(imageFile);
      final RecognizedText recognizedText =
          await _textRecognizer!.processImage(inputImage);

      String text = recognizedText.text
          .replaceAll('\n', ', ')
          .replaceAll(', ,', ',')
          .trim();

      if (!mounted) return;

      // Basic OCR validation
      if (text.length < 10) {
        _showOcrWarning(
            "Couldn't read the text clearly. Edit it below or retake the photo.");
      } else if (!text.contains(',')) {
        _showOcrWarning(
            'This might not be an ingredients list. Ingredients are usually separated by commas.');
      }

      HapticFeedback.lightImpact();
      setState(() {
        _extractedText = text;
        _textEditingController.text = text;
        _isProcessingImage = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isProcessingImage = false;
        _capturedImage = null;
      });
      _showError('Failed to read text');
    }
  }

  void _showOcrWarning(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(color: Colors.white)),
        backgroundColor: AppColors.error,
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
            label: 'OK', textColor: Colors.white, onPressed: () {}),
      ),
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text(message, style: const TextStyle(color: Colors.white)),
          backgroundColor: AppColors.error),
    );
  }

  void _retakePhoto() {
    HapticFeedback.selectionClick();
    setState(() {
      _capturedImage = null;
      _extractedText = null;
      if (_cameraController == null ||
          !_cameraController!.value.isInitialized) {
        _initCamera();
      }
    });
  }

  Future<void> _analyzeIngredients() async {
    final text = _textEditingController.text.trim();
    if (text.isEmpty) {
      _showError('Ingredients text cannot be empty');
      return;
    }

    // Prevent double clicking
    if (_isProcessingImage) return;

    HapticFeedback.mediumImpact();

    setState(() {
      _isProcessingImage = true;
    });

    try {
      final ctxData = widget.fallbackContext;
      final editedName = _nameController.text.trim();
      final resolvedName = editedName.isNotEmpty
          ? editedName
          : ((ctxData?.productName.isNotEmpty ?? false)
              ? ctxData!.productName
              : 'Scanned Product');

      final product = await ApiService.analyzeIngredients(
        ingredients: text,
        productName: resolvedName,
        brand: ctxData?.brand ?? '',
        imageUrl: ctxData?.imageUrl,
        nutriments: ctxData?.nutriments,
        existingOffData: ctxData?.offData,
        barcode: ctxData?.barcode,
        scanSource: 'label photo',
      );
      if (!mounted) return;
      Navigator.of(context)
          .pushReplacementNamed('/product', arguments: product);
    } catch (e) {
      if (!mounted) return;
      _showError('Analysis failed: $e');
      setState(() {
        _isProcessingImage = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb && _isCheckingPermission) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator(color: AppColors.primary)),
      );
    }
    if (kIsWeb && !_useManualTextFallback && !_isCheckingPermission) {
      if (_cameraController?.value.isInitialized == true) {
        return _buildCameraView();
      }
      return _buildTextFallbackView();
    }
    if (_isWebFallback || _useManualTextFallback) {
      return _buildTextFallbackView();
    }

    if (_isCheckingPermission) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body:
            Center(child: CircularProgressIndicator(color: AppColors.primary)),
      );
    }

    if (!_cameraStatus.isGranted) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          iconTheme: const IconThemeData(color: AppColors.textPrimary),
        ),
        body: Padding(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.camera_alt_rounded,
                    size: 80, color: AppColors.primary),
              ),
              const SizedBox(height: AppSpacing.xxl),
              const Text('Camera access needed',
                  style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary)),
              const SizedBox(height: AppSpacing.md),
              const Text('KYB needs camera access to read ingredient labels.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 16,
                      color: AppColors.textSecondary,
                      height: 1.4)),
              const SizedBox(height: AppSpacing.xxl),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    if (_cameraStatus.isPermanentlyDenied) {
                      await openAppSettings();
                    } else {
                      await _checkPermissionAndInit();
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.lg)),
                  ),
                  child: Text(
                    _cameraStatus.isPermanentlyDenied
                        ? 'Open Settings'
                        : 'Allow Camera Access',
                    style: const TextStyle(
                        fontSize: 16,
                        color: Colors.white,
                        fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () =>
                      setState(() => _useManualTextFallback = true),
                  child: const Text(
                    'Paste or type ingredients instead',
                    style: TextStyle(
                      fontSize: 15,
                      color: AppColors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              if (_cameraStatus.isPermanentlyDenied)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    "You'll need to enable camera in your phone settings",
                    style: TextStyle(fontSize: 12, color: AppColors.textHint),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    // Determine state
    if (_capturedImage != null) {
      return _buildResultView();
    }

    return _buildCameraView();
  }

  Widget _buildOffMergeBanner() {
    final ctxData = widget.fallbackContext;
    if (ctxData == null || !ctxData.hasOffNutriments) {
      return const SizedBox.shrink();
    }
    final productLabel = ctxData.productName.isNotEmpty
        ? ctxData.productName
        : (ctxData.barcode ?? 'this product');
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.lg),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.base),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.merge_type_rounded,
              color: AppColors.primary, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Nutrition facts from Open Food Facts for "$productLabel" will be merged with the label ingredients.',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textPrimary,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextFallbackView() {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.card,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: AppColors.textPrimary, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'Label Ingredients',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ),
      body: Stack(
        children: [
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildOffMergeBanner(),
                  if (_isWebFallback) ...[
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _isProcessingImage ? null : _captureWebImage,
                        icon: const Icon(Icons.camera_alt),
                        label: const Text('Take label photo and read text'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _isProcessingImage ? null : _pickFromGallery,
                        icon: const Icon(Icons.photo_library),
                        label: const Text('Choose label photo'),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(AppRadius.base),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline_rounded,
                            color: AppColors.textSecondary, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _isWebFallback
            ? 'Take a photo of the ingredients label or choose an existing photo. KYB will read the text for you.'
                                : 'Paste or type the ingredients from the product label below.',
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  const Text(
                    'Product Name (optional)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _nameController,
                    decoration: InputDecoration(
                      hintText: 'e.g. Britannia Good Day',
                      filled: true,
                      fillColor: AppColors.card,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.base),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  const Text(
                    'Ingredients from label:',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(AppRadius.base),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: TextField(
                      controller: _textEditingController,
                      maxLines: 8,
                      style: const TextStyle(
                        fontSize: 15,
                        color: AppColors.textPrimary,
                        height: 1.5,
                      ),
                      decoration: const InputDecoration(
                        hintText:
                            'Paste or type label ingredients...\ne.g. Wheat flour, sugar, palm oil, salt, E500',
                        contentPadding: EdgeInsets.all(12),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton(
                      onPressed:
                          _isProcessingImage ? null : _analyzeIngredients,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                        ),
                        elevation: 0,
                      ),
                      child: const Text(
                        'Analyze Ingredients',
                        style: TextStyle(
                          fontSize: 16,
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_isProcessingImage)
            const Positioned.fill(child: KybLoadingWidget()),
        ],
      ),
    );
  }

  Widget _buildCameraView() {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Live Camera
          if (_cameraController != null &&
              _cameraController!.value.isInitialized)
            SizedBox.expand(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: _cameraController!.value.previewSize?.height ?? 1,
                  height: _cameraController!.value.previewSize?.width ?? 1,
                  child: CameraPreview(_cameraController!),
                ),
              ),
            )
          else
            const Center(
                child: CircularProgressIndicator(color: AppColors.primary)),

          // Overlay Frame
          const ScannerOverlayWidget(
            cutoutWidth: 320,
            cutoutHeight: 200,
            isScanning: false,
          ),

          // Instruction
          const Align(
            alignment: Alignment.center,
            child: Padding(
              padding: EdgeInsets.only(bottom: 240),
              child: Text(
                'Fit the ingredients list here',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                  shadows: [Shadow(blurRadius: 4, color: Colors.black54)],
                ),
              ),
            ),
          ),

          // Top Bar
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md, vertical: AppSpacing.sm),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.close_rounded,
                        color: Colors.white, size: 28),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const Expanded(
                    child: Center(
                      child: Text(
                        'Scan Label',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Type ingredients instead',
                    icon: const Icon(Icons.edit_note_rounded,
                        color: Colors.white, size: 28),
                    onPressed: () =>
                        setState(() => _useManualTextFallback = true),
                  ),
                ],
              ),
            ),
          ),

          // Bottom Control Panel
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl, AppSpacing.lg, AppSpacing.xl, 40),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Colors.black, Colors.black87, Colors.transparent],
                  stops: [0.0, 0.7, 1.0],
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GestureDetector(
                      onTap: () {
                        setState(() => _showTips = !_showTips);
                        HapticFeedback.selectionClick();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.lightbulb_outline,
                                color: Colors.white, size: 16),
                            const SizedBox(width: 8),
                            const Text('Tips for better results',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500)),
                            const SizedBox(width: 4),
                            Icon(
                                _showTips
                                    ? Icons.keyboard_arrow_down
                                    : Icons.keyboard_arrow_up,
                                color: Colors.white,
                                size: 18),
                          ],
                        ),
                      ),
                    ),
                    if (_showTips)
                      Container(
                        margin: const EdgeInsets.only(top: 12),
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: Colors.black87,
                          borderRadius: BorderRadius.circular(AppRadius.base),
                        ),
                        child: const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('• Lay the package flat under good light',
                                style: TextStyle(
                                    color: Colors.white70, fontSize: 13)),
                            Text('• Hold phone parallel to the label',
                                style: TextStyle(
                                    color: Colors.white70, fontSize: 13)),
                            Text('• Make sure text fills the frame',
                                style: TextStyle(
                                    color: Colors.white70, fontSize: 13)),
                          ],
                        ),
                      ),
                    const SizedBox(height: 32),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        IconButton(
                          onPressed: _pickFromGallery,
                          icon: const Icon(Icons.photo_library_rounded,
                              color: Colors.white, size: 30),
                        ),
                        GestureDetector(
                          onTap: _captureFromCamera,
                          child: Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 4),
                            ),
                            child: Center(
                              child: Container(
                                width: 56,
                                height: 56,
                                decoration: const BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 48),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultView() {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.card,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: AppColors.textPrimary, size: 20),
          onPressed: _retakePhoto,
        ),
        title: const Text('Review',
            style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 18)),
      ),
      body: Stack(
        children: [
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildOffMergeBanner(),
                  Container(
                    width: double.infinity,
                    height: 140,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      image: DecorationImage(
                        image: FileImage(_capturedImage!),
                        fit: BoxFit.cover,
                      ),
                      boxShadow: AppShadows.soft,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                  if (_isProcessingImage && _extractedText == null)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: AppSpacing.xxl),
                      child: Center(
                        child: Column(
                          children: [
                            CircularProgressIndicator(color: AppColors.primary),
                            SizedBox(height: 16),
                            Text('Reading ingredients...',
                                style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    )
                  else if (_extractedText != null)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (widget.fallbackContext == null ||
                            widget.fallbackContext!.productName.isEmpty) ...[
                          const Text(
                            'Product Name (optional):',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _nameController,
                            decoration: InputDecoration(
                              hintText: 'Scanned Product',
                              filled: true,
                              fillColor: AppColors.card,
                              border: OutlineInputBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.base),
                                borderSide:
                                    const BorderSide(color: AppColors.border),
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                        ],
                        const Text(
                          'Extracted text (edit if needed):',
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            color: AppColors.card,
                            borderRadius: BorderRadius.circular(AppRadius.base),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: TextField(
                            controller: _textEditingController,
                            maxLines: 8,
                            style: const TextStyle(
                                fontSize: 15,
                                color: AppColors.textPrimary,
                                height: 1.5),
                            decoration: const InputDecoration(
                              contentPadding: EdgeInsets.all(12),
                              border: InputBorder.none,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Row(
                          children: [
                            Icon(Icons.edit_rounded,
                                size: 14, color: AppColors.textHint),
                            SizedBox(width: 4),
                            Text('Tap to edit text before analyzing',
                                style: TextStyle(
                                    fontSize: 12, color: AppColors.textHint)),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xxl),
                        SizedBox(
                          width: double.infinity,
                          height: 56,
                          child: ElevatedButton(
                            onPressed: _analyzeIngredients,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.lg)),
                              elevation: 0,
                            ),
                            child: const Text('Analyze Ingredients',
                                style: TextStyle(
                                    fontSize: 16,
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600)),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        SizedBox(
                          width: double.infinity,
                          child: TextButton(
                            onPressed: _retakePhoto,
                            child: const Text('Retake Photo',
                                style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600)),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          if (_isProcessingImage && _extractedText != null)
            const Positioned.fill(
              child: KybLoadingWidget(),
            ),
        ],
      ),
    );
  }
}
