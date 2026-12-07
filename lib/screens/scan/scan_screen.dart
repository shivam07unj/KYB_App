import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../theme/app_theme.dart';
import '../../services/api_service.dart';
import '../../services/history_service.dart';
import '../../services/meal_input.dart';
import '../../services/openfoodfacts_service.dart';
import '../../models/dish_model.dart';
import '../../models/product_model.dart';
import '../../widgets/kyb_loading_widget.dart';
import '../../widgets/scan/missing_ingredients_sheet.dart';
import 'barcode_scanner_screen.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  bool _isLoading = false;
  final TextEditingController _barcodeController = TextEditingController();
  final TextEditingController _ingredientsController = TextEditingController();
  final TextEditingController _mealSearchController = TextEditingController();
  final MealInput _mealInput = DishNameMealInput();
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
    _mealSearchController.dispose();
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
      final product = await ApiService.scanBarcode(barcode: barcode);
      await HistoryService.addScan(product);
      _loadHistory(); // Refresh history
      _navigateToResult(product);
    } on ProductNotFoundException catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
        showMissingIngredientsOcrSheet(context, barcode: barcode);
      }
    } on MissingIngredientsException catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        showMissingIngredientsOcrSheet(
          context,
          barcode: e.barcode,
          fallbackContext: e.toFallbackContext(),
        );
      }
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
      final product = await ApiService.analyzeIngredients(
        ingredients: text,
        productName: 'Scanned Product',
        scanSource: 'manual entry',
      );
      await HistoryService.addScan(product);
      _loadHistory();
      _navigateToResult(product);
    } catch (e) {
      _showError('Analysis failed.\n$e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Opens a searchable dish selector powered by [MealInput] (`DishNameMealInput`).
  /// Photo-based meal recognition is a future step: an image classifier can
  /// later supply a predicted dish name straight into the same [MealInput].
  Future<void> _openMealPickerSheet() async {
    _mealSearchController.clear();
    List<DishModel> filteredDishes = await _mealInput.searchDishes('');
    if (!mounted) return;
    int searchSeq = 0;

    final selected = await showModalBottomSheet<DishModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
          return Container(
            height: MediaQuery.of(ctx).size.height * 0.78,
            padding: EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.lg,
              AppSpacing.xl,
              bottomInset + AppSpacing.lg,
            ),
            decoration: const BoxDecoration(
              color: AppColors.card,
              borderRadius:
                  BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.divider,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  const Text(
                    'Search a Meal / Dish',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Pick a dish to estimate its score & personal verdict from reference recipes.',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: _mealSearchController,
                    autofocus: true,
                    onChanged: (q) async {
                      final seq = ++searchSeq;
                      final matches = await _mealInput.searchDishes(q);
                      if (ctx.mounted && seq == searchSeq) {
                        setSheetState(() => filteredDishes = matches);
                      }
                    },
                    decoration: InputDecoration(
                      hintText: 'e.g. dal tadka, vada pav, masala dosa...',
                      prefixIcon: const Icon(Icons.search_rounded,
                          color: AppColors.textHint),
                      filled: true,
                      fillColor: AppColors.background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Expanded(
                    child: filteredDishes.isEmpty
                        ? Center(
                            child: Text(
                              _mealSearchController.text.trim().isEmpty
                                  ? 'Dishes database not loaded. Run a full app restart (or flutter clean on Web).'
                                  : 'No matching dish found. Try another name or alias.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: AppColors.textHint),
                            ),
                          )
                        : ListView.separated(
                            itemCount: filteredDishes.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1, color: AppColors.divider),
                            itemBuilder: (_, index) {
                              final dish = filteredDishes[index];
                              return ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                    vertical: 4, horizontal: 4),
                                leading: Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: Colors.deepOrange
                                        .withValues(alpha: 0.12),
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.base),
                                  ),
                                  child: const Icon(
                                    Icons.restaurant_menu_rounded,
                                    color: Colors.deepOrange,
                                    size: 20,
                                  ),
                                ),
                                title: Text(
                                  dish.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                subtitle: Text(
                                  '${dish.category} • ~${dish.typicalPortionG}g portion',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                trailing: const Icon(
                                  Icons.chevron_right_rounded,
                                  color: AppColors.textHint,
                                ),
                                onTap: () => Navigator.pop(ctx, dish),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (selected != null) {
      await _analyseDish(selected);
    }
  }

  Future<void> _analyseDish(DishModel dish) async {
    setState(() => _isLoading = true);
    try {
      final product = await _mealInput.analyzeMeal(dish);
      await HistoryService.addScan(product);
      _loadHistory();
      _navigateToResult(product);
    } catch (e) {
      _showError('Meal analysis failed.\n$e');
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
                    subtitle: kIsWeb
                        ? 'Paste the ingredients from the label'
                        : 'Point camera at the ingredients list on the pack',
                    tagText: 'Works without barcode',
                    tagColor: Colors.blueAccent,
                    icon: Icons.document_scanner_rounded,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      Navigator.of(context).pushNamed('/ocr');
                    },
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // Option 3: Meal / Dish Estimate (dish-name lookup via MealInput)
                  _buildOptionCard(
                    title: 'Meal',
                    subtitle: 'Search ~40 Indian dishes by name for an estimated verdict',
                    tagText: 'Reference recipe estimate',
                    tagColor: Colors.deepOrange,
                    icon: Icons.restaurant_menu_rounded,
                    onTap: _isLoading
                        ? () {}
                        : () {
                            HapticFeedback.selectionClick();
                            _openMealPickerSheet();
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
                            onTap: () async {
                              final refreshed = await ApiService
                                  .reanalyzeWithCurrentProfile(product);
                              if (!mounted) return;
                              _navigateToResult(refreshed);
                            },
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
