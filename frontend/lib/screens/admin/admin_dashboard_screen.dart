import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../services/api_service.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/responsive_layout.dart';
import '../auth/login_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  int _section = 0;
  bool _loading = true;
  String? _error;

  Map<String, dynamic>? _stats;
  Map<String, dynamic>? _aiInsights;
  List<dynamic> _users = [];
  List<dynamic> _sellers = [];
  List<dynamic> _products = [];
  List<dynamic> _orders = [];
  List<dynamic> _banners = [];
  List<dynamic> _pages = [];
  List<dynamic> _faqs = [];
  List<dynamic> _coupons = [];
  List<dynamic> _auditLogs = [];
  Map<String, dynamic>? _settings;

  String _userRoleFilter = 'all';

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
        ApiService.getAdminDashboard(),
        ApiService.aiAdminInsights(),
        ApiService.getUsers(role: _userRoleFilter),
        ApiService.getAdminSellers(),
        ApiService.getAdminProducts(),
        ApiService.getAdminOrders(),
        ApiService.getAdminBanners(),
        ApiService.getAdminPages(),
        ApiService.getAdminFaqs(),
        ApiService.getAdminCoupons(),
        ApiService.getAdminSettings(),
        ApiService.getAdminAuditLogs(),
      ]);
      if (res[0].statusCode == 200) _stats = json.decode(res[0].body) as Map<String, dynamic>;
      if (res[1].statusCode == 200) _aiInsights = json.decode(res[1].body) as Map<String, dynamic>;
      _users = _extractList(res[2]);
      _sellers = _extractList(res[3]);
      _products = _extractList(res[4]);
      _orders = _extractList(res[5]);
      _banners = _extractList(res[6]);
      _pages = _extractList(res[7]);
      _faqs = _extractList(res[8]);
      _coupons = _extractList(res[9]);
      if (res[10].statusCode == 200) _settings = json.decode(res[10].body) as Map<String, dynamic>;
      _auditLogs = _extractList(res[11]);
    } catch (_) {
      _error = 'Failed to load Admin console data.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<dynamic> _extractList(dynamic resp) {
    if (resp.statusCode != 200) return [];
    final d = json.decode(resp.body);
    return d is Map ? ((d['results'] as List?) ?? []) : (d as List);
  }

  Future<void> _exportCsv(String type) async {
    final resp = await ApiService.exportAdminReport(type);
    if (!mounted) return;
    if (resp.statusCode == 200) {
      final lines = resp.body.split('\n').where((l) => l.trim().isNotEmpty).length;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${type.toUpperCase()} Report Ready ($lines rows)'),
          content: SingleChildScrollView(
            child: SelectableText(resp.body.length > 2500 ? '${resp.body.substring(0, 2500)}...' : resp.body, style: const TextStyle(fontFamily: 'monospace', fontSize: 11)),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ApiService.extractError(resp))));
    }
  }

  Widget _buildOverview() {
    final u = (_stats?['users'] as Map<String, dynamic>?) ?? {};
    final c = (_stats?['catalog'] as Map<String, dynamic>?) ?? {};
    final o = (_stats?['orders'] as Map<String, dynamic>?) ?? {};

    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Platform Overview', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: Responsive.kpiColumns(context),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: MediaQuery.sizeOf(context).width < 360 ? 1.3 : 1.6,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            children: [
              _kpi('Users', '${u['total'] ?? 0}', 'Pending KYC: ${u['pending_verification'] ?? 0}', Colors.blue),
              _kpi('Products', '${c['published_products'] ?? 0}/${c['total_products'] ?? 0}', 'Low stock: ${c['low_stock_products'] ?? 0}', Colors.teal),
              _kpi('Gross Sales', '₹${(o['gross_sales'] ?? 0).toStringAsFixed(0)}', 'Orders: ${o['total_orders'] ?? 0}', PartzzoColors.success),
              _kpi('Commission', '₹${(o['platform_commission'] ?? 0).toStringAsFixed(0)}', 'Disputes: ${o['open_disputes'] ?? 0}', PartzzoColors.accent),
            ],
          ),
          const SizedBox(height: 16),
          if (_aiInsights != null)
            Card(
              color: PartzzoColors.aiPurple.withValues(alpha: 0.06),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: PartzzoColors.aiPurple.withValues(alpha: 0.3)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text('Platform Insights', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                        const SizedBox(width: 8),
                        AIBadge(label: 'AI (${_aiInsights!['ai_mode']})'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(_aiInsights!['summary']?.toString() ?? ''),
                    const SizedBox(height: 6),
                    Text(
                      'Verified figures: ${u['customers'] ?? 0} customers • ${u['dealers'] ?? 0} dealers • ${u['workshops'] ?? 0} workshops • ${o['total_orders'] ?? 0} orders',
                      style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),
          const Text('Export Reports (CSV)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: ['sales', 'orders', 'stock', 'sellers', 'accounts']
                .map((t) => ActionChip(
                      avatar: const Icon(Icons.download, size: 16),
                      label: Text(t.toUpperCase()),
                      onPressed: () => _exportCsv(t),
                    ))
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildUsersAndKyc() {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(tabs: [Tab(text: 'All Accounts'), Tab(text: 'Seller KYC Queue')]),
          Expanded(
            child: TabBarView(
              children: [
                // Tab 1: Users
                Column(
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: ['all', 'user', 'dealer', 'workshop', 'admin'].map((r) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(r.toUpperCase()),
                            selected: _userRoleFilter == r,
                            onSelected: (_) {
                              _userRoleFilter = r;
                              _loadAll();
                            },
                          ),
                        )).toList(),
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        itemCount: _users.length,
                        itemBuilder: (_, i) {
                          final u = _users[i] as Map<String, dynamic>;
                          return Card(
                            child: ListTile(
                              title: Text('${u['name']} (${u['role'].toString().toUpperCase()})', style: const TextStyle(fontWeight: FontWeight.w600)),
                              subtitle: Text('${u['email']} • ${u['business_name'] ?? ''}'),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  StatusChip(status: u['status'].toString()),
                                  PopupMenuButton<String>(
                                    onSelected: (act) async {
                                      if (act == 'delete') {
                                        await ApiService.deleteUser(u['id'] as int);
                                      } else {
                                        await ApiService.updateUserAction(u['id'] as int, act);
                                      }
                                      _loadAll();
                                    },
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(value: 'approve', child: Text('Approve / Verify')),
                                      PopupMenuItem(value: 'suspend', child: Text('Suspend')),
                                      PopupMenuItem(value: 'deactivate', child: Text('Deactivate')),
                                      PopupMenuItem(value: 'reject', child: Text('Reject')),
                                      PopupMenuItem(value: 'delete', child: Text('Delete', style: TextStyle(color: PartzzoColors.danger))),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
                // Tab 2: Seller KYC
                ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _sellers.length,
                  itemBuilder: (_, i) {
                    final s = _sellers[i] as Map<String, dynamic>;
                    final docs = (s['documents'] as List?) ?? [];
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(child: Text('${s['business_name']} (${s['seller_type'].toString().toUpperCase()})', style: const TextStyle(fontWeight: FontWeight.bold))),
                                StatusChip(status: s['verification_status'].toString()),
                              ],
                            ),
                            Text('${s['user_name']} • ${s['user_email']} • ${s['city'] ?? ''}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                            Text('GST/Tax: ${s['gst_or_tax_id'] ?? 'N/A'} • KYC Docs: ${docs.length}', style: const TextStyle(fontSize: 12)),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              children: [
                                FilledButton.tonal(
                                  onPressed: () async {
                                    await ApiService.adminVerifySeller(s['id'] as int, 'approve');
                                    _loadAll();
                                  },
                                  child: const Text('Verify & Approve'),
                                ),
                                OutlinedButton(
                                  onPressed: () async {
                                    await ApiService.adminVerifySeller(s['id'] as int, 'reject', reason: 'Incomplete KYC');
                                    _loadAll();
                                  },
                                  child: const Text('Reject'),
                                ),
                                TextButton(
                                  onPressed: () async {
                                    await ApiService.adminVerifySeller(s['id'] as int, 'toggle_featured');
                                    _loadAll();
                                  },
                                  child: Text(s['is_featured'] == true ? 'Unfeature' : 'Feature'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCatalogModeration() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Wrap(
          spacing: 8,
          children: [
            FilledButton.tonalIcon(
              onPressed: () => _quickCreateDialog('New Category', (v) => ApiService.createAdminCategory(v)),
              icon: const Icon(Icons.add),
              label: const Text('Category'),
            ),
            FilledButton.tonalIcon(
              onPressed: () => _quickCreateDialog('New Brand', (v) => ApiService.createAdminBrand(v)),
              icon: const Icon(Icons.add),
              label: const Text('Brand'),
            ),
            FilledButton.tonalIcon(
              onPressed: () => _quickCreateDialog('New Vehicle Make', (v) => ApiService.createAdminVehicleMake(v)),
              icon: const Icon(Icons.add),
              label: const Text('Vehicle Make'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Text('Product Listings Moderation', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        ..._products.map((p) => Card(
          child: ListTile(
            title: Text('${p['name']} (₹${p['effective_price']})', style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('${p['seller_name']} • Stock: ${p['stock_quantity']} • Featured: ${p['is_featured']}'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                StatusChip(status: p['approval_status'].toString()),
                PopupMenuButton<String>(
                  onSelected: (act) async {
                    await ApiService.adminModerateProduct(p['id'] as int, act);
                    _loadAll();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'approve', child: Text('Approve')),
                    PopupMenuItem(value: 'reject', child: Text('Reject')),
                    PopupMenuItem(value: 'suspend', child: Text('Suspend')),
                    PopupMenuItem(value: 'toggle_featured', child: Text('Toggle Featured')),
                  ],
                ),
              ],
            ),
          ),
        )),
      ],
    );
  }

  Widget _buildOrders() {
    if (_orders.isEmpty) return const EmptyStateView(icon: Icons.receipt_long_outlined, title: 'No orders yet');
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _orders.length,
      itemBuilder: (_, i) {
        final o = _orders[i] as Map<String, dynamic>;
        final sos = (o['seller_orders'] as List?) ?? [];
        return Card(
          child: ExpansionTile(
            title: Text('${o['order_number']} • ₹${o['grand_total']}'),
            subtitle: Text('${o['customer_email']} • ${o['payment_method'].toString().toUpperCase()} (${o['payment_status']})'),
            trailing: StatusChip(status: o['overall_status'].toString()),
            childrenPadding: const EdgeInsets.all(12),
            children: [
              ...sos.map((so) => ListTile(
                dense: true,
                title: Text('${so['sub_order_number']} (${so['seller_name']})'),
                subtitle: Text('Subtotal: ₹${so['subtotal']} • Commission: ₹${so['commission_amount']}'),
                trailing: StatusChip(status: so['status'].toString()),
              )),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton(
                  onPressed: () async {
                    final resp = await ApiService.adminRefundOrder(o['id'] as int, {
                      'amount': o['grand_total'],
                      'reason': 'Admin approved refund',
                      'restore_stock': true,
                    });
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(resp.statusCode == 201 ? 'Refund processed' : ApiService.extractError(resp))));
                    _loadAll();
                  },
                  child: const Text('Issue Full Refund'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCmsAndSettings() {
    final taxCtrl = TextEditingController(text: _settings?['tax_rate_percent']?.toString() ?? '18.00');
    final commCtrl = TextEditingController(text: _settings?['default_commission_percent']?.toString() ?? '8.00');
    final delCtrl = TextEditingController(text: _settings?['default_delivery_fee']?.toString() ?? '99.00');
    final svcCtrl = TextEditingController(text: _settings?['service_charge_flat']?.toString() ?? '25.00');

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // CMS Banners
        Row(
          children: [
            const Text('CMS Banners', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const Spacer(),
            FilledButton.tonalIcon(
              onPressed: _openCreateBannerDialog,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: const Text('New Banner'),
            ),
          ],
        ),
        ..._banners.map((b) => Card(
          child: ListTile(
            title: Text(b['title'].toString()),
            subtitle: Text('${b['subtitle'] ?? ''} • Status: ${b['status']}'),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline, color: PartzzoColors.danger),
              onPressed: () async {
                await ApiService.deleteAdminBanner(b['id'] as int);
                _loadAll();
              },
            ),
          ),
        )),
        const Divider(height: 24),

        // CMS Pages
        const Text('CMS Legal & Support Pages', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        ..._pages.map((pg) => Card(
          child: ListTile(
            title: Text('${pg['title']} (/${pg['slug']})'),
            subtitle: Text(pg['content'].toString(), maxLines: 2, overflow: TextOverflow.ellipsis),
            trailing: IconButton(
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _openEditPageDialog(pg as Map<String, dynamic>),
            ),
          ),
        )),
        const Divider(height: 24),

        // CMS FAQs
        Text('CMS FAQs (${_faqs.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        ..._faqs.map((f) => Card(
          child: ListTile(
            title: Text(f['question'].toString(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            subtitle: Text(f['answer'].toString(), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
          ),
        )),
        const Divider(height: 24),

        // Coupons
        Row(
          children: [
            const Text('Coupons & Promotions', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const Spacer(),
            TextButton.icon(onPressed: _openCreateCouponDialog, icon: const Icon(Icons.add), label: const Text('Add Coupon')),
          ],
        ),
        ..._coupons.map((cp) => Card(
          child: ListTile(
            title: Text('${cp['code']} (${cp['value']}${cp['discount_type'] == 'percent' ? '%' : '₹'} off)'),
            subtitle: Text('Min order: ₹${cp['min_order_amount']} • Used: ${cp['used_count']}'),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline, color: PartzzoColors.danger),
              onPressed: () async {
                await ApiService.deleteAdminCoupon(cp['id'] as int);
                _loadAll();
              },
            ),
          ),
        )),
        const Divider(height: 24),

        // Platform Settings
        const Text('Platform Settings', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: TextField(controller: taxCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Tax %', border: OutlineInputBorder(), isDense: true))),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: commCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Commission %', border: OutlineInputBorder(), isDense: true))),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: TextField(controller: delCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Default Delivery ₹', border: OutlineInputBorder(), isDense: true))),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: svcCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Service Charge ₹', border: OutlineInputBorder(), isDense: true))),
          ],
        ),
        const SizedBox(height: 10),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: PartzzoColors.accent),
          onPressed: () async {
            final resp = await ApiService.updateAdminSettings({
              'tax_rate_percent': double.tryParse(taxCtrl.text) ?? 18,
              'default_commission_percent': double.tryParse(commCtrl.text) ?? 8,
              'default_delivery_fee': double.tryParse(delCtrl.text) ?? 99,
              'service_charge_flat': double.tryParse(svcCtrl.text) ?? 25,
            });
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(resp.statusCode == 200 ? 'Platform settings updated' : ApiService.extractError(resp))));
            _loadAll();
          },
          child: const Text('Save Platform Settings'),
        ),
        const Divider(height: 24),

        // Audit Logs
        const Text('Recent Audit Logs', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        ..._auditLogs.take(15).map((log) => ListTile(
          dense: true,
          leading: const Icon(Icons.history, size: 18),
          title: Text('${log['action']} • ${log['target_type']} #${log['target_id']}'),
          subtitle: Text('${log['actor_email']} • ${log['created_at']}'),
        )),
      ],
    );
  }

  void _quickCreateDialog(String title, Future<dynamic> Function(String) onSave) {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'Name', border: OutlineInputBorder())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (ctrl.text.trim().isEmpty) return;
              await onSave(ctrl.text.trim());
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              _loadAll();
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  void _openCreateBannerDialog() {
    final titleCtrl = TextEditingController();
    final subCtrl = TextEditingController();
    String status = 'published';
    XFile? img;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: const Text('Create CMS Banner'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Banner Title')),
              TextField(controller: subCtrl, decoration: const InputDecoration(labelText: 'Subtitle')),
              DropdownButtonFormField<String>(
                initialValue: status,
                items: const [
                  DropdownMenuItem(value: 'draft', child: Text('Draft')),
                  DropdownMenuItem(value: 'published', child: Text('Published')),
                  DropdownMenuItem(value: 'scheduled', child: Text('Scheduled')),
                ],
                onChanged: (v) => setModal(() => status = v ?? 'published'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final f = await ImagePicker().pickImage(source: ImageSource.gallery);
                  if (f != null) setModal(() => img = f);
                },
                icon: const Icon(Icons.image),
                label: Text(img == null ? 'Pick Banner Image' : img!.name),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                await ApiService.createAdminBanner({'title': titleCtrl.text.trim(), 'subtitle': subCtrl.text.trim(), 'status': status}, image: img);
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                _loadAll();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  void _openEditPageDialog(Map<String, dynamic> page) {
    final titleCtrl = TextEditingController(text: page['title'].toString());
    final bodyCtrl = TextEditingController(text: page['content'].toString());
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Edit /${page['slug']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title')),
            const SizedBox(height: 8),
            TextField(controller: bodyCtrl, maxLines: 5, decoration: const InputDecoration(labelText: 'Content', border: OutlineInputBorder())),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              await ApiService.updateAdminPage(page['id'] as int, {'title': titleCtrl.text.trim(), 'content': bodyCtrl.text.trim()});
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              _loadAll();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _openCreateCouponDialog() {
    final codeCtrl = TextEditingController();
    final valCtrl = TextEditingController(text: '10');
    final minCtrl = TextEditingController(text: '500');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Coupon'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: codeCtrl, decoration: const InputDecoration(labelText: 'Code (e.g. FESTIVE15)')),
            TextField(controller: valCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Percent Off')),
            TextField(controller: minCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Min Order Amount')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              await ApiService.createAdminCoupon({
                'code': codeCtrl.text.trim().toUpperCase(),
                'discount_type': 'percent',
                'value': double.tryParse(valCtrl.text) ?? 10,
                'min_order_amount': double.tryParse(minCtrl.text) ?? 0,
              });
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              _loadAll();
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  Widget _kpi(String label, String val, String sub, Color color) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(val, style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: color)),
              Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              Text(sub, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final pages = [_buildOverview(), _buildUsersAndKyc(), _buildCatalogModeration(), _buildOrders(), _buildCmsAndSettings()];
    return ResponsiveShell(
      title: 'Partzzo Admin',
      actions: [
        IconButton(icon: const Icon(Icons.refresh), tooltip: 'Refresh', onPressed: _loadAll),
        IconButton(
          icon: const Icon(Icons.logout),
          tooltip: 'Sign Out',
          onPressed: () async {
            await ApiService.logout();
            if (!context.mounted) return;
            Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
          },
        ),
      ],
      selectedIndex: _section,
      onDestinationSelected: (i) => setState(() => _section = i),
      items: const [
        NavItem(icon: Icons.analytics_outlined, selectedIcon: Icons.analytics, label: 'Overview'),
        NavItem(icon: Icons.people_outline, selectedIcon: Icons.people, label: 'Users/KYC'),
        NavItem(icon: Icons.category_outlined, selectedIcon: Icons.category, label: 'Catalog'),
        NavItem(icon: Icons.receipt_long_outlined, selectedIcon: Icons.receipt_long, label: 'Orders'),
        NavItem(icon: Icons.tune_outlined, selectedIcon: Icons.tune, label: 'CMS/Config'),
      ],
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? ErrorRetryView(message: _error!, onRetry: _loadAll)
              : pages[_section],
    );
  }
}
