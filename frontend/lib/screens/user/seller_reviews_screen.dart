import 'dart:convert';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/responsive_layout.dart';
import 'book_appointment_screen.dart';

class SellerReviewsScreen extends StatefulWidget {
  final int sellerId;
  final String? sellerName;
  const SellerReviewsScreen({super.key, required this.sellerId, this.sellerName});

  @override
  State<SellerReviewsScreen> createState() => _SellerReviewsScreenState();
}

class _SellerReviewsScreenState extends State<SellerReviewsScreen> {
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
      final resp = await ApiService.getSellerPublicReviews(widget.sellerId);
      if (resp.statusCode == 200) {
        _data = json.decode(resp.body) as Map<String, dynamic>;
      } else {
        _error = ApiService.extractError(resp);
      }
    } catch (_) {
      _error = 'Unable to load seller reviews.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openWriteReviewDialog() {
    int rating = 5;
    final titleCtrl = TextEditingController();
    final commentCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: Text('Rate ${_data?['seller']?['business_name'] ?? widget.sellerName ?? 'Seller'}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    5,
                    (i) => IconButton(
                      icon: Icon(i < rating ? Icons.star : Icons.star_border, color: Colors.amber, size: 30),
                      onPressed: () => setModal(() => rating = i + 1),
                    ),
                  ),
                ),
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Headline', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: commentCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Share your experience', border: OutlineInputBorder())),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: PartzzoColors.accent),
              onPressed: () async {
                final resp = await ApiService.submitSellerReview(widget.sellerId, rating, titleCtrl.text.trim(), commentCtrl.text.trim());
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(resp.statusCode == 201 ? 'Review submitted! Thank you.' : ApiService.extractError(resp))),
                );
                if (resp.statusCode == 201) _load();
              },
              child: const Text('Submit Review'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReviewTile(Map<String, dynamic> r, {String? productTag}) {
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
                Expanded(
                  child: Text(r['user_name']?.toString() ?? 'Verified Buyer', style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
                const Icon(Icons.star, size: 16, color: Colors.amber),
                Text(' ${r['rating']}/5', style: const TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
            if (productTag != null) ...[
              const SizedBox(height: 2),
              Text('Product: $productTag', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
            ],
            if ((r['title']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(r['title'].toString(), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
            ],
            if ((r['comment']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(r['comment'].toString(), style: const TextStyle(fontSize: 13)),
            ],
            if (reply.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: PartzzoColors.accent.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: PartzzoColors.accent.withValues(alpha: 0.25)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Seller Response', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: PartzzoColors.accent)),
                    const SizedBox(height: 2),
                    Text(reply, style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final seller = (_data?['seller'] as Map<String, dynamic>?) ?? {};
    final breakdown = (_data?['rating_breakdown'] as Map<String, dynamic>?) ?? {};
    final sellerReviews = (_data?['seller_reviews'] as List?) ?? [];
    final productReviews = (_data?['product_reviews'] as List?) ?? [];
    final canReview = _data?['can_review'] == true;
    final avg = double.tryParse(seller['rating_avg']?.toString() ?? '0') ?? 0;
    final total = int.tryParse(seller['rating_count']?.toString() ?? '0') ?? 0;

    return Scaffold(
      appBar: AppBar(title: Text(seller['business_name']?.toString() ?? widget.sellerName ?? 'Seller Reviews')),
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
                          // Seller Header & Rating Breakdown
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      CircleAvatar(
                                        backgroundColor: PartzzoColors.accent.withValues(alpha: 0.15),
                                        child: Icon(seller['seller_type'] == 'dealer' ? Icons.storefront : Icons.build, color: PartzzoColors.accent),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(seller['business_name']?.toString() ?? '', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                                            Text('${(seller['seller_type'] ?? '').toString().toUpperCase()} • ${seller['city'] ?? ''}', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                                          ],
                                        ),
                                      ),
                                      const Icon(Icons.verified, color: PartzzoColors.success),
                                    ],
                                  ),
                                  const Divider(height: 22),
                                  Row(
                                    children: [
                                      Column(
                                        children: [
                                          Text(avg.toStringAsFixed(1), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.bold)),
                                          const Row(children: [Icon(Icons.star, size: 16, color: Colors.amber), Text(' Rating', style: TextStyle(fontSize: 12))]),
                                          Text('$total reviews', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                                        ],
                                      ),
                                      const SizedBox(width: 20),
                                      Expanded(
                                        child: Column(
                                          children: [5, 4, 3, 2, 1].map((star) {
                                            final count = int.tryParse(breakdown['$star']?.toString() ?? '0') ?? 0;
                                            final frac = total > 0 ? count / total : 0.0;
                                            return Padding(
                                              padding: const EdgeInsets.symmetric(vertical: 2),
                                              child: Row(
                                                children: [
                                                  Text('$star★', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                                                  const SizedBox(width: 6),
                                                  Expanded(
                                                    child: ClipRRect(
                                                      borderRadius: BorderRadius.circular(4),
                                                      child: LinearProgressIndicator(
                                                        value: frac,
                                                        minHeight: 6,
                                                        backgroundColor: Colors.grey.shade200,
                                                        valueColor: const AlwaysStoppedAnimation<Color>(Colors.amber),
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  SizedBox(width: 22, child: Text('$count', textAlign: TextAlign.right, style: const TextStyle(fontSize: 11))),
                                                ],
                                              ),
                                            );
                                          }).toList(),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (seller['seller_type'] == 'workshop') ...[
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: (seller['is_open'] == true ? PartzzoColors.success : PartzzoColors.danger).withValues(alpha: 0.12),
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            seller['open_status_label']?.toString() ?? (seller['is_open'] == true ? 'Open Now' : 'Closed'),
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: seller['is_open'] == true ? PartzzoColors.success : PartzzoColors.danger,
                                            ),
                                          ),
                                        ),
                                        const Spacer(),
                                        FilledButton.icon(
                                          style: FilledButton.styleFrom(backgroundColor: PartzzoColors.accent),
                                          icon: const Icon(Icons.calendar_month, size: 18),
                                          label: const Text('Book Appointment'),
                                          onPressed: () => Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) => BookAppointmentScreen(
                                                workshopId: widget.sellerId,
                                                workshopName: seller['business_name']?.toString() ?? widget.sellerName,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                  if (canReview) ...[
                                    const SizedBox(height: 14),
                                    SizedBox(
                                      width: double.infinity,
                                      child: FilledButton.icon(
                                        style: FilledButton.styleFrom(backgroundColor: PartzzoColors.accent),
                                        onPressed: _openWriteReviewDialog,
                                        icon: const Icon(Icons.rate_review_outlined),
                                        label: const Text('Write a Verified Review'),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text('Store & Service Reviews (${sellerReviews.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          if (sellerReviews.isEmpty)
                            const Text('No direct store reviews yet.', style: TextStyle(color: Colors.grey))
                          else
                            ...sellerReviews.map((r) => _buildReviewTile(r as Map<String, dynamic>)),
                          const SizedBox(height: 16),
                          Text('Product Reviews (${productReviews.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          if (productReviews.isEmpty)
                            const Text('No product reviews yet.', style: TextStyle(color: Colors.grey))
                          else
                            ...productReviews.map((r) => _buildReviewTile(r as Map<String, dynamic>, productTag: r['product_name']?.toString())),
                        ],
                      ),
                    ),
                  ),
      ),
    );
  }
}
