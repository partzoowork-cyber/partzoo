import 'dart:convert';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/responsive_layout.dart';
import 'product_detail_screen.dart';

class UserWishlistScreen extends StatefulWidget {
  const UserWishlistScreen({super.key});

  @override
  State<UserWishlistScreen> createState() => _UserWishlistScreenState();
}

class _UserWishlistScreenState extends State<UserWishlistScreen> {
  List<dynamic> _items = [];
  bool _loading = true;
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
      final resp = await ApiService.getWishlist();
      if (resp.statusCode == 200) {
        final decoded = json.decode(resp.body);
        _items = decoded is Map ? ((decoded['results'] as List?) ?? []) : (decoded as List);
      } else {
        _error = ApiService.extractError(resp);
      }
    } catch (_) {
      _error = 'Unable to load wishlist.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _remove(int productId) async {
    final resp = await ApiService.removeWishlist(productId);
    if (!mounted) return;
    if (resp.statusCode == 200 || resp.statusCode == 204) {
      setState(() {
        _items.removeWhere((e) => (e['product'] == productId) || (e['product_detail']?['id'] == productId));
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Removed from wishlist')));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ApiService.extractError(resp))));
    }
  }

  Future<void> _addToCart(int productId) async {
    final resp = await ApiService.addToCart(productId);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(resp.statusCode == 200 ? 'Added to cart' : ApiService.extractError(resp))),
    );
  }

  Widget _buildWishlistCard(Map<String, dynamic> p) {
    final productId = p['id'] as int;
    return Stack(
      children: [
        ProductCard(
          product: p,
          onTap: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => ProductDetailScreen(productId: productId)));
            _load();
          },
          onAddToCart: () => _addToCart(productId),
        ),
        Positioned(
          top: 6,
          right: 6,
          child: Material(
            color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.9),
            shape: const CircleBorder(),
            child: IconButton(
              icon: const Icon(Icons.favorite, color: Colors.red, size: 20),
              tooltip: 'Remove from Wishlist',
              visualDensity: VisualDensity.compact,
              onPressed: () => _remove(productId),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('My Wishlist${_items.isNotEmpty ? " (${_items.length})" : ""}'),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? ErrorRetryView(message: _error!, onRetry: _load)
                : _items.isEmpty
                    ? const EmptyStateView(
                        icon: Icons.favorite_border,
                        title: 'Your wishlist is empty',
                        subtitle: 'Tap the heart icon on any spare part to save it here.',
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ResponsiveBody(
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final cols = constraints.maxWidth >= 980
                                  ? 3
                                  : constraints.maxWidth >= 640
                                      ? 2
                                      : 1;
                              final products = _items
                                  .map((e) => e['product_detail'])
                                  .whereType<Map<String, dynamic>>()
                                  .toList();

                              if (cols == 1) {
                                return ListView.separated(
                                  padding: EdgeInsets.all(Responsive.horizontalPadding(context)),
                                  itemCount: products.length,
                                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                                  itemBuilder: (_, i) => _buildWishlistCard(products[i]),
                                );
                              }
                              return GridView.builder(
                                padding: EdgeInsets.all(Responsive.horizontalPadding(context)),
                                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: cols,
                                  crossAxisSpacing: 12,
                                  mainAxisSpacing: 12,
                                  mainAxisExtent: 164,
                                ),
                                itemCount: products.length,
                                itemBuilder: (_, i) => _buildWishlistCard(products[i]),
                              );
                            },
                          ),
                        ),
                      ),
      ),
    );
  }
}
