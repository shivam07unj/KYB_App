import 'dart:async';
import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../services/api_service.dart';
import '../../services/openfoodfacts_service.dart';
import '../../models/search_result_model.dart';
import '../../widgets/search_result_card.dart';
import '../../widgets/kyb_loading_widget.dart';
import '../../widgets/scan/missing_ingredients_sheet.dart';
import 'package:flutter_animate/flutter_animate.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  
  List<SearchResultModel> _results = [];
  bool _isSearching = false;
  bool _isAnalyzing = false;
  bool _hasSearched = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    // Auto-focus the search bar when the screen opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      FocusScope.of(context).requestFocus(_searchFocus);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    if (query.trim().isEmpty) {
      if (mounted) {
        setState(() {
          _results = [];
          _isSearching = false;
          _hasSearched = false;
        });
      }
    } else {
      _debounce = Timer(const Duration(milliseconds: 600), () {
        _performSearch(query);
      });
      setState(() {});
    }
  }

  Future<void> _performSearch(String query) async {
    if (query.trim().isEmpty) return;
    if (!mounted) return;
    setState(() {
      _isSearching = true;
      _hasSearched = true;
    });

    try {
      final results = await ApiService.searchProducts(query);
      if (mounted) {
        setState(() {
          _results = results;
          _isSearching = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _results = [];
          _isSearching = false;
        });
      }
    }
  }

  Future<void> _handleProductSelected(SearchResultModel result) async {
    // Unfocus keyboard
    FocusScope.of(context).unfocus();
    
    setState(() => _isAnalyzing = true);

    try {
      // Use existing scan logic to fetch full product + run analysis + save history
      final product = await ApiService.scanBarcode(barcode: result.code);
      if (!mounted) return;
      
      Navigator.of(context).pushNamed('/product', arguments: product);
    } on ProductNotFoundException catch (_) {
      if (!mounted) return;
      showMissingIngredientsOcrSheet(context, barcode: result.code);
    } on MissingIngredientsException catch (e) {
      if (!mounted) return;
      showMissingIngredientsOcrSheet(
        context,
        barcode: e.barcode,
        fallbackContext: e.toFallbackContext(),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('We couldn\'t reach the database. Try again shortly.', style: TextStyle(color: Colors.white)),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isAnalyzing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          SafeArea(
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.sm, AppSpacing.lg, AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    border: Border(bottom: BorderSide(color: AppColors.divider)),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.textPrimary, size: 20),
                        onPressed: () => Navigator.pop(context),
                      ),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                          decoration: BoxDecoration(
                            color: AppColors.card,
                            borderRadius: BorderRadius.circular(AppRadius.lg),
                            border: Border.all(color: AppColors.border),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.03),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: TextField(
                            controller: _searchController,
                            focusNode: _searchFocus,
                            autocorrect: true,
                            enableSuggestions: true,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.search,
                            onChanged: _onSearchChanged,
                            onSubmitted: _performSearch,
                            style: const TextStyle(color: AppColors.textPrimary, fontSize: 16),
                            decoration: InputDecoration(
                              hintText: 'Search products...',
                              hintStyle: const TextStyle(color: AppColors.textHint, fontSize: 15),
                              border: InputBorder.none,
                              prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textHint, size: 20),
                              prefixIconConstraints: const BoxConstraints(minWidth: 40),
                              suffixIcon: _searchController.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.cancel_rounded, color: AppColors.textHint, size: 20),
                                      splashRadius: 20,
                                      onPressed: () {
                                        _searchController.clear();
                                        _onSearchChanged('');
                                      },
                                    )
                                  : const SizedBox(width: 48, height: 48), // maintain size so layout doesn't jump
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // Results Body
                Expanded(
                  child: _buildBody(),
                ),
              ],
            ),
          ),
          
          // Analysis Loading Overlay
          if (_isAnalyzing)
            const Positioned.fill(
              child: KybLoadingWidget(),
            ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isSearching) {
      return const Center(child: CircularProgressIndicator(color: AppColors.primary));
    }
    
    if (!_hasSearched) {
      return _buildEmptyState(
        icon: Icons.search_rounded,
        title: 'Find any product',
        message: 'Type a brand or product name to discover healthy alternatives.',
      );
    }
    
    if (_results.isEmpty) {
      return _buildEmptyState(
        icon: Icons.search_off_rounded,
        title: 'No products found',
        message: 'Try modifying your search or scan a barcode directly.',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(AppSpacing.xl),
      itemCount: _results.length,
      itemBuilder: (context, index) {
        final result = _results[index];
        return SearchResultCard(
          result: result,
          onTap: () => _handleProductSelected(result),
        ).animate()
         .fade(duration: const Duration(milliseconds: 300), curve: Curves.easeOut)
         .slideY(begin: 0.1, end: 0, delay: Duration(milliseconds: index * 50));
      },
    );
  }

  Widget _buildEmptyState({required IconData icon, required String title, required String message}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.xl),
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.05),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 48, color: AppColors.primary.withOpacity(0.5)),
            ),
            const SizedBox(height: AppSpacing.xl),
            Text(
              title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
