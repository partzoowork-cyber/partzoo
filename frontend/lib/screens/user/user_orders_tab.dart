import 'dart:convert';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../widgets/common_widgets.dart';

class UserOrdersTab extends StatefulWidget {
  const UserOrdersTab({super.key});

  @override
  State<UserOrdersTab> createState() => _UserOrdersTabState();
}

class _UserOrdersTabState extends State<UserOrdersTab> {
  List<dynamic> _orders = [];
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
      final resp = await ApiService.getMyOrders();
      if (resp.statusCode == 200) {
        final decoded = json.decode(resp.body);
        _orders = decoded is Map ? ((decoded['results'] as List?) ?? []) : (decoded as List);
      } else {
        _error = ApiService.extractError(resp);
      }
    } catch (_) {
      _error = 'Failed to load orders.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _cancelOrder(int orderId) async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Order'),
        content: TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason (optional)', border: OutlineInputBorder())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep Order')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirm Cancel')),
        ],
      ),
    );
    if (ok != true) return;
    final resp = await ApiService.cancelOrder(orderId, reason: reasonCtrl.text.trim());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(resp.statusCode == 200 ? 'Order cancelled & stock restored.' : ApiService.extractError(resp))),
    );
    _load();
  }

  void _openSellerReviewDialog(int sellerId, String sellerName) {
    int rating = 5;
    final titleCtrl = TextEditingController();
    final commentCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: Text('Rate $sellerName'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  5,
                  (i) => IconButton(
                    icon: Icon(i < rating ? Icons.star : Icons.star_border, color: Colors.amber),
                    onPressed: () => setModal(() => rating = i + 1),
                  ),
                ),
              ),
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Headline', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: commentCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Review this Dealer/Workshop', border: OutlineInputBorder())),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final resp = await ApiService.submitSellerReview(sellerId, rating, titleCtrl.text.trim(), commentCtrl.text.trim());
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(resp.statusCode == 201 ? 'Seller review submitted!' : ApiService.extractError(resp))),
                );
              },
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
  }

  void _openReviewDialog(int productId, String productName) {
    int rating = 5;
    final titleCtrl = TextEditingController();
    final commentCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: Text('Review $productName'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (i) => IconButton(
                  icon: Icon(i < rating ? Icons.star : Icons.star_border, color: Colors.amber),
                  onPressed: () => setModal(() => rating = i + 1),
                )),
              ),
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Headline', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: commentCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Review', border: OutlineInputBorder())),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final resp = await ApiService.submitReview(productId, rating, titleCtrl.text.trim(), commentCtrl.text.trim());
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(resp.statusCode == 201 ? 'Review submitted!' : ApiService.extractError(resp))),
                );
              },
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorRetryView(message: _error!, onRetry: _load);
    if (_orders.isEmpty) {
      return const EmptyStateView(icon: Icons.receipt_long_outlined, title: 'No orders yet', subtitle: 'Your spare-parts orders will appear here.');
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(14),
        itemCount: _orders.length,
        itemBuilder: (_, i) {
          final o = _orders[i] as Map<String, dynamic>;
          final sellerOrders = (o['seller_orders'] as List?) ?? [];
          final status = o['overall_status']?.toString() ?? 'pending';
          final canCancel = status == 'confirmed' || status == 'pending_payment';

          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ExpansionTile(
              title: Row(
                children: [
                  Expanded(child: Text(o['order_number']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14))),
                  StatusChip(status: status),
                ],
              ),
              subtitle: Text('Total: ₹${o['grand_total']} • ${o['payment_method'].toString().toUpperCase()} (${o['payment_status']})'),
              childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              children: [
                ...sellerOrders.map((so) {
                  final items = (so['items'] as List?) ?? [];
                  final soStatus = so['status']?.toString() ?? '';
                  return Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.grey.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text('${so['seller_name']} (${so['sub_order_number']})', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                            StatusChip(status: soStatus),
                          ],
                        ),
                        if (soStatus == 'delivered' && so['seller_id'] != null)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              icon: const Icon(Icons.star_outline, size: 16),
                              label: Text('Rate ${(so['seller_type'] ?? 'Seller').toString()}', style: const TextStyle(fontSize: 12)),
                              onPressed: () => _openSellerReviewDialog(so['seller_id'] as int, so['seller_name'].toString()),
                            ),
                          ),
                        if ((so['tracking_number']?.toString() ?? '').isNotEmpty)
                          Text('Tracking: ${so['carrier']} • ${so['tracking_number']}', style: const TextStyle(fontSize: 12, color: Colors.blueGrey)),
                        const Divider(height: 12),
                        ...items.map((it) => Row(
                          children: [
                            Expanded(child: Text('${it['product_name_snapshot']} × ${it['quantity']}', style: const TextStyle(fontSize: 13))),
                            Text('₹${it['line_total']}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                            if (soStatus == 'delivered')
                              TextButton(
                                onPressed: () => _openReviewDialog(it['product'] as int, it['product_name_snapshot'].toString()),
                                child: const Text('Review', style: TextStyle(fontSize: 12)),
                              ),
                          ],
                        )),
                      ],
                    ),
                  );
                }),
                if (canCancel) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
                      onPressed: () => _cancelOrder(o['id'] as int),
                      icon: const Icon(Icons.cancel_outlined, color: PartzzoColors.danger, size: 18),
                      label: const Text('Cancel Order', style: TextStyle(color: PartzzoColors.danger)),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
