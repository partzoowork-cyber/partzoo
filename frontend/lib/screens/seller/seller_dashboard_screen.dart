import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../services/api_service.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/company_policies_screen.dart';
import '../../widgets/responsive_layout.dart';
import '../auth/login_screen.dart';
import '../user/user_cart_tab.dart';
import '../user/user_orders_tab.dart';
import '../user/user_search_tab.dart';
import '../workshop/workshop_appointments_screen.dart';
import 'seller_own_reviews_screen.dart';

class SellerDashboardScreen extends StatefulWidget {
  final String sellerType; // 'dealer' or 'workshop'
  const SellerDashboardScreen({super.key, required this.sellerType});

  @override
  State<SellerDashboardScreen> createState() => _SellerDashboardScreenState();
}

class _SellerDashboardScreenState extends State<SellerDashboardScreen> {
  int _index = 0;
  Map<String, dynamic>? _dashboard;
  Map<String, dynamic>? _profile;
  List<dynamic> _products = [];
  List<dynamic> _orders = [];
  List<dynamic> _categories = [];
  List<dynamic> _brands = [];
  List<dynamic> _vehicleModels = [];
  bool _loading = true;
  String? _error;

  String get _roleLabel => widget.sellerType == 'workshop' ? 'Workshop' : 'Dealer';

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await Future.wait([
        ApiService.getSellerDashboard(),
        ApiService.getSellerProfile(),
        ApiService.getSellerProducts(),
        ApiService.getSellerOrders(),
        ApiService.getCategories(),
        ApiService.getBrands(),
        ApiService.getVehicleModels(),
      ]);
      if (res[0].statusCode == 200) _dashboard = json.decode(res[0].body) as Map<String, dynamic>;
      if (res[1].statusCode == 200) _profile = json.decode(res[1].body) as Map<String, dynamic>;
      if (res[2].statusCode == 200) {
        final d = json.decode(res[2].body);
        _products = d is Map ? ((d['results'] as List?) ?? []) : (d as List);
      }
      if (res[3].statusCode == 200) {
        final d = json.decode(res[3].body);
        _orders = d is Map ? ((d['results'] as List?) ?? []) : (d as List);
      }
      if (res[4].statusCode == 200) _categories = json.decode(res[4].body) as List;
      if (res[5].statusCode == 200) _brands = json.decode(res[5].body) as List;
      if (res[6].statusCode == 200) _vehicleModels = json.decode(res[6].body) as List;
    } catch (_) {
      _error = 'Failed to load $_roleLabel dashboard.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openProductForm({Map<String, dynamic>? existing}) {
    final nameCtrl = TextEditingController(text: existing?['name']?.toString() ?? '');
    final skuCtrl = TextEditingController(text: existing?['sku']?.toString() ?? '');
    final descCtrl = TextEditingController(text: existing?['description']?.toString() ?? '');
    final priceCtrl = TextEditingController(text: existing?['price']?.toString() ?? '');
    final discCtrl = TextEditingController(text: existing?['discount_percent']?.toString() ?? '0');
    final stockCtrl = TextEditingController(text: existing?['stock_quantity']?.toString() ?? '10');
    final deliveryDaysCtrl = TextEditingController(text: existing?['delivery_days']?.toString() ?? '3');
    int? categoryId = existing?['category'] as int? ?? (_categories.isNotEmpty ? _categories.first['id'] as int : null);
    int? brandId = existing?['brand'] as int? ?? (_brands.isNotEmpty ? _brands.first['id'] as int : null);
    int? selectedVehicleModelId;
    String condition = existing?['condition']?.toString() ?? 'oem';
    XFile? pickedImage;
    bool aiLoading = false;
    bool saving = false;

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
                Row(
                  children: [
                    Text(existing == null ? 'Add Spare-Part Listing' : 'Edit Listing', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: aiLoading
                          ? null
                          : () async {
                              if (nameCtrl.text.trim().isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a part name first for AI drafting.')));
                                return;
                              }
                              setModal(() => aiLoading = true);
                              final bName = _brands.firstWhere((b) => b['id'] == brandId, orElse: () => {'name': ''})['name'];
                              final vm = _vehicleModels.firstWhere((v) => v['id'] == selectedVehicleModelId, orElse: () => null);
                              final resp = await ApiService.aiDraftListing({
                                'part_name': nameCtrl.text.trim(),
                                'brand': bName ?? '',
                                'condition': condition,
                                'sku': skuCtrl.text.trim(),
                                'compatible_vehicles': vm != null ? '${vm['make_name']} ${vm['name']} (${vm['year_from']}-${vm['year_to']})' : '',
                              });
                              setModal(() => aiLoading = false);
                              if (resp.statusCode == 200) {
                                final d = json.decode(resp.body) as Map<String, dynamic>;
                                final draft = d['draft'] as Map<String, dynamic>?;
                                if (draft != null) {
                                  nameCtrl.text = draft['title']?.toString() ?? nameCtrl.text;
                                  descCtrl.text = draft['description']?.toString() ?? descCtrl.text;
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('AI draft inserted — please review and verify before publishing!')),
                                    );
                                  }
                                }
                              }
                            },
                      icon: aiLoading ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.auto_awesome, color: PartzzoColors.aiPurple),
                      label: const Text('AI Draft', style: TextStyle(color: PartzzoColors.aiPurple)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Product Name', border: OutlineInputBorder(), isDense: true)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: TextField(controller: skuCtrl, decoration: const InputDecoration(labelText: 'SKU', border: OutlineInputBorder(), isDense: true))),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: condition,
                        decoration: const InputDecoration(labelText: 'Condition', border: OutlineInputBorder(), isDense: true),
                        items: const [
                          DropdownMenuItem(value: 'oem', child: Text('OEM')),
                          DropdownMenuItem(value: 'new', child: Text('New')),
                          DropdownMenuItem(value: 'aftermarket', child: Text('Aftermarket')),
                          DropdownMenuItem(value: 'refurbished', child: Text('Refurbished')),
                        ],
                        onChanged: (v) => setModal(() => condition = v ?? 'oem'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int?>(
                        initialValue: categoryId,
                        decoration: const InputDecoration(labelText: 'Category', border: OutlineInputBorder(), isDense: true),
                        items: _categories.map((c) => DropdownMenuItem<int?>(value: c['id'] as int, child: Text(c['name'].toString(), overflow: TextOverflow.ellipsis))).toList(),
                        onChanged: (v) => setModal(() => categoryId = v),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<int?>(
                        initialValue: brandId,
                        decoration: const InputDecoration(labelText: 'Brand', border: OutlineInputBorder(), isDense: true),
                        items: _brands.map((b) => DropdownMenuItem<int?>(value: b['id'] as int, child: Text(b['name'].toString(), overflow: TextOverflow.ellipsis))).toList(),
                        onChanged: (v) => setModal(() => brandId = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int?>(
                  initialValue: selectedVehicleModelId,
                  decoration: const InputDecoration(labelText: 'Compatible Vehicle (Optional)', border: OutlineInputBorder(), isDense: true),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('Select Vehicle Model')),
                    ..._vehicleModels.map((v) => DropdownMenuItem<int?>(value: v['id'] as int, child: Text('${v['make_name']} ${v['name']} (${v['year_from']}-${v['year_to']})'))),
                  ],
                  onChanged: (v) => setModal(() => selectedVehicleModelId = v),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Price (₹)', border: OutlineInputBorder(), isDense: true))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: discCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Discount %', border: OutlineInputBorder(), isDense: true))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: stockCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Stock', border: OutlineInputBorder(), isDense: true))),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(controller: deliveryDaysCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Est. Delivery Days', border: OutlineInputBorder(), isDense: true)),
                const SizedBox(height: 8),
                TextField(controller: descCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Description', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final img = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1400, imageQuality: 85);
                    if (img != null) setModal(() => pickedImage = img);
                  },
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: Text(pickedImage == null ? 'Upload Product Image (Optional)' : 'Image: ${pickedImage!.name}'),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: PartzzoColors.accent),
                  onPressed: saving
                      ? null
                      : () async {
                          setModal(() => saving = true);
                          final payload = <String, dynamic>{
                            'name': nameCtrl.text.trim(),
                            'sku': skuCtrl.text.trim(),
                            'description': descCtrl.text.trim(),
                            'category': categoryId,
                            'brand': brandId,
                            'condition': condition,
                            'price': double.tryParse(priceCtrl.text.trim()) ?? 0,
                            'discount_percent': double.tryParse(discCtrl.text.trim()) ?? 0,
                            'stock_quantity': int.tryParse(stockCtrl.text.trim()) ?? 0,
                            'delivery_days': int.tryParse(deliveryDaysCtrl.text.trim()) ?? 3,
                            if (selectedVehicleModelId != null)
                              'compatibilities_input': [
                                {'vehicle_model': selectedVehicleModelId}
                              ],
                          };
                          final resp = existing == null
                              ? await ApiService.createSellerProduct(payload)
                              : await ApiService.updateSellerProduct(existing['id'] as int, payload);
                          if ((resp.statusCode == 201 || resp.statusCode == 200) && pickedImage != null) {
                            final saved = json.decode(resp.body) as Map<String, dynamic>;
                            await ApiService.uploadProductImage(saved['id'] as int, pickedImage!, isPrimary: true);
                          }
                          setModal(() => saving = false);
                          if (!ctx.mounted) return;
                          if (resp.statusCode == 201 || resp.statusCode == 200) {
                            Navigator.pop(ctx);
                            _loadAll();
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ApiService.extractError(resp)), backgroundColor: PartzzoColors.danger));
                          }
                        },
                  child: saving ? const CircularProgressIndicator(strokeWidth: 2, color: Colors.white) : const Text('Save Listing'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _advanceOrderStatus(Map<String, dynamic> so) {
    final current = so['status']?.toString() ?? '';
    final nextMap = {
      'confirmed': 'processing',
      'processing': 'shipped',
      'shipped': 'delivered',
    };
    final nextStatus = nextMap[current];
    if (nextStatus == null) return;

    final trackCtrl = TextEditingController(text: so['tracking_number']?.toString() ?? '');
    final carrierCtrl = TextEditingController(text: so['carrier']?.toString() ?? 'Delhivery');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Mark as ${nextStatus.toUpperCase()}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Sub-order: ${so['sub_order_number']}'),
            if (nextStatus == 'shipped') ...[
              const SizedBox(height: 10),
              TextField(controller: carrierCtrl, decoration: const InputDecoration(labelText: 'Carrier', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: trackCtrl, decoration: const InputDecoration(labelText: 'Tracking Number', border: OutlineInputBorder())),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final resp = await ApiService.updateSellerOrderStatus(so['id'] as int, {
                'status': nextStatus,
                'carrier': carrierCtrl.text.trim(),
                'tracking_number': trackCtrl.text.trim(),
              });
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(resp.statusCode == 200 ? 'Order updated to $nextStatus' : ApiService.extractError(resp))),
              );
              _loadAll();
            },
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
  }

  Widget _buildOverviewTab() {
    final m = (_dashboard?['metrics'] as Map<String, dynamic>?) ?? {};
    final lowStock = (_dashboard?['low_stock_alerts'] as List?) ?? [];

    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('${_profile?['business_name'] ?? _roleLabel} Dashboard', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: Responsive.kpiColumns(context),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: MediaQuery.sizeOf(context).width < 360 ? 1.35 : 1.65,
            children: [
              _kpi('Gross Sales', '₹${(m['gross_sales'] ?? 0).toStringAsFixed(0)}', Icons.currency_rupee, PartzzoColors.success),
              _kpi('Net Payout', '₹${(m['net_payout'] ?? 0).toStringAsFixed(0)}', Icons.account_balance_wallet, PartzzoColors.accent),
              _kpi('Pending Orders', '${m['pending_fulfillment'] ?? 0}', Icons.local_shipping_outlined, PartzzoColors.warning),
              _kpi('Active Listings', '${m['active_products'] ?? 0}/${m['total_products'] ?? 0}', Icons.inventory_2_outlined, Colors.blue),
            ],
          ),
          if (_isWorkshop) ...[
            const SizedBox(height: 14),
            Card(
              child: ListTile(
                leading: CircleAvatar(backgroundColor: PartzzoColors.accent.withValues(alpha: 0.14), child: const Icon(Icons.calendar_month, color: PartzzoColors.accent)),
                title: const Text('Workshop Appointments & Open/Closed', style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: const Text('Manage service slots, bay capacity & live open status'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WorkshopAppointmentsScreen())),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Card(
            child: ListTile(
              leading: const CircleAvatar(backgroundColor: Color(0xFFFFF3E0), child: Icon(Icons.star, color: Colors.amber)),
              title: Text('Customer Reviews (${_dashboard?['seller']?['rating_avg'] ?? 0} ★)', style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('${_dashboard?['seller']?['rating_count'] ?? 0} verified reviews • Tap to read & reply'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SellerOwnReviewsScreen(roleLabel: _roleLabel))),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Low Stock Alerts', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (lowStock.isEmpty)
            const Card(child: ListTile(leading: Icon(Icons.check_circle, color: PartzzoColors.success), title: Text('All listings have healthy stock!')))
          else
            ...lowStock.map((p) => Card(
              child: ListTile(
                leading: const Icon(Icons.warning_amber_rounded, color: PartzzoColors.warning),
                title: Text(p['name'].toString()),
                subtitle: Text('SKU: ${p['sku']} • Stock: ${p['stock_quantity']} (Threshold: ${p['low_stock_threshold']})'),
                trailing: TextButton(
                  onPressed: () async {
                    await ApiService.quickUpdateStock(p['id'] as int, {'stock_quantity': (p['stock_quantity'] as int) + 10});
                    _loadAll();
                  },
                  child: const Text('+10 Stock'),
                ),
              ),
            )),
        ],
      ),
    );
  }

  Widget _buildListingsTab() {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: PartzzoColors.accent,
        onPressed: () => _openProductForm(),
        icon: const Icon(Icons.add),
        label: const Text('Add Part'),
      ),
      body: _products.isEmpty
          ? const EmptyStateView(icon: Icons.inventory_2_outlined, title: 'No spare-part listings yet', subtitle: 'Tap "Add Part" to publish your first listing.')
          : RefreshIndicator(
              onRefresh: _loadAll,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 80),
                itemCount: _products.length,
                itemBuilder: (_, i) {
                  final p = _products[i] as Map<String, dynamic>;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      title: Text(p['name'].toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('SKU: ${p['sku']} • ₹${p['effective_price']} • Stock: ${p['stock_quantity']} • ${p['is_active'] == true ? "Active" : "Paused"}'),
                      trailing: PopupMenuButton<String>(
                        onSelected: (v) async {
                          if (v == 'edit') {
                            _openProductForm(existing: p);
                          } else if (v == 'toggle') {
                            await ApiService.quickUpdateStock(p['id'] as int, {'is_active': !(p['is_active'] == true)});
                            _loadAll();
                          } else if (v == 'delete') {
                            await ApiService.deleteSellerProduct(p['id'] as int);
                            _loadAll();
                          }
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(value: 'edit', child: Text('Edit Listing')),
                          PopupMenuItem(value: 'toggle', child: Text(p['is_active'] == true ? 'Pause Listing' : 'Resume Listing')),
                          const PopupMenuItem(value: 'delete', child: Text('Delete', style: TextStyle(color: PartzzoColors.danger))),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }

  Widget _buildOrdersTab() {
    if (_orders.isEmpty) {
      return const EmptyStateView(icon: Icons.receipt_long_outlined, title: 'No orders yet', subtitle: 'Orders for your spare parts will appear here.');
    }
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView.builder(
        padding: const EdgeInsets.all(14),
        itemCount: _orders.length,
        itemBuilder: (_, i) {
          final so = _orders[i] as Map<String, dynamic>;
          final st = so['status']?.toString() ?? '';
          final addr = (so['shipping_address'] as Map<String, dynamic>?) ?? {};
          final items = (so['items'] as List?) ?? [];
          final canAdvance = st == 'confirmed' || st == 'processing' || st == 'shipped';

          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(so['sub_order_number'].toString(), style: const TextStyle(fontWeight: FontWeight.bold))),
                      StatusChip(status: st),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text('Customer: ${so['customer_name']} (${so['customer_phone']})'),
                  Text('Deliver to: ${addr['line1'] ?? ''}, ${addr['city'] ?? ''}, ${addr['state'] ?? ''} ${addr['postal_code'] ?? ''}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  const Divider(),
                  ...items.map((it) => Text('• ${it['product_name_snapshot']} × ${it['quantity']} (₹${it['line_total']})')),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('Payout: ₹${so['seller_payout']}', style: const TextStyle(fontWeight: FontWeight.bold, color: PartzzoColors.success)),
                      if (canAdvance)
                        FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: PartzzoColors.accent),
                          onPressed: () => _advanceOrderStatus(so),
                          child: Text(st == 'confirmed' ? 'Start Processing' : st == 'processing' ? 'Mark Shipped' : 'Mark Delivered'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildProfileTab() {
    final nameCtrl = TextEditingController(text: _profile?['business_name']?.toString() ?? '');
    final descCtrl = TextEditingController(text: _profile?['description']?.toString() ?? '');
    final cityCtrl = TextEditingController(text: _profile?['city']?.toString() ?? '');
    final deliveryCtrl = TextEditingController(text: _profile?['delivery_info']?.toString() ?? '');

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Text('$_roleLabel Business Profile', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const Spacer(),
            StatusChip(status: _profile?['verification_status']?.toString() ?? 'pending'),
          ],
        ),
        const SizedBox(height: 14),
        TextField(controller: nameCtrl, decoration: InputDecoration(labelText: '$_roleLabel Name', border: const OutlineInputBorder())),
        const SizedBox(height: 10),
        TextField(controller: descCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'About / Description', border: OutlineInputBorder())),
        const SizedBox(height: 10),
        TextField(controller: cityCtrl, decoration: const InputDecoration(labelText: 'City', border: OutlineInputBorder())),
        const SizedBox(height: 10),
        TextField(controller: deliveryCtrl, decoration: const InputDecoration(labelText: 'Delivery Information', border: OutlineInputBorder())),
        const SizedBox(height: 14),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: PartzzoColors.accent),
          onPressed: () async {
            final resp = await ApiService.updateSellerProfile({
              'business_name': nameCtrl.text.trim(),
              'description': descCtrl.text.trim(),
              'city': cityCtrl.text.trim(),
              'delivery_info': deliveryCtrl.text.trim(),
            });
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(resp.statusCode == 200 ? 'Profile saved' : ApiService.extractError(resp))),
            );
            _loadAll();
          },
          child: const Text('Save Business Profile'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () async {
            final file = await ImagePicker().pickImage(source: ImageSource.gallery);
            if (file == null) return;
            final resp = await ApiService.uploadSellerDocument(file, 'business_license', 'KYC Document');
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(resp.statusCode == 201 ? 'Verification document uploaded.' : ApiService.extractError(resp))),
            );
          },
          icon: const Icon(Icons.upload_file),
          label: const Text('Upload KYC / Verification Document'),
        ),
        const Divider(height: 28),
        const Text('Company Policies, Terms & Platform Details', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.description_outlined, color: PartzzoColors.accent),
                title: const Text('Terms & Conditions'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CompanyPoliciesScreen(initialSlug: 'terms'))),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.privacy_tip_outlined, color: PartzzoColors.accent),
                title: const Text('Privacy Policy'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CompanyPoliciesScreen(initialSlug: 'privacy'))),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.handshake_outlined, color: PartzzoColors.accent),
                title: const Text('Dealer & Workshop Partner Policy'),
                subtitle: const Text('Commission, fulfillment, and platform details'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CompanyPoliciesScreen(initialSlug: 'seller-policy'))),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.business_outlined, color: PartzzoColors.accent),
                title: const Text('Company Details, FAQs & Support'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CompanyPoliciesScreen())),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: () async {
            await ApiService.logout();
            if (!mounted) return;
            Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
          },
          icon: const Icon(Icons.logout, color: PartzzoColors.danger),
          label: const Text('Sign Out', style: TextStyle(color: PartzzoColors.danger)),
        ),
      ],
    );
  }

  Widget _kpi(String title, String val, IconData icon, Color color) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(height: 6),
              Text(val, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              Text(title, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
            ],
          ),
        ),
      );

  bool get _isWorkshop => widget.sellerType == 'workshop';

  Future<void> _logout() async {
    await ApiService.logout();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }

  void _openWorkshopCart() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          appBar: AppBar(title: const Text('Workshop Cart (Dealer Parts)')),
          body: UserCartTab(
            onOrderPlaced: () {
              Navigator.pop(ctx);
              _openWorkshopPurchases();
            },
          ),
        ),
      ),
    );
  }

  void _openWorkshopPurchases() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('My Purchases from Dealers')),
          body: const UserOrdersTab(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tabs = <Widget>[
      _buildOverviewTab(),
      _buildListingsTab(),
      _buildOrdersTab(),
      if (_isWorkshop) const UserSearchTab(fixedSellerType: 'dealer'),
      _buildProfileTab(),
    ];
    final items = <NavItem>[
      const NavItem(icon: Icons.dashboard_outlined, selectedIcon: Icons.dashboard, label: 'Overview'),
      const NavItem(icon: Icons.inventory_2_outlined, selectedIcon: Icons.inventory_2, label: 'Listings'),
      const NavItem(icon: Icons.receipt_long_outlined, selectedIcon: Icons.receipt_long, label: 'Orders'),
      if (_isWorkshop) const NavItem(icon: Icons.shopping_bag_outlined, selectedIcon: Icons.shopping_bag, label: 'Buy Parts'),
      NavItem(icon: _isWorkshop ? Icons.build_outlined : Icons.storefront_outlined, label: _roleLabel),
    ];

    return ResponsiveShell(
      title: 'Partzzo $_roleLabel',
      actions: [
        if (_isWorkshop) ...[
          IconButton(
            icon: const Icon(Icons.calendar_month_outlined),
            tooltip: 'Appointments & Slots',
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WorkshopAppointmentsScreen())),
          ),
          IconButton(
            icon: const Icon(Icons.shopping_cart_outlined),
            tooltip: 'Cart',
            onPressed: _openWorkshopCart,
          ),
          IconButton(
            icon: const Icon(Icons.local_mall_outlined),
            tooltip: 'My Purchases',
            onPressed: _openWorkshopPurchases,
          ),
        ],
        IconButton(
          icon: const Icon(Icons.reviews_outlined),
          tooltip: 'Customer Reviews',
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SellerOwnReviewsScreen(roleLabel: _roleLabel))),
        ),
        IconButton(
          icon: const Icon(Icons.policy_outlined),
          tooltip: 'Company Policies & Terms',
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CompanyPoliciesScreen())),
        ),
        IconButton(
          icon: const Icon(Icons.logout),
          tooltip: 'Logout',
          onPressed: _logout,
        ),
      ],
      selectedIndex: _index,
      onDestinationSelected: (i) => setState(() => _index = i),
      items: items,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? ErrorRetryView(message: _error!, onRetry: _loadAll)
              : tabs[_index],
    );
  }
}
