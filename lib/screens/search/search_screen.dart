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
  
  static const int _pageLimit = 15;

  List<SearchResultModel> _results = [];
  int _visibleCount = _pageLimit;
  bool _isSearching = false;
  bool _isAnalyzing = false;
  bool _hasSearched = false;
  String? _errorMessage;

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
    super.dispose();
  }

  void _onSearchChanged(String query) {
    if (query.trim().isEmpty) {
      if (mounted) {
        setState(() {
          _results = [];
          _visibleCount = _pageLimit;
          _isSearching = false;
          _hasSearched = false;
          _errorMessage = null;
        });
      }
    } else {
      // Only refresh UI state (clear/search buttons); never auto-search while typing.
      setState(() {});
    }
  }

  Future<void> _performSearch(String query) async {
    if (query.trim().isEmpty) return;
    if (!mounted) return;
    setState(() {
      _isSearching = true;
      _hasSearched = true;
      _errorMessage = null;
      _visibleCount = _pageLimit;
    });

    try {
      final results = await ApiService.searchProducts(query);
      if (mounted) {
        setState(() {
          _results = results;
          _visibleCount = _pageLimit;
          _isSearching = false;
        });
      }
    } catch (e) {
      if (mounted) {
        final msg = e.toString().replaceFirst('Exception: ', '').trim();
        setState(() {
          _results = [];
          _isSearching = false;
          _errorMessage = msg.isNotEmpty
              ? msg
              : 'Could not reach Open Food Facts. Please check your connection and try again.';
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
                          height: 54,
                          clipBehavior: Clip.antiAlias,
                          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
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
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(vertical: 14),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(AppRadius.lg),
                                borderSide: BorderSide.none,
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(AppRadius.lg),
                                borderSide: BorderSide.none,
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(AppRadius.lg),
                                borderSide: BorderSide.none,
                              ),
                              hintText: 'Search products...',
                              hintStyle: const TextStyle(color: AppColors.textHint, fontSize: 15),
                              prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textHint, size: 20),
                              prefixIconConstraints: const BoxConstraints(minWidth: 40),
                              suffixIcon: _searchController.text.isNotEmpty
                                  ? Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          tooltip: 'Search',
                                          icon: const Icon(
                                              Icons.arrow_forward_rounded,
                                              color: AppColors.primary,
                                              size: 20),
                                          splashRadius: 20,
                                          onPressed: () => _performSearch(
                                              _searchController.text),
                                        ),
                                        IconButton(
                                          tooltip: 'Clear',
                                          icon: const Icon(
                                              Icons.cancel_rounded,
                                              color: AppColors.textHint,
                                              size: 20),
                                          splashRadius: 20,
                                          onPressed: () {
                                            _searchController.clear();
                                            _onSearchChanged('');
                                          },
                                        ),
                                      ],
                                    )
                                  : const SizedBox(width: 48, height: 48),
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

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.wifi_off_rounded,
                size: 48,
                color: AppColors.error.withValues(alpha: 0.7),
              ),
              const SizedBox(height: AppSpacing.lg),
              const Text(
                'Search unavailable',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary, height: 1.4),
              ),
              const SizedBox(height: AppSpacing.lg),
              ElevatedButton(
                onPressed: () => _performSearch(_searchController.text),
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
                child: const Text('Try again', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ),
      );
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
        message: 'No usable English products with ingredients matched your search. Try another term or scan the label.',
      );
    }

    final displayCount =
        _results.length < _visibleCount ? _results.length : _visibleCount;
    final hasMore = _results.length > displayCount;

    return ListView.builder(
      padding: const EdgeInsets.all(AppSpacing.xl),
      itemCount: displayCount + (hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == displayCount) {
          final remaining = _results.length - displayCount;
          return Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.lg),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () {
                  setState(() {
                    _visibleCount += _pageLimit;
                  });
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  side: const BorderSide(color: AppColors.primary),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                ),
                child: Text(
                  'Show more ($remaining remaining)',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
          );
        }

        final result = _results[index];
        return SearchResultCard(
          result: result,
          onTap: () => _handleProductSelected(result),
        ).animate()
         .fade(duration: const Duration(milliseconds: 300), curve: Curves.easeOut)
         .slideY(begin: 0.1, end: 0, delay: Duration(milliseconds: index * 35));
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
