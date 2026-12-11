import 'dart:convert';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../widgets/common_widgets.dart';

class UserCartTab extends StatefulWidget {
  final VoidCallback onOrderPlaced;
  const UserCartTab({super.key, required this.onOrderPlaced});

  @override
  State<UserCartTab> createState() => _UserCartTabState();
}

class _UserCartTabState extends State<UserCartTab> {
  Map<String, dynamic>? _cart;
  List<dynamic> _addresses = [];
  final _couponCtrl = TextEditingController();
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
      final res = await Future.wait([
        ApiService.getCart(couponCode: _couponCtrl.text.trim()),
        ApiService.getAddresses(),
      ]);
      if (res[0].statusCode == 200) {
        _cart = json.decode(res[0].body) as Map<String, dynamic>;
      } else {
        _error = ApiService.extractError(res[0]);
      }
      if (res[1].statusCode == 200) {
        final dec = json.decode(res[1].body);
        _addresses = dec is Map ? ((dec['results'] as List?) ?? []) : (dec as List);
      }
    } catch (_) {
      _error = 'Failed to load cart.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _updateQty(int itemId, int qty) async {
    final resp = qty <= 0 ? await ApiService.removeCartItem(itemId) : await ApiService.updateCartItem(itemId, qty);
    if (resp.statusCode == 200) {
      setState(() => _cart = json.decode(resp.body) as Map<String, dynamic>);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ApiService.extractError(resp))));
    }
  }

  void _openCheckoutSheet() {
    final paymentMethods = (_cart?['enabled_payment_methods'] as List?)?.map((e) => e.toString()).toList() ?? ['cod', 'upi', 'card'];
    String selectedPayment = paymentMethods.first;
    int? selectedAddrId = _addresses.isNotEmpty ? _addresses.first['id'] as int : null;
    bool useNewAddress = selectedAddrId == null;
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final line1Ctrl = TextEditingController();
    final cityCtrl = TextEditingController();
    final stateCtrl = TextEditingController();
    final pinCtrl = TextEditingController();
    bool placing = false;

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
                const Text('Checkout', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                if (_addresses.isNotEmpty) ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Use a new delivery address'),
                    value: useNewAddress,
                    onChanged: (v) => setModal(() => useNewAddress = v),
                  ),
                  if (!useNewAddress)
                    DropdownButtonFormField<int>(
                      initialValue: selectedAddrId,
                      decoration: const InputDecoration(labelText: 'Saved Address', border: OutlineInputBorder()),
                      items: _addresses
                          .map((a) => DropdownMenuItem<int>(
                                value: a['id'] as int,
                                child: Text('${a['label']}: ${a['line1']}, ${a['city']}', overflow: TextOverflow.ellipsis),
                              ))
                          .toList(),
                      onChanged: (v) => setModal(() => selectedAddrId = v),
                    ),
                ],
                if (useNewAddress) ...[
                  TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Recipient Name', border: OutlineInputBorder())),
                  const SizedBox(height: 8),
                  TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Phone', border: OutlineInputBorder())),
                  const SizedBox(height: 8),
                  TextField(controller: line1Ctrl, decoration: const InputDecoration(labelText: 'Address Line 1', border: OutlineInputBorder())),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: cityCtrl, decoration: const InputDecoration(labelText: 'City', border: OutlineInputBorder()))),
                      const SizedBox(width: 8),
                      Expanded(child: TextField(controller: stateCtrl, decoration: const InputDecoration(labelText: 'State', border: OutlineInputBorder()))),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(controller: pinCtrl, decoration: const InputDecoration(labelText: 'Postal Code', border: OutlineInputBorder())),
                ],
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedPayment,
                  decoration: const InputDecoration(labelText: 'Payment Method', border: OutlineInputBorder()),
                  items: paymentMethods.map((m) => DropdownMenuItem(value: m, child: Text(m.toUpperCase()))).toList(),
                  onChanged: (v) => setModal(() => selectedPayment = v ?? paymentMethods.first),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: PartzzoColors.accent, padding: const EdgeInsets.symmetric(vertical: 14)),
                  onPressed: placing
                      ? null
                      : () async {
                          setModal(() => placing = true);
                          final payload = <String, dynamic>{
                            'payment_method': selectedPayment,
                            if (_couponCtrl.text.trim().isNotEmpty) 'coupon_code': _couponCtrl.text.trim(),
                          };
                          if (!useNewAddress && selectedAddrId != null) {
                            payload['address_id'] = selectedAddrId;
                          } else {
                            payload['new_address'] = {
                              'label': 'Delivery',
                              'recipient_name': nameCtrl.text.trim(),
                              'phone': phoneCtrl.text.trim(),
                              'line1': line1Ctrl.text.trim(),
                              'city': cityCtrl.text.trim(),
                              'state': stateCtrl.text.trim(),
                              'postal_code': pinCtrl.text.trim(),
                            };
                          }
                          final resp = await ApiService.checkout(payload);
                          setModal(() => placing = false);
                          if (!context.mounted) return;
                          if (resp.statusCode == 201) {
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Order placed successfully!')));
                            _couponCtrl.clear();
                            await _load();
                            widget.onOrderPlaced();
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(ApiService.extractError(resp)), backgroundColor: PartzzoColors.danger),
                            );
                          }
                        },
                  child: placing
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text('Place Order • ₹${(_cart?['grand_total'] ?? 0).toStringAsFixed(2)}'),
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
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorRetryView(message: _error!, onRetry: _load);

    final groups = (_cart?['seller_groups'] as List?) ?? [];
    if (groups.isEmpty) {
      return const EmptyStateView(
        icon: Icons.shopping_cart_outlined,
        title: 'Your cart is empty',
        subtitle: 'Search for spare parts and add items from Dealers or Workshops.',
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          ...groups.map((g) {
            final items = (g['items'] as List?) ?? [];
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(g['seller_type'] == 'dealer' ? Icons.storefront : Icons.build, size: 18, color: PartzzoColors.accent),
                        const SizedBox(width: 6),
                        Expanded(child: Text('${g['seller_name']} (${g['seller_type'].toString().toUpperCase()})', style: const TextStyle(fontWeight: FontWeight.bold))),
                        Text('Delivery: ₹${g['delivery_fee']}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                      ],
                    ),
                    const Divider(),
                    ...items.map((item) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(item['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                      subtitle: Text('₹${item['unit_price']} × ${item['quantity']} = ₹${item['line_total']}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(icon: const Icon(Icons.remove_circle_outline, size: 20), onPressed: () => _updateQty(item['cart_item_id'] as int, (item['quantity'] as int) - 1)),
                          Text('${item['quantity']}'),
                          IconButton(icon: const Icon(Icons.add_circle_outline, size: 20), onPressed: () => _updateQty(item['cart_item_id'] as int, (item['quantity'] as int) + 1)),
                        ],
                      ),
                    )),
                  ],
                ),
              ),
            );
          }),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _couponCtrl,
                  decoration: const InputDecoration(labelText: 'Coupon Code (e.g. SAVE10)', border: OutlineInputBorder(), isDense: true),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(onPressed: _load, child: const Text('Apply')),
            ],
          ),
          if (_cart?['coupon_error'] != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_cart!['coupon_error'].toString(), style: const TextStyle(color: PartzzoColors.danger, fontSize: 12)),
            ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  _row('Subtotal', '₹${(_cart!['subtotal'] as num).toStringAsFixed(2)}'),
                  if ((_cart!['discount_total'] as num) > 0)
                    _row('Discount (${_cart!['applied_coupon']})', '-₹${(_cart!['discount_total'] as num).toStringAsFixed(2)}', color: PartzzoColors.success),
                  _row('Delivery', '₹${(_cart!['delivery_total'] as num).toStringAsFixed(2)}'),
                  _row('Taxes', '₹${(_cart!['tax_total'] as num).toStringAsFixed(2)}'),
                  _row('Service Charge', '₹${(_cart!['service_charge'] as num).toStringAsFixed(2)}'),
                  const Divider(),
                  _row('Grand Total', '₹${(_cart!['grand_total'] as num).toStringAsFixed(2)}', bold: true),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 50,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: PartzzoColors.accent),
              onPressed: _openCheckoutSheet,
              child: const Text('Proceed to Checkout', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String k, String v, {bool bold = false, Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Text(k, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
            const Spacer(),
            Text(v, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.w500, color: color)),
          ],
        ),
      );
}
