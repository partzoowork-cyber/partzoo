import 'dart:convert';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/responsive_layout.dart';
import 'product_detail_screen.dart';

class UserSearchTab extends StatefulWidget {
  final String? initialQuery;
  final int? initialCategoryId;
  final String? fixedSellerType;
  const UserSearchTab({super.key, this.initialQuery, this.initialCategoryId, this.fixedSellerType});

  @override
  State<UserSearchTab> createState() => _UserSearchTabState();
}

class _UserSearchTabState extends State<UserSearchTab> {
  final _queryCtrl = TextEditingController();
  bool _aiMode = false;
  bool _loading = false;
  String? _error;

  // Standard filters
  int? _categoryId;
  int? _brandId;
  int? _makeId;
  String? _sellerType;
  bool _inStockOnly = false;
  String _sort = 'relevance';
  String _maxPrice = '';

  // Metadata
  List<dynamic> _categories = [];
  List<dynamic> _brands = [];
  List<dynamic> _makes = [];

  // Results
  List<dynamic> _products = [];
  Map<String, dynamic>? _aiMeta;

  @override
  void initState() {
    super.initState();
    _categoryId = widget.initialCategoryId;
    _sellerType = widget.fixedSellerType;
    if (widget.initialQuery != null) _queryCtrl.text = widget.initialQuery!;
    _loadFiltersAndSearch();
  }

  Future<void> _loadFiltersAndSearch() async {
    try {
      final meta = await Future.wait([
        ApiService.getCategories(),
        ApiService.getBrands(),
        ApiService.getVehicleMakes(),
      ]);
      if (meta[0].statusCode == 200) _categories = json.decode(meta[0].body) as List;
      if (meta[1].statusCode == 200) _brands = json.decode(meta[1].body) as List;
      if (meta[2].statusCode == 200) _makes = json.decode(meta[2].body) as List;
    } catch (_) {}
    await _runSearch();
  }

