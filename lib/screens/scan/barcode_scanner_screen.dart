import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../theme/app_theme.dart';
import '../../widgets/scan/scanner_overlay_widget.dart';
import '../../widgets/kyb_loading_widget.dart';
import '../../services/api_service.dart';
import '../../services/openfoodfacts_service.dart';
import '../../services/user_profile_service.dart';

class BarcodeScannerScreen extends StatefulWidget {
  const BarcodeScannerScreen({super.key});

  @override
  State<BarcodeScannerScreen> createState() => _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends State<BarcodeScannerScreen>
    with WidgetsBindingObserver {
  late final MobileScannerController _scannerController;
  
  PermissionStatus _cameraStatus = PermissionStatus.denied;
  bool _isCheckingPermission = true;
  bool _isProcessing = false;
  bool _isTorchOn = false;
  
  // Shake/Stability detection logic
  Timer? _stabilityTimer;
  Timer? _hintCycleTimer;
  int _currentHintIndex = 0;
  bool _showStabilityHints = false;

  final List<Map<String, dynamic>> _hints = [
    {'text': 'Point camera at the barcode', 'icon': Icons.center_focus_weak},
    {'text': 'Hold steady for a moment...', 'icon': Icons.pan_tool},
    {'text': 'Make sure barcode is well lit', 'icon': Icons.wb_sunny},
    {'text': 'Having trouble? Try entering manually', 'icon': Icons.keyboard},
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scannerController = MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
      facing: CameraFacing.back,
      torchEnabled: false,
    );
    _checkPermissionAndStart();
  }

  Future<void> _checkPermissionAndStart() async {
    final status = await Permission.camera.status;
    if (status.isGranted) {
      setState(() {
        _cameraStatus = status;
        _isCheckingPermission = false;
      });
      _startStabilityTimer();
    } else {
      final requested = await Permission.camera.request();
      setState(() {
        _cameraStatus = requested;
        _isCheckingPermission = false;
      });
      if (requested.isGranted) {
        _startStabilityTimer();
      }
    }
  }

