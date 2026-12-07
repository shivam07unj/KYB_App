import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../widgets/product_card.dart';
import '../../widgets/glass_container.dart';
import '../../models/product_model.dart';
import '../../models/verdict.dart';
import '../../services/api_service.dart';
import '../../services/history_service.dart';
import '../../widgets/shimmer_card.dart';
import 'package:flutter_animate/flutter_animate.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String _selectedFilter = 'All';
  final _searchController = TextEditingController();
  List<ProductModel> _allHistory = [];
  bool _loading = true;

  final List<String> _filters = [
    'All',
    'Safe',
    'Caution',
    'Avoid',
  ];

  @override
  void initState() {
    super.initState();
    _loadHistory();
    _searchController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    final history = await HistoryService.getHistory();
    if (mounted) {
      setState(() {
        _allHistory = history;
        _loading = false;
      });
    }
  }

  List<ProductModel> get _filteredProducts {
    var list = _allHistory;

    // Filter by verdict
    if (_selectedFilter != 'All') {
      list = list.where((p) {
        switch (_selectedFilter) {
          case 'Safe':
            return p.verdict == Verdict.safe;
          case 'Caution':
            return p.verdict == Verdict.caution;
          case 'Avoid':
            return p.verdict == Verdict.avoid;
          default:
            return true;
        }
      }).toList();
    }

    // Search filter
    final query = _searchController.text.trim().toLowerCase();
    if (query.isNotEmpty) {
      list = list
          .where((p) =>
              p.name.toLowerCase().contains(query) ||
              p.brand.toLowerCase().contains(query))
          .toList();
    }

    return list;
  }

  Future<void> _deleteItem(ProductModel product) async {
    await HistoryService.removeScan(product.id);
    await _loadHistory();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${product.name} removed from history'),
          backgroundColor: AppColors.textSecondary,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final products = _filteredProducts;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl, AppSpacing.xl, AppSpacing.xl, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'History',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                      letterSpacing: -0.5,
                    ),
                  ),
                  if (_allHistory.isNotEmpty)
                    TextButton.icon(
                      onPressed: () async {
                        final confirm = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            backgroundColor: AppColors.card,
                            title: const Text('Clear History',
                                style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w700)),
                            content: const Text(
                                'Remove all scanned products?',
                                style: TextStyle(
                                    color: AppColors.textSecondary)),
                            actions: [
                              TextButton(
                                onPressed: () =>
                                    Navigator.pop(ctx, false),
                                child: const Text('Cancel'),
                              ),
                              TextButton(
                                onPressed: () =>
                                    Navigator.pop(ctx, true),
                                child: Text('Clear',
                                    style: TextStyle(
                                        color: AppColors.error)),
                              ),
                            ],
                          ),
                        );
                        if (confirm == true) {
                          await HistoryService.clearHistory();
                          _loadHistory();
                        }
                      },
                      icon: const Icon(Icons.delete_sweep_rounded,
                          size: 18, color: AppColors.error),
                      label: const Text('Clear',
                          style: TextStyle(color: AppColors.error)),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                _loading
                    ? 'Fetching your past scans...'
                    : '${_allHistory.length} item${_allHistory.length == 1 ? '' : 's'} in your scan history',
                style: const TextStyle(
                    fontSize: 15, color: AppColors.textSecondary),
              ),
              const SizedBox(height: AppSpacing.xl),

              // Search bar
              GlassContainer(
                opacity: 0.75,
                blur: 20,
                borderRadius: AppRadius.base,
                child: TextField(
                  controller: _searchController,
                  decoration: const InputDecoration(
                    hintText: 'Search history...',
                    hintStyle:
                        TextStyle(color: AppColors.textHint, fontSize: 15),
                    prefixIcon: Padding(
                      padding: EdgeInsets.only(left: 16, right: 8),
                      child: Icon(Icons.search_rounded,
                          color: AppColors.textHint, size: 22),
                    ),
                    prefixIconConstraints: BoxConstraints(minWidth: 48),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.base),

              // Filter chips
              SizedBox(
                height: 40,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: _filters.length,
                  itemBuilder: (context, index) {
                    final filter = _filters[index];
                    final isSelected = _selectedFilter == filter;

                    return GestureDetector(
                      onTap: () =>
                          setState(() => _selectedFilter = filter),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.only(right: 10),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 8),
                        decoration: BoxDecoration(
                          gradient: isSelected
                              ? AppGradients.primaryButton
                              : null,
                          color: isSelected ? null : AppColors.card,
                          borderRadius:
                              BorderRadius.circular(AppRadius.full),
                          border: Border.all(
                            color: isSelected
                                ? Colors.transparent
                                : AppColors.divider,
                            width: 1.5,
                          ),
                          boxShadow:
                              isSelected ? null : AppShadows.soft,
                        ),
                        child: Text(
                          filter,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: isSelected
                                ? Colors.white
                                : AppColors.textSecondary,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: AppSpacing.xl),

              // Product list
              Expanded(
                child: _loading
                    ? ListView.builder(
                        padding: const EdgeInsets.only(bottom: 100),
                        itemCount: 4,
                        itemBuilder: (context, index) => const ShimmerCard(compact: false),
                      )
                    : products.isNotEmpty
                        ? RefreshIndicator(
                            onRefresh: _loadHistory,
                            color: AppColors.primary,
                            child: ListView.builder(
                              padding:
                                  const EdgeInsets.only(bottom: 100),
                              itemCount: products.length,
                              itemBuilder: (context, index) {
                                final p = products[index];
                                return Dismissible(
                                  key: Key(p.id),
                                  direction:
                                      DismissDirection.endToStart,
                                  background: Container(
                                    alignment: Alignment.centerRight,
                                    padding: const EdgeInsets.only(
                                        right: 20),
                                    margin: const EdgeInsets.only(
                                        bottom: 12),
                                    decoration: BoxDecoration(
                                      color: AppColors.error
                                          .withOpacity(0.1),
                                      borderRadius:
                                          BorderRadius.circular(
                                              AppRadius.lg),
                                    ),
                                    child: const Icon(
                                        Icons.delete_rounded,
                                        color: AppColors.error),
                                  ),
                                  onDismissed: (_) =>
                                      _deleteItem(p),
                                  child: ProductCard(
                                    product: p,
                                    compact: false,
                                    onTap: () async {
                                      final refreshed = await ApiService
                                          .reanalyzeWithCurrentProfile(p);
                                      if (!context.mounted) return;
                                      Navigator.of(context).pushNamed(
                                        '/product',
                                        arguments: refreshed,
                                      );
                                    },
                                  ),
                                ).animate()
                                 .fade(duration: const Duration(milliseconds: 300), curve: Curves.easeOut)
                                 .slideY(begin: 0.1, end: 0, delay: Duration(milliseconds: index * 50));
                              },
                            ),
                          )
                        : Center(
                            child: Column(
                              mainAxisAlignment:
                                  MainAxisAlignment.center,
                              children: [
                                Icon(Icons.history_rounded,
                                    size: 56,
                                    color: AppColors.textHint
                                        .withOpacity(0.3)),
                                const SizedBox(height: 12),
                                Text(
                                  _allHistory.isEmpty
                                      ? 'No scans yet'
                                      : 'No matches found',
                                  style: const TextStyle(
                                      fontSize: 16,
                                      color: AppColors.textHint),
                                ),
                                if (_allHistory.isEmpty) ...[
                                  const SizedBox(height: 8),
                                  const Text(
                                    'Use the Scan tab to analyse a product',
                                    style: TextStyle(
                                        fontSize: 13,
                                        color: AppColors.textHint),
                                  ),
                                ],
                              ],
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