  Future<void> _runSearch() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_aiMode && _queryCtrl.text.trim().isNotEmpty) {
        final resp = await ApiService.aiSearch(_queryCtrl.text.trim());
        if (resp.statusCode == 200) {
          final data = json.decode(resp.body) as Map<String, dynamic>;
          _aiMeta = data;
          final rawResults = (data['results'] as List?) ?? [];
          _products = widget.fixedSellerType != null
              ? rawResults.where((p) => p['seller_type'] == widget.fixedSellerType).toList()
              : rawResults;
        } else {
          _error = ApiService.extractError(resp);
        }
      } else {
        _aiMeta = null;
        final q = <String, String>{'sort': _sort};
        if (_queryCtrl.text.trim().isNotEmpty) q['q'] = _queryCtrl.text.trim();
        if (_categoryId != null) q['category'] = '$_categoryId';
        if (_brandId != null) q['brand'] = '$_brandId';
        if (_makeId != null) q['make'] = '$_makeId';
        final effectiveSellerType = widget.fixedSellerType ?? _sellerType;
        if (effectiveSellerType != null) q['seller_type'] = effectiveSellerType;
        if (_inStockOnly) q['in_stock'] = 'true';
        if (_maxPrice.isNotEmpty) q['max_price'] = _maxPrice;

        final resp = await ApiService.getProducts(query: q);
        if (resp.statusCode == 200) {
          final decoded = json.decode(resp.body);
          _products = decoded is Map ? ((decoded['results'] as List?) ?? []) : (decoded as List);
        } else {
          _error = ApiService.extractError(resp);
        }
      }
    } catch (_) {
      _error = 'Search failed. Please check connection.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openCompatibilityDialog() {
    final makeCtrl = TextEditingController(text: 'Honda');
    final modelCtrl = TextEditingController(text: 'City');
    final yearCtrl = TextEditingController(text: '2018');
    final partCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Text('Vehicle Compatibility Assistant', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                SizedBox(width: 8),
                AIBadge(),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: TextField(controller: makeCtrl, decoration: const InputDecoration(labelText: 'Make (e.g. Honda)', border: OutlineInputBorder()))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: modelCtrl, decoration: const InputDecoration(labelText: 'Model (e.g. City)', border: OutlineInputBorder()))),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: TextField(controller: yearCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Year', border: OutlineInputBorder()))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: partCtrl, decoration: const InputDecoration(labelText: 'Part (optional)', border: OutlineInputBorder()))),
              ],
            ),
            const SizedBox(height: 14),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: PartzzoColors.aiPurple),
              onPressed: () async {
                Navigator.pop(ctx);
                setState(() => _loading = true);
                final resp = await ApiService.aiCompatibility(
                  makeCtrl.text.trim(),
                  modelCtrl.text.trim(),
                  year: int.tryParse(yearCtrl.text.trim()),
                  partQuery: partCtrl.text.trim(),
                );
                if (resp.statusCode == 200 && mounted) {
                  final data = json.decode(resp.body) as Map<String, dynamic>;
                  final verified = ((data['verified_matches'] as List?) ?? []).map((e) => e['product']).toList();
                  final inferred = ((data['inferred_recommendations'] as List?) ?? []).map((e) => e['product']).toList();
                  setState(() {
                    _aiMeta = {
                      'ai_mode': 'compatibility',
                      'disclaimer': data['disclaimer'],
                      'verified_count': verified.length,
                      'inferred_count': inferred.length,
                    };
                    _products = [...verified, ...inferred];
                    _loading = false;
                  });
                } else if (mounted) {
                  setState(() {
                    _error = ApiService.extractError(resp);
                    _loading = false;
                  });
                }
              },
              child: const Text('Check Compatible Parts'),
            ),
          ],
        ),
      ),
    );
  }

  void _openFilterSheet() {
    final maxPriceCtrl = TextEditingController(text: _maxPrice);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Filter & Sort', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  initialValue: _categoryId,
                  decoration: const InputDecoration(labelText: 'Category', border: OutlineInputBorder()),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('All Categories')),
                    ..._categories.map((c) => DropdownMenuItem(value: c['id'] as int, child: Text(c['name'].toString()))),
                  ],
                  onChanged: (v) => setModal(() => _categoryId = v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int?>(
                  initialValue: _brandId,
                  decoration: const InputDecoration(labelText: 'Brand', border: OutlineInputBorder()),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('All Brands')),
                    ..._brands.map((b) => DropdownMenuItem(value: b['id'] as int, child: Text(b['name'].toString()))),
                  ],
                  onChanged: (v) => setModal(() => _brandId = v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int?>(
                  initialValue: _makeId,
                  decoration: const InputDecoration(labelText: 'Vehicle Make', border: OutlineInputBorder()),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('All Makes')),
                    ..._makes.map((m) => DropdownMenuItem(value: m['id'] as int, child: Text(m['name'].toString()))),
                  ],
                  onChanged: (v) => setModal(() => _makeId = v),
                ),
                const SizedBox(height: 10),
                if (widget.fixedSellerType == null) ...[
                  DropdownButtonFormField<String?>(
                    initialValue: _sellerType,
                    decoration: const InputDecoration(labelText: 'Seller Type', border: OutlineInputBorder()),
                    items: const [
                      DropdownMenuItem(value: null, child: Text('All Sellers (Dealers & Workshops)')),
                      DropdownMenuItem(value: 'dealer', child: Text('Dealers Only')),
                      DropdownMenuItem(value: 'workshop', child: Text('Workshops Only')),
                    ],
                    onChanged: (v) => setModal(() => _sellerType = v),
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: maxPriceCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Max Price (₹)', border: OutlineInputBorder()),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _sort,
                        decoration: const InputDecoration(labelText: 'Sort By', border: OutlineInputBorder()),
                        items: const [
                          DropdownMenuItem(value: 'relevance', child: Text('Relevance')),
                          DropdownMenuItem(value: 'price_asc', child: Text('Price: Low-High')),
                          DropdownMenuItem(value: 'price_desc', child: Text('Price: High-Low')),
                          DropdownMenuItem(value: 'rating', child: Text('Top Rated')),
                          DropdownMenuItem(value: 'newest', child: Text('Newest')),
                        ],
                        onChanged: (v) => setModal(() => _sort = v ?? 'relevance'),
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  title: const Text('In-Stock Only'),
                  value: _inStockOnly,
                  onChanged: (v) => setModal(() => _inStockOnly = v),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          setState(() {
                            _categoryId = null;
                            _brandId = null;
                            _makeId = null;
                            _sellerType = null;
                            _inStockOnly = false;
                            _maxPrice = '';
                            _sort = 'relevance';
                          });
                          Navigator.pop(ctx);
                          _runSearch();
                        },
                        child: const Text('Reset'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: PartzzoColors.accent),
                        onPressed: () {
                          setState(() {
                            _aiMode = false;
                            _maxPrice = maxPriceCtrl.text.trim();
                          });
                          Navigator.pop(ctx);
                          _runSearch();
                        },
                        child: const Text('Apply'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _queryCtrl,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _runSearch(),
                  decoration: InputDecoration(
                    hintText: _aiMode ? 'Ask AI: "brake pads for 2018 Honda City under 3000"' : 'Search part name, SKU, brand, vehicle...',
                    prefixIcon: Icon(_aiMode ? Icons.auto_awesome : Icons.search, color: _aiMode ? PartzzoColors.aiPurple : null),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    isDense: true,
                    suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward), onPressed: _runSearch),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filledTonal(onPressed: _openFilterSheet, icon: const Icon(Icons.tune)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                FilterChip(
                  selected: _aiMode,
                  avatar: const Icon(Icons.auto_awesome, size: 16),
                  label: const Text('AI Natural Search'),
                  onSelected: (v) => setState(() => _aiMode = v),
                ),
                ActionChip(
                  avatar: const Icon(Icons.directions_car_outlined, size: 16),
                  label: const Text('AI Compatibility'),
                  onPressed: _openCompatibilityDialog,
                ),
              ],
            ),
          ),
        ),
        if (_aiMeta != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 6, 12, 4),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: PartzzoColors.aiPurple.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: PartzzoColors.aiPurple.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AIBadge(label: 'AI (${_aiMeta!['ai_mode'] ?? 'assistant'})'),
                    const Spacer(),
                    Text('${_products.length} verified listings', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  ],
                ),
                if (_aiMeta!['extracted_filters'] != null) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: (_aiMeta!['extracted_filters'] as Map<String, dynamic>)
                        .entries
                        .where((e) => e.value != null && e.value.toString().isNotEmpty)
                        .map((e) => Chip(
                              visualDensity: VisualDensity.compact,
                              label: Text('${e.key}: ${e.value}', style: const TextStyle(fontSize: 11)),
                            ))
                        .toList(),
                  ),
                ],
                if (_aiMeta!['disclaimer'] != null) ...[
                  const SizedBox(height: 4),
                  Text(_aiMeta!['disclaimer'].toString(), style: const TextStyle(fontSize: 11, color: Colors.black87)),
                ],
              ],
            ),
          ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? ErrorRetryView(message: _error!, onRetry: _runSearch)
                  : _products.isEmpty
                      ? const EmptyStateView(icon: Icons.search_off, title: 'No matching spare parts', subtitle: 'Try adjusting filters or using AI Natural Search.')
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            final cols = constraints.maxWidth >= 980
                                ? 3
                                : constraints.maxWidth >= 640
                                    ? 2
                                    : 1;
                            if (cols == 1) {
                              return ListView.separated(
                                padding: const EdgeInsets.all(12),
                                itemCount: _products.length,
                                separatorBuilder: (_, _) => const SizedBox(height: 8),
                                itemBuilder: (_, i) => _buildCard(_products[i] as Map<String, dynamic>),
                              );
                            }
                            return GridView.builder(
                              padding: const EdgeInsets.all(12),
                              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: cols,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 10,
                                mainAxisExtent: 164,
                              ),
                              itemCount: _products.length,
                              itemBuilder: (_, i) => _buildCard(_products[i] as Map<String, dynamic>),
                            );
                          },
                        ),
        ),
      ],
    );
  }

  Widget _buildCard(Map<String, dynamic> p) => ProductCard(
        product: p,
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductDetailScreen(productId: p['id'] as int))),
        onAddToCart: () async {
          final r = await ApiService.addToCart(p['id'] as int);
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(r.statusCode == 200 ? 'Added to cart' : ApiService.extractError(r))),
          );
        },
      );
}