  void _startStabilityTimer() {
    _stabilityTimer?.cancel();
    _hintCycleTimer?.cancel();
    _showStabilityHints = false;
    _currentHintIndex = 0;
    
    _stabilityTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && !_isProcessing) {
        setState(() {
          _showStabilityHints = true;
        });
        _hintCycleTimer = Timer.periodic(const Duration(seconds: 3), (timer) {
          if (mounted) {
            setState(() {
              _currentHintIndex = (_currentHintIndex + 1) % _hints.length;
            });
          }
        });
      }
    });
  }

  void _resetStabilityTimer() {
    _startStabilityTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_scannerController.value.isInitialized) return;
    
    switch (state) {
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        return;
      case AppLifecycleState.resumed:
        _scannerController.start();
        _startStabilityTimer();
        break;
      case AppLifecycleState.inactive:
        _scannerController.stop();
        _stabilityTimer?.cancel();
        _hintCycleTimer?.cancel();
        break;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scannerController.dispose();
    _stabilityTimer?.cancel();
    _hintCycleTimer?.cancel();
    super.dispose();
  }

  Future<void> _handleBarcodeDetected(BarcodeCapture capture) async {
    // CRITICAL FIX: Scan lock protects against rapid duplicate scans
    if (_isProcessing) return;

    final List<Barcode> barcodes = capture.barcodes;
    if (barcodes.isEmpty || barcodes.first.rawValue == null) return;
    
    final barcode = barcodes.first.rawValue!;
    if (barcode.trim().isEmpty) return;

    // Scan lock engaged
    setState(() => _isProcessing = true);
    HapticFeedback.mediumImpact();
    
    _scannerController.stop();
    _stabilityTimer?.cancel();
    _hintCycleTimer?.cancel();

    try {
      // Show loading mini-sheet while fetching from OpenFoodFacts
      _showMiniLoadingSheet(barcode);
      
      final profile = await UserProfileService().getProfile();
      final product = await ApiService.scanBarcode(
        barcode: barcode,
        userProfile: profile,
      );
      
      if (!mounted) return;
      HapticFeedback.lightImpact();
      Navigator.of(context).pop(); // Close mini sheet
      
      // Successfully got product, navigate to result
      Navigator.of(context).pushReplacementNamed('/product', arguments: product);
      
    } on ProductNotFoundException catch (_) {
      if (!mounted) return;
      Navigator.of(context).pop(); // Close mini sheet
      HapticFeedback.heavyImpact();
      _showProductNotFoundSheet(barcode);
    } catch (e) {
      // Basic Error State (network/other API issue)
      if (!mounted) return;
      Navigator.of(context).pop(); // Close mini sheet
      HapticFeedback.heavyImpact();
      _showErrorSheet('Network error or server unavailable. Please check your internet connection and try again.');
    }
  }

  void _showMiniLoadingSheet(String barcode) {
    showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(AppSpacing.xl),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: AppColors.primary),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Fetching product info...',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Barcode: $barcode',
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showProductNotFoundSheet(String barcode) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.xl),
                decoration: BoxDecoration(
                  color: AppColors.error.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.search_off_rounded, color: AppColors.error, size: 40),
              ),
              const SizedBox(height: AppSpacing.lg),
              const Text(
                'Product not in database yet',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
              ),
              const SizedBox(height: AppSpacing.base),
              const Text(
                "We couldn't find this barcode in our global database. You can still scan the ingredients label directly!",
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, color: AppColors.textSecondary, height: 1.4),
              ),
              const SizedBox(height: AppSpacing.xl),
              // Options to fallback
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    // Open OCR screen
                    Navigator.of(context).pushReplacementNamed('/ocr'); // assumes routing map has it
                  },
                  icon: const Icon(Icons.document_scanner, color: Colors.white),
                  label: const Text('Scan ingredients label instead', style: TextStyle(color: Colors.white)),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    // Open manual entry or go back
                    _openManualEntrySheet();
                  },
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: const Text('Enter barcode manually', style: TextStyle(color: AppColors.primary, fontSize: 16, fontWeight: FontWeight.w600)),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    setState(() => _isProcessing = false);
                    _scannerController.start();
                    _startStabilityTimer();
                  },
                  child: const Text('Try another product', style: TextStyle(color: AppColors.textHint)),
                ),
              ),
            ],
          ),
        ),
      ),
    ).then((_) {
      if (!_isProcessing) {
        _scannerController.start();
        _startStabilityTimer();
      }
    });
  }

  void _showErrorSheet(String message) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.wifi_off_rounded, color: AppColors.error, size: 48),
              const SizedBox(height: AppSpacing.md),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textPrimary, fontSize: 16),
              ),
              const SizedBox(height: AppSpacing.xl),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: const Text('Dismiss', style: TextStyle(color: Colors.white)),
                ),
              ),
            ],
          ),
        ),
      ),
    ).then((_) {
      setState(() => _isProcessing = false);
      _scannerController.start();
      _startStabilityTimer();
    });
  }

  void _openManualEntrySheet() {
    final TextEditingController manualController = TextEditingController();
    
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.xl, AppSpacing.xl, MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.xl),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Enter barcode', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
              const SizedBox(height: AppSpacing.sm),
              const Text('Type the number below the barcode', style: TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: AppSpacing.xl),
              TextField(
                controller: manualController,
                keyboardType: TextInputType.number,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: 'e.g. 5000159461122',
                  filled: true,
                  fillColor: AppColors.background,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: () {
                    final text = manualController.text.trim();
                    if (text.isEmpty) return;
                    Navigator.pop(ctx);
                    
                    // Simulate scan with manual barcode
                    setState(() => _isProcessing = false);
                    _handleBarcodeDetected(BarcodeCapture(barcodes: [Barcode(rawValue: text)]));
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                  ),
                  child: const Text('Search', style: TextStyle(fontSize: 16, color: Colors.white, fontWeight: FontWeight.w600)),
                ),
              )
            ],
          ),
        ),
      ),
    ).then((_) {
      if (!_isProcessing) {
        _scannerController.start();
        _startStabilityTimer();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isCheckingPermission) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator(color: AppColors.primary)),
      );
    }

    if (!_cameraStatus.isGranted) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0, iconTheme: const IconThemeData(color: AppColors.textPrimary)),
        body: _buildPermissionDeniedView(),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // 1. Camera View
          MobileScanner(
            controller: _scannerController,
            onDetect: _handleBarcodeDetected,
            errorBuilder: (context, error, child) {
              return Center(child: Text('Scanner error: $error', style: const TextStyle(color: Colors.white)));
            },
          ),
          
          // 2. Animated Overlay Frame
          ScannerOverlayWidget(
            cutoutWidth: 280,
            cutoutHeight: 280,
            isScanning: !_isProcessing,
          ),
          
          // 3. Top Action Bar
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const Text(
                    'Scan Barcode',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      _isTorchOn ? Icons.flashlight_on_rounded : Icons.flashlight_off_rounded,
                      color: Colors.white, 
                      size: 26,
                    ),
                    onPressed: () {
                      _scannerController.toggleTorch();
                      setState(() => _isTorchOn = !_isTorchOn);
                    },
                  ),
                ],
              ),
            ),
          ),
          
          // 4. Bottom Panel (Solid)
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              height: 220,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Column(
                    children: [
                      // Status Hints Cycling
                      Expanded(
                        child: Center(
                          child: _showStabilityHints
                              ? AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 400),
                                  transitionBuilder: (child, animation) => FadeTransition(opacity: animation, child: SlideTransition(position: Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero).animate(animation), child: child)),
                                  child: GestureDetector(
                                    key: ValueKey<int>(_currentHintIndex),
                                    onTap: _currentHintIndex == 3 ? _openManualEntrySheet : null,
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          _hints[_currentHintIndex]['icon'] as IconData,
                                          size: 36,
                                          color: _currentHintIndex == 3 ? AppColors.primary : AppColors.textHint,
                                        ),
                                        const SizedBox(height: 12),
                                        Text(
                                          _hints[_currentHintIndex]['text'] as String,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: _currentHintIndex == 3 ? FontWeight.w600 : FontWeight.w500,
                                            color: _currentHintIndex == 3 ? AppColors.primary : AppColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: const [
                                    Icon(Icons.qr_code_scanner_rounded, size: 36, color: AppColors.primary),
                                    SizedBox(height: 12),
                                    Text('Looking for barcode...', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                                  ],
                                ),
                        ),
                      ),
                      
                      const Divider(height: 32),
                      
                      // Manual Entry Shortcut
                      TextButton(
                        onPressed: _openManualEntrySheet,
                        child: const Text(
                          'Enter barcode number instead →',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.primary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionDeniedView() {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.08),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.camera_alt_rounded, size: 80, color: AppColors.primary),
          ),
          const SizedBox(height: AppSpacing.xxl),
          const Text(
            'Camera access needed',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
          ),
          const SizedBox(height: AppSpacing.md),
          const Text(
            'KYB needs camera access to scan barcodes and read ingredient labels safely on your device.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, color: AppColors.textSecondary, height: 1.4),
          ),
          const SizedBox(height: AppSpacing.xxl),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () async {
                if (_cameraStatus.isPermanentlyDenied) {
                  await openAppSettings();
                } else {
                  await _checkPermissionAndStart();
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
              ),
              child: Text(
                _cameraStatus.isPermanentlyDenied ? 'Open Settings' : 'Allow Camera Access',
                style: const TextStyle(fontSize: 16, color: Colors.white, fontWeight: FontWeight.w600),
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
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel & enter manually instead', style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }
}
