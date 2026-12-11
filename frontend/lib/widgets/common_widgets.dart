import 'package:flutter/material.dart';

class PartzzoColors {
  static const Color accent = Color(0xFFFF914C);
  static const Color dark = Color(0xFF141416);
  static const Color success = Color(0xFF1E8E3E);
  static const Color warning = Color(0xFFF29900);
  static const Color danger = Color(0xFFD93025);
  static const Color aiPurple = Color(0xFF673AB7);
}

class AIBadge extends StatelessWidget {
  final String label;
  const AIBadge({super.key, this.label = 'AI Assisted'});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: PartzzoColors.aiPurple.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PartzzoColors.aiPurple.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.auto_awesome, size: 13, color: PartzzoColors.aiPurple),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: PartzzoColors.aiPurple,
            ),
          ),
        ],
      ),
    );
  }
}

class StatusChip extends StatelessWidget {
  final String status;
  const StatusChip({super.key, required this.status});

  Color _color() {
    switch (status.toLowerCase()) {
      case 'active':
      case 'approved':
      case 'delivered':
      case 'published':
      case 'paid':
      case 'resolved':
        return PartzzoColors.success;
      case 'pending':
      case 'pending_admin':
      case 'pending_otp':
      case 'pending_payment':
      case 'confirmed':
      case 'processing':
      case 'shipped':
      case 'scheduled':
        return PartzzoColors.warning;
      case 'rejected':
      case 'suspended':
      case 'cancelled':
      case 'deactivated':
      case 'refunded':
        return PartzzoColors.danger;
      default:
        return Colors.blueGrey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _color();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.withValues(alpha: 0.4)),
      ),
      child: Text(
        status.replaceAll('_', ' ').toUpperCase(),
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: c),
      ),
    );
  }
}

class EmptyStateView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? action;
  const EmptyStateView({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle = '',
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600), textAlign: TextAlign.center),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(subtitle, style: TextStyle(color: Colors.grey.shade600, fontSize: 13), textAlign: TextAlign.center),
            ],
            if (action != null) ...[
              const SizedBox(height: 16),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

class ErrorRetryView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const ErrorRetryView({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48, color: PartzzoColors.danger),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

class ProductCard extends StatelessWidget {
  final Map<String, dynamic> product;
  final VoidCallback onTap;
  final VoidCallback? onAddToCart;

  const ProductCard({super.key, required this.product, required this.onTap, this.onAddToCart});

  @override
  Widget build(BuildContext context) {
    final name = product['name']?.toString() ?? 'Spare Part';
    final sellerName = product['seller_name']?.toString() ?? '';
    final sellerType = (product['seller_type']?.toString() ?? '').toUpperCase();
    final price = double.tryParse(product['price']?.toString() ?? '0') ?? 0;
    final effective = double.tryParse(product['effective_price']?.toString() ?? '0') ?? price;
    final discount = double.tryParse(product['discount_percent']?.toString() ?? '0') ?? 0;
    final stock = int.tryParse(product['stock_quantity']?.toString() ?? '0') ?? 0;
    final rating = double.tryParse(product['rating_avg']?.toString() ?? '0') ?? 0;
    final ratingCount = int.tryParse(product['rating_count']?.toString() ?? '0') ?? 0;
    final imgUrl = product['primary_image']?.toString();
    final compats = (product['compatibilities'] as List?) ?? const [];

    final compact = MediaQuery.sizeOf(context).width < 360;
    final thumbSize = compact ? 66.0 : 82.0;

    return Card(
      elevation: 1.5,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(compact ? 9 : 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: thumbSize,
                height: thumbSize,
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(10),
                ),
                clipBehavior: Clip.antiAlias,
                child: imgUrl != null && imgUrl.isNotEmpty
                    ? Image.network(imgUrl, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.build_circle_outlined, size: 34, color: Colors.grey))
                    : const Icon(Icons.build_circle_outlined, size: 34, color: Colors.grey),
              ),
              SizedBox(width: compact ? 8 : 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, fontSize: compact ? 13 : 14)),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: sellerType == 'DEALER' ? Colors.blue.withValues(alpha: 0.12) : Colors.teal.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            sellerType.isEmpty ? 'SELLER' : sellerType,
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: sellerType == 'DEALER' ? Colors.blue.shade800 : Colors.teal.shade800),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(sellerName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    if (compats.isNotEmpty)
                      Text(
                        'Fits: ${compats.take(2).map((c) => "${c['make_name']} ${c['model_name']} (${c['year_from']}-${c['year_to']})").join(", ")}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                      ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('₹${effective.toStringAsFixed(0)}', style: TextStyle(fontSize: compact ? 14 : 16, fontWeight: FontWeight.bold, color: PartzzoColors.accent)),
                        if (discount > 0) ...[
                          Text('₹${price.toStringAsFixed(0)}', style: const TextStyle(fontSize: 11, decoration: TextDecoration.lineThrough, color: Colors.grey)),
                          Text('-${discount.toStringAsFixed(0)}%', style: const TextStyle(fontSize: 11, color: PartzzoColors.success, fontWeight: FontWeight.bold)),
                        ],
                        if (ratingCount > 0)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.star, size: 13, color: Colors.amber),
                              Text(' ${rating.toStringAsFixed(1)} ($ratingCount)', style: const TextStyle(fontSize: 11)),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          stock > 0 ? 'In Stock ($stock)' : 'Out of Stock',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: stock > 0 ? PartzzoColors.success : PartzzoColors.danger),
                        ),
                        if (onAddToCart != null && stock > 0)
                          SizedBox(
                            height: 28,
                            child: FilledButton.tonal(
                              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10)),
                              onPressed: onAddToCart,
                              child: const Text('Add', style: TextStyle(fontSize: 12)),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
