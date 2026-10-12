import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../theme/app_theme.dart';
import '../../models/user_profile_model.dart';
import '../../services/api_service.dart';
import '../../services/history_service.dart';
import '../../services/user_profile_service.dart';
import '../../models/product_model.dart';
import '../../widgets/kyb_loading_widget.dart';
import 'barcode_scanner_screen.dart';
import 'ocr_scanner_screen.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  bool _isLoading = false;
  final TextEditingController _barcodeController = TextEditingController();
  final TextEditingController _ingredientsController = TextEditingController();
  List<ProductModel> _recentScans = [];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void dispose() {
    _barcodeController.dispose();
    _ingredientsController.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    final history = await HistoryService.getHistory();
    if (mounted) {
      setState(() {
        _recentScans = history.take(2).toList();
      });
    }
  }

  Future<UserProfileModel> _loadUserProfile() async {
    // Load real profile from Supabase; fall back to empty profile for guest users
    final profile = await UserProfileService().getProfile();
    return profile ?? UserProfileModel();
  }

  // ── Manual Barcode Entry ─────────────────────────────────────────
  Future<void> _showBarcodeScanDialog() async {
    _barcodeController.clear();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
        title: const Text('Enter Barcode', style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
        content: TextField(
          controller: _barcodeController,
          keyboardType: TextInputType.number,
          autofocus: true,
          style: const TextStyle(color: AppColors.textPrimary),
          decoration: InputDecoration(
            hintText: 'e.g. 8901030868139',
            hintStyle: const TextStyle(color: AppColors.textHint),
            filled: true,
            fillColor: AppColors.background,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.base), borderSide: BorderSide.none),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel', style: TextStyle(color: AppColors.textSecondary))),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.base))),
            child: const Text('Search', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true && _barcodeController.text.trim().isNotEmpty) {
      await _analyseBarcode(_barcodeController.text.trim());
    }
  }

  Future<void> _analyseBarcode(String barcode) async {
    setState(() => _isLoading = true);
    try {
      final userProfile = await _loadUserProfile();
      final product = await ApiService.scanBarcode(barcode: barcode, userProfile: userProfile);
      await HistoryService.addScan(product);
      _loadHistory(); // Refresh history
      _navigateToResult(product);
    } catch (e) {
      _showError('Could not find product.\n$e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Manual Ingredient Entry ─────────────────────────────────────
  Future<void> _showTextInputDialog() async {
    _ingredientsController.clear();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
        title: const Text('Enter Ingredients', style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
        content: TextField(
          controller: _ingredientsController,
          maxLines: 5,
          autofocus: true,
          style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
          decoration: InputDecoration(
            hintText: 'Paste or type the ingredients list from the packaging…\ne.g. Wheat flour, palm oil, sugar, E211, E102',
            hintStyle: const TextStyle(color: AppColors.textHint, fontSize: 12),
            filled: true,
            fillColor: AppColors.background,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.base), borderSide: BorderSide.none),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel', style: TextStyle(color: AppColors.textSecondary))),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.base))),
            child: const Text('Analyse', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true && _ingredientsController.text.trim().isNotEmpty) {
      await _analyseText(_ingredientsController.text.trim());
    }
  }

  Future<void> _analyseText(String text) async {
    setState(() => _isLoading = true);
    try {
      final userProfile = await _loadUserProfile();
      final product = await ApiService.analyzeIngredients(ingredients: text, productName: 'Scanned Product', userProfile: userProfile);
      await HistoryService.addScan(product);
      _loadHistory();
      _navigateToResult(product);
    } catch (e) {
      _showError('Analysis failed.\n$e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _navigateToResult(ProductModel product) {
    if (!mounted) return;
    HapticFeedback.lightImpact();
    Navigator.of(context).pushNamed('/product', arguments: product);
  }

  void _showError(String message) {
    if (!mounted) return;
    HapticFeedback.heavyImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(color: Colors.white)),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.base)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.xl, AppSpacing.xl, 100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Scan a Product', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppColors.textPrimary, letterSpacing: -0.5)),
                  const SizedBox(height: 4),
                  const Text("Know what's in your food before you eat it", style: TextStyle(fontSize: 15, color: AppColors.textSecondary)),
                  const SizedBox(height: AppSpacing.xxl),

                  // Option 1: Barcode Scanner
                  _buildOptionCard(
                    title: 'Scan Barcode',
                    subtitle: 'Point at the barcode on the back/bottom of the pack',
                    tagText: 'Fastest — gets full product info',
                    tagColor: AppColors.primary,
                    icon: Icons.qr_code_scanner_rounded,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()));
                    },
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // Option 2: OCR Scanner
                  _buildOptionCard(
                    title: 'Scan Label',
                    subtitle: 'Point camera at the ingredients list on the pack',
                    tagText: 'Works without barcode',
                    tagColor: Colors.blueAccent,
                    icon: Icons.document_scanner_rounded,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const OcrScannerScreen()));
                    },
                  ),

                  // Divider
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
                    child: Row(
                      children: [
                        const Expanded(child: Divider(color: AppColors.divider)),
                        const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text('or', style: TextStyle(color: AppColors.textHint, fontWeight: FontWeight.w600))),
                        const Expanded(child: Divider(color: AppColors.divider)),
                      ],
                    ),
                  ),

                  // Manual Entry Section
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _isLoading ? null : _showBarcodeScanDialog,
                          icon: const Icon(Icons.dialpad_rounded, size: 18),
                          label: const Text('Type Barcode', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.textSecondary,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            side: BorderSide(color: AppColors.divider, width: 1.5),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _isLoading ? null : _showTextInputDialog,
                          icon: const Icon(Icons.edit_note_rounded, size: 18),
                          label: const Text('Type Ingredients', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.textSecondary,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            side: BorderSide(color: AppColors.divider, width: 1.5),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                          ),
                        ),
                      ),
                    ],
                  ),

                  // Bottom Tip
                  const SizedBox(height: AppSpacing.xxl),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    decoration: BoxDecoration(
                      color: AppColors.textHint.withOpacity(0.05),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(color: AppColors.divider),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.lightbulb_outline, color: AppColors.textSecondary, size: 20),
                        const SizedBox(width: AppSpacing.md),
                        const Expanded(
                          child: Text(
                            "Pro tip: Barcode scanning gives you nutrition data + ingredients. Label scanning gives ingredients only.",
                            style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Recent Scans
                  if (_recentScans.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xxl),
                    const Text('Recently scanned', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                    const SizedBox(height: AppSpacing.md),
                    ..._recentScans.map((product) => Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.md),
                          child: InkWell(
                            onTap: () => _navigateToResult(product),
                            borderRadius: BorderRadius.circular(AppRadius.lg),
                            child: Container(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              decoration: BoxDecoration(
                                color: AppColors.card,
                                borderRadius: BorderRadius.circular(AppRadius.lg),
                                border: Border.all(color: AppColors.divider),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color: AppColors.background,
                                      borderRadius: BorderRadius.circular(AppRadius.base),
                                    ),
                                    child: const Icon(Icons.history_rounded, color: AppColors.textHint),
                                  ),
                                  const SizedBox(width: AppSpacing.md),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          product.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          product.brand.isNotEmpty ? product.brand : 'Unknown Brand',
                                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(Icons.chevron_right_rounded, color: AppColors.textHint),
                                ],
                              ),
                            ),
                          ),
                        )),
                  ]
                ],
              ),
            ),
          ),
          if (_isLoading)
            const Positioned.fill(
              child: KybLoadingWidget(),
            ),
        ],
      ),
    );
  }

  Widget _buildOptionCard({required String title, required String subtitle, required String tagText, required Color tagColor, required IconData icon, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.xl),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.divider),
          boxShadow: AppShadows.soft,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: tagColor.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 28, color: tagColor),
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                  const SizedBox(height: 4),
                  Text(subtitle, style: const TextStyle(fontSize: 14, color: AppColors.textSecondary, height: 1.3)),
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: tagColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Text(tagText, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: tagColor)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
