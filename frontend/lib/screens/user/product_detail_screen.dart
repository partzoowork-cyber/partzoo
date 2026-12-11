import 'dart:convert';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/responsive_layout.dart';
import 'seller_reviews_screen.dart';

class ProductDetailScreen extends StatefulWidget {
  final int productId;
  const ProductDetailScreen({super.key, required this.productId});

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  Map<String, dynamic>? _product;
  List<dynamic> _alternatives = [];
  List<dynamic> _aiSimilar = [];
  List<dynamic> _reviews = [];
  bool _loading = true;
  bool _wishlisted = false;
  int _qty = 1;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        ApiService.getProductDetail(widget.productId),
        ApiService.compareProduct(widget.productId),
        ApiService.aiSimilarProducts(widget.productId),
        ApiService.getProductReviews(widget.productId),
      ]);
      if (results[0].statusCode == 200) {
        _product = json.decode(results[0].body) as Map<String, dynamic>;
      } else {
        _error = ApiService.extractError(results[0]);
      }
      if (results[1].statusCode == 200) {
        final cmp = json.decode(results[1].body) as Map<String, dynamic>;
        _alternatives = (cmp['alternatives'] as List?) ?? [];
      }
      if (results[2].statusCode == 200) {
        final sim = json.decode(results[2].body) as Map<String, dynamic>;
        _aiSimilar = (sim['recommendations'] as List?) ?? [];
      }
      if (results[3].statusCode == 200) {
        final rev = json.decode(results[3].body);
        _reviews = rev is Map ? ((rev['results'] as List?) ?? []) : (rev as List);
      }
    } catch (_) {
      _error = 'Failed to load product details.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addToCart() async {
    final resp = await ApiService.addToCart(widget.productId, quantity: _qty);
    if (!mounted) return;
    if (resp.statusCode == 200) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Added to cart')));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ApiService.extractError(resp)), backgroundColor: PartzzoColors.danger));
    }
  }

  Future<void> _toggleWishlist() async {
    if (_wishlisted) {
      await ApiService.removeWishlist(widget.productId);
    } else {
      await ApiService.addWishlist(widget.productId);
    }
    if (mounted) setState(() => _wishlisted = !_wishlisted);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    }
    if (_error != null || _product == null) {
      return Scaffold(appBar: AppBar(), body: ErrorRetryView(message: _error ?? 'Not found', onRetry: _load));
    }

    final p = _product!;
    final images = (p['images'] as List?) ?? [];
    final compats = (p['compatibilities'] as List?) ?? [];
    final stock = int.tryParse(p['stock_quantity']?.toString() ?? '0') ?? 0;
    final price = double.tryParse(p['price']?.toString() ?? '0') ?? 0;
    final effective = double.tryParse(p['effective_price']?.toString() ?? '0') ?? price;
    final discount = double.tryParse(p['discount_percent']?.toString() ?? '0') ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(p['name']?.toString() ?? 'Part Details', maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            icon: Icon(_wishlisted ? Icons.favorite : Icons.favorite_border, color: _wishlisted ? Colors.red : null),
            onPressed: _toggleWishlist,
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, -2))],
          ),
          child: Row(
            children: [
              if (stock > 0) ...[
                IconButton(onPressed: _qty > 1 ? () => setState(() => _qty--) : null, icon: const Icon(Icons.remove_circle_outline)),
                Text('$_qty', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                IconButton(onPressed: _qty < stock ? () => setState(() => _qty++) : null, icon: const Icon(Icons.add_circle_outline)),
              ],
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: PartzzoColors.accent, padding: const EdgeInsets.symmetric(vertical: 14)),
                  onPressed: stock > 0 ? _addToCart : null,
                  icon: const Icon(Icons.shopping_cart_outlined),
                  label: Text(stock > 0 ? 'Add to Cart • ₹${(effective * _qty).toStringAsFixed(0)}' : 'Out of Stock'),
                ),
              ),
            ],
          ),
        ),
      ),
      body: ResponsiveBody(
        maxWidth: 920,
        child: ListView(
          padding: EdgeInsets.all(Responsive.horizontalPadding(context)),
          children: [
          SizedBox(
            height: 220,
            child: images.isEmpty
                ? Container(
                    decoration: BoxDecoration(color: Colors.grey.shade200, borderRadius: BorderRadius.circular(14)),
                    child: const Center(child: Icon(Icons.build_circle_outlined, size: 72, color: Colors.grey)),
                  )
                : PageView.builder(
                    itemCount: images.length,
                    itemBuilder: (_, i) {
                      final url = images[i]['image']?.toString() ?? '';
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.network(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, size: 64)),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Chip(label: Text('${p['brand_name'] ?? ''}')),
              Chip(label: Text('${p['category_name'] ?? ''}')),
              Chip(label: Text((p['condition'] ?? 'oem').toString().toUpperCase())),
            ],
          ),
          const SizedBox(height: 8),
          Text(p['name']?.toString() ?? '', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          Text('SKU: ${p['sku'] ?? ''}', style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('₹${effective.toStringAsFixed(2)}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: PartzzoColors.accent)),
              if (discount > 0) ...[
                const SizedBox(width: 8),
                Text('₹${price.toStringAsFixed(2)}', style: const TextStyle(decoration: TextDecoration.lineThrough, color: Colors.grey)),
                const SizedBox(width: 6),
                Text('${discount.toStringAsFixed(0)}% OFF', style: const TextStyle(color: PartzzoColors.success, fontWeight: FontWeight.bold)),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              onTap: p['seller_id'] != null
                  ? () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => SellerReviewsScreen(sellerId: p['seller_id'] as int, sellerName: p['seller_name']?.toString()),
                        ),
                      )
                  : null,
              leading: Icon(p['seller_type'] == 'dealer' ? Icons.storefront : Icons.build, color: PartzzoColors.accent),
              title: Text('${p['seller_name']} (${(p['seller_type'] ?? '').toString().toUpperCase()})', style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('${p['delivery_info'] ?? 'Standard delivery'} • Est. ${p['delivery_days']} days • Tap to view seller reviews'),
              trailing: Text(stock > 0 ? '$stock left' : 'Out', style: TextStyle(color: stock > 0 ? PartzzoColors.success : PartzzoColors.danger, fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(height: 14),
          const Text('Description', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text(p['description']?.toString() ?? ''),
          const SizedBox(height: 16),
          const Text('Verified Vehicle Compatibility', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          if (compats.isEmpty)
            const Text('Universal or seller-specified compatibility. Contact seller to verify.', style: TextStyle(color: Colors.grey))
          else
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: compats.map((c) => Chip(
                avatar: const Icon(Icons.verified, size: 16, color: PartzzoColors.success),
                label: Text('${c['make_name']} ${c['model_name']} (${c['year_from']}-${c['year_to']})'),
              )).toList(),
            ),
          if (_alternatives.isNotEmpty) ...[
            const SizedBox(height: 20),
            const Text('Compare Sellers (Same / Compatible Part)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ..._alternatives.map((alt) => ProductCard(
              product: alt as Map<String, dynamic>,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductDetailScreen(productId: alt['id'] as int))),
            )),
          ],
          if (_aiSimilar.isNotEmpty) ...[
            const SizedBox(height: 20),
            const Row(
              children: [
                Text('Similar Parts', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                SizedBox(width: 8),
                AIBadge(label: 'AI Recommended'),
              ],
            ),
            const SizedBox(height: 8),
            ..._aiSimilar.take(4).map((sim) => ProductCard(
              product: sim as Map<String, dynamic>,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductDetailScreen(productId: sim['id'] as int))),
            )),
          ],
          const SizedBox(height: 20),
          Text('Customer Reviews (${_reviews.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (_reviews.isEmpty)
            const Text('No reviews yet. Purchase and receive this part to leave a verified review.', style: TextStyle(color: Colors.grey))
          else
            ..._reviews.map((r) => Card(
              child: ListTile(
                title: Row(
                  children: [
                    Text(r['user_name']?.toString() ?? 'Customer', style: const TextStyle(fontWeight: FontWeight.w600)),
                    const Spacer(),
                    const Icon(Icons.star, size: 16, color: Colors.amber),
                    Text(' ${r['rating']}/5'),
                  ],
                ),
                subtitle: Text('${r['title'] ?? ''}\n${r['comment'] ?? ''}'.trim()),
              ),
            )),
          const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
