import 'dart:convert';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../widgets/common_widgets.dart';
import 'book_appointment_screen.dart';
import 'product_detail_screen.dart';
import 'seller_reviews_screen.dart';

class UserHomeTab extends StatefulWidget {
  final void Function(String? initialQuery, int? categoryId) onOpenSearch;
  const UserHomeTab({super.key, required this.onOpenSearch});

  @override
  State<UserHomeTab> createState() => _UserHomeTabState();
}

class _UserHomeTabState extends State<UserHomeTab> {
  Map<String, dynamic>? _feed;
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
      final resp = await ApiService.getHomeFeed();
      if (resp.statusCode == 200) {
        _feed = json.decode(resp.body) as Map<String, dynamic>;
      } else {
        _error = ApiService.extractError(resp);
      }
    } catch (_) {
      _error = 'Unable to load marketplace feed.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _quickAdd(int productId) async {
    final resp = await ApiService.addToCart(productId);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(resp.statusCode == 200 ? 'Added to cart' : ApiService.extractError(resp))),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorRetryView(message: _error!, onRetry: _load);

    final banners = (_feed?['banners'] as List?) ?? [];
    final announcements = (_feed?['announcements'] as List?) ?? [];
    final categories = (_feed?['featured_categories'] as List?) ?? [];
    final products = (_feed?['featured_products'] as List?) ?? [];
    final sellers = (_feed?['featured_sellers'] as List?) ?? [];

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // AI Search Shortcut Bar
          InkWell(
            onTap: () => widget.onOpenSearch(null, null),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Row(
                children: [
                  const Icon(Icons.search, color: Colors.grey),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Try "front brake pads for 2018 Honda City under ₹3,000"',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                    ),
                  ),
                  const AIBadge(label: 'AI Search'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Announcements
          ...announcements.map((a) => Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: PartzzoColors.accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: PartzzoColors.accent.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                const Icon(Icons.campaign_outlined, color: PartzzoColors.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(a['title']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      Text(a['message']?.toString() ?? '', style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
          )),

          // CMS Banners
          if (banners.isNotEmpty) ...[
            SizedBox(
              height: 148,
              child: PageView.builder(
                itemCount: banners.length,
                itemBuilder: (_, i) {
                  final b = banners[i] as Map<String, dynamic>;
                  return Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFF141416), Color(0xFF2D2D34)]),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(b['title']?.toString() ?? '', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        Text(b['subtitle']?.toString() ?? '', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(color: PartzzoColors.accent, borderRadius: BorderRadius.circular(8)),
                          child: const Text('Explore Parts', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 18),
          ],

          // Featured Categories
          if (categories.isNotEmpty) ...[
            const Text('Shop by Category', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: categories.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final c = categories[i] as Map<String, dynamic>;
                  return ActionChip(
                    avatar: const Icon(Icons.build_outlined, size: 16, color: PartzzoColors.accent),
                    label: Text(c['name']?.toString() ?? ''),
                    onPressed: () => widget.onOpenSearch(null, c['id'] as int?),
                  );
                },
              ),
            ),
            const SizedBox(height: 18),
          ],

          // Featured Products
          const Text('Featured Spare Parts', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          if (products.isEmpty)
            const EmptyStateView(icon: Icons.inventory_2_outlined, title: 'No featured parts yet')
          else
            ...products.map((p) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ProductCard(
                product: p as Map<String, dynamic>,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductDetailScreen(productId: p['id'] as int))),
                onAddToCart: () => _quickAdd(p['id'] as int),
              ),
            )),

          // Featured Sellers
          if (sellers.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text('Verified Dealers & Workshops', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            ...sellers.map((s) {
              final isWorkshop = s['seller_type'] == 'workshop';
              final isOpen = s['is_open'] == true;
              final openLabel = s['open_status_label']?.toString();
              return Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      ListTile(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => SellerReviewsScreen(sellerId: s['id'] as int, sellerName: s['business_name']?.toString()),
                          ),
                        ),
                        leading: CircleAvatar(
                          backgroundColor: PartzzoColors.accent.withValues(alpha: 0.15),
                          child: Icon(isWorkshop ? Icons.build : Icons.storefront, color: PartzzoColors.accent),
                        ),
                        title: Text(s['business_name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${(s['seller_type'] ?? '').toString().toUpperCase()} • ${s['city'] ?? ''} • Tap for reviews'),
                            if (isWorkshop && openLabel != null) ...[
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: (isOpen ? PartzzoColors.success : PartzzoColors.danger).withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      openLabel,
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isOpen ? PartzzoColors.success : PartzzoColors.danger),
                                    ),
                                  ),
                                  SizedBox(
                                    height: 28,
                                    child: FilledButton.tonalIcon(
                                      style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10)),
                                      icon: const Icon(Icons.calendar_month, size: 14),
                                      label: const Text('Book Slot', style: TextStyle(fontSize: 11)),
                                      onPressed: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => BookAppointmentScreen(workshopId: s['id'] as int, workshopName: s['business_name']?.toString()),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.star, size: 16, color: Colors.amber),
                            const SizedBox(width: 2),
                            Text('${s['rating_avg'] ?? 0}'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}
