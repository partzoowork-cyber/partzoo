import 'dart:convert';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/responsive_layout.dart';

class SellerOwnReviewsScreen extends StatefulWidget {
  final String roleLabel;
  const SellerOwnReviewsScreen({super.key, required this.roleLabel});

  @override
  State<SellerOwnReviewsScreen> createState() => _SellerOwnReviewsScreenState();
}

class _SellerOwnReviewsScreenState extends State<SellerOwnReviewsScreen> {
  Map<String, dynamic>? _data;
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
      final resp = await ApiService.getSellerOwnReviews();
      if (resp.statusCode == 200) {
        _data = json.decode(resp.body) as Map<String, dynamic>;
      } else {
        _error = ApiService.extractError(resp);
      }
    } catch (_) {
      _error = 'Failed to load reviews.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openReplyDialog(String reviewType, int reviewId, String existingReply) {
    final ctrl = TextEditingController(text: existingReply);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reply to Customer Review'),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Your response', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: PartzzoColors.accent),
            onPressed: () async {
              if (ctrl.text.trim().isEmpty) return;
              final resp = await ApiService.replyToReview(reviewType, reviewId, ctrl.text.trim());
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(resp.statusCode == 200 ? 'Reply posted!' : ApiService.extractError(resp))),
              );
              if (resp.statusCode == 200) _load();
            },
            child: const Text('Post Reply'),
          ),
        ],
      ),
    );
  }

  Widget _reviewCard(Map<String, dynamic> r, String type, {String? productTag}) {
    final reply = r['seller_reply']?.toString() ?? '';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(r['user_name']?.toString() ?? 'Customer', style: const TextStyle(fontWeight: FontWeight.bold))),
                const Icon(Icons.star, size: 16, color: Colors.amber),
                Text(' ${r['rating']}/5', style: const TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
            if (productTag != null)
              Text('Product: $productTag', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
            if ((r['title']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(r['title'].toString(), style: const TextStyle(fontWeight: FontWeight.w600)),
            ],
            if ((r['comment']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(r['comment'].toString()),
            ],
            if (reply.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: PartzzoColors.accent.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('Your Reply: $reply', style: const TextStyle(fontSize: 12)),
              ),
            ],
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                icon: const Icon(Icons.reply, size: 16),
                label: Text(reply.isEmpty ? 'Reply' : 'Edit Reply'),
                onPressed: () => _openReplyDialog(type, r['id'] as int, reply),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sellerReviews = (_data?['seller_reviews'] as List?) ?? [];
    final productReviews = (_data?['product_reviews'] as List?) ?? [];
    final avg = double.tryParse(_data?['rating_avg']?.toString() ?? '0') ?? 0;
    final count = int.tryParse(_data?['rating_count']?.toString() ?? '0') ?? 0;

    return Scaffold(
      appBar: AppBar(title: Text('${widget.roleLabel} Reviews')),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? ErrorRetryView(message: _error!, onRetry: _load)
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ResponsiveBody(
                      maxWidth: 860,
                      child: ListView(
                        padding: EdgeInsets.all(Responsive.horizontalPadding(context)),
                        children: [
                          Card(
                            child: ListTile(
                              leading: const CircleAvatar(
                                backgroundColor: Color(0xFFFFF3E0),
                                child: Icon(Icons.star, color: Colors.amber),
                              ),
                              title: Text('Overall Rating: ${avg.toStringAsFixed(1)} / 5.0', style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Text('Based on $count verified customer reviews'),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text('Direct ${widget.roleLabel} Reviews (${sellerReviews.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          if (sellerReviews.isEmpty)
                            const Text('No direct store reviews yet.', style: TextStyle(color: Colors.grey))
                          else
                            ...sellerReviews.map((r) => _reviewCard(r as Map<String, dynamic>, 'seller')),
                          const SizedBox(height: 16),
                          Text('Product Reviews (${productReviews.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          if (productReviews.isEmpty)
                            const Text('No product reviews yet.', style: TextStyle(color: Colors.grey))
                          else
                            ...productReviews.map((r) => _reviewCard(r as Map<String, dynamic>, 'product', productTag: r['product_name']?.toString())),
                        ],
                      ),
                    ),
                  ),
      ),
    );
  }
}
