import 'dart:convert';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../widgets/common_widgets.dart';
import '../auth/login_screen.dart';
import 'product_detail_screen.dart';

class UserProfileTab extends StatefulWidget {
  const UserProfileTab({super.key});

  @override
  State<UserProfileTab> createState() => _UserProfileTabState();
}

class _UserProfileTabState extends State<UserProfileTab> {
  Map<String, dynamic>? _user;
  List<dynamic> _addresses = [];
  List<dynamic> _wishlist = [];
  List<dynamic> _notifications = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await Future.wait([
        ApiService.getMe(),
        ApiService.getAddresses(),
        ApiService.getWishlist(),
        ApiService.getNotifications(),
      ]);
      if (res[0].statusCode == 200) _user = json.decode(res[0].body) as Map<String, dynamic>;
      if (res[1].statusCode == 200) {
        final d = json.decode(res[1].body);
        _addresses = d is Map ? ((d['results'] as List?) ?? []) : (d as List);
      }
      if (res[2].statusCode == 200) {
        final d = json.decode(res[2].body);
        _wishlist = d is Map ? ((d['results'] as List?) ?? []) : (d as List);
      }
      if (res[3].statusCode == 200) {
        final d = json.decode(res[3].body);
        _notifications = d is Map ? ((d['results'] as List?) ?? []) : (d as List);
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _openAddAddressDialog() {
    final labelCtrl = TextEditingController(text: 'Home');
    final nameCtrl = TextEditingController(text: _user?['name']?.toString() ?? '');
    final phoneCtrl = TextEditingController(text: _user?['phone_number']?.toString() ?? '');
    final line1Ctrl = TextEditingController();
    final cityCtrl = TextEditingController();
    final stateCtrl = TextEditingController();
    final pinCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Delivery Address'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: labelCtrl, decoration: const InputDecoration(labelText: 'Label (Home/Work)')),
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Recipient Name')),
              TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Phone')),
              TextField(controller: line1Ctrl, decoration: const InputDecoration(labelText: 'Street Address')),
              TextField(controller: cityCtrl, decoration: const InputDecoration(labelText: 'City')),
              TextField(controller: stateCtrl, decoration: const InputDecoration(labelText: 'State')),
              TextField(controller: pinCtrl, decoration: const InputDecoration(labelText: 'Postal Code')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final resp = await ApiService.createAddress({
                'label': labelCtrl.text.trim(),
                'recipient_name': nameCtrl.text.trim(),
                'phone': phoneCtrl.text.trim(),
                'line1': line1Ctrl.text.trim(),
                'city': cityCtrl.text.trim(),
                'state': stateCtrl.text.trim(),
                'postal_code': pinCtrl.text.trim(),
                'is_default': _addresses.isEmpty,
              });
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              if (resp.statusCode == 201) _load();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _openCmsPage(String slug, String fallbackTitle) async {
    final resp = await ApiService.getCmsPage(slug);
    if (!mounted) return;
    String title = fallbackTitle;
    String content = 'Content unavailable.';
    if (resp.statusCode == 200) {
      final d = json.decode(resp.body) as Map<String, dynamic>;
      title = d['title']?.toString() ?? fallbackTitle;
      content = d['content']?.toString() ?? '';
    }
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(content)),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
      ),
    );
  }

  Future<void> _openFaqs() async {
    final resp = await ApiService.getFaqs();
    if (!mounted) return;
    final list = resp.statusCode == 200 ? (json.decode(resp.body) as List) : [];
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (_, ctrl) => ListView(
          controller: ctrl,
          padding: const EdgeInsets.all(16),
          children: [
            const Text('Frequently Asked Questions', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            ...list.map((f) => ExpansionTile(
              title: Text(f['question'].toString(), style: const TextStyle(fontWeight: FontWeight.w600)),
              children: [Padding(padding: const EdgeInsets.all(12), child: Text(f['answer'].toString()))],
            )),
          ],
        ),
      ),
    );
  }

  Future<void> _logout() async {
    await ApiService.logout();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final unread = _notifications.where((n) => n['is_read'] != true).length;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const CircleAvatar(backgroundColor: PartzzoColors.accent, child: Icon(Icons.person, color: Colors.white)),
              title: Text(_user?['name']?.toString() ?? 'Customer', style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('${_user?['email'] ?? ''}\n${_user?['phone_number'] ?? ''}'),
              isThreeLine: true,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Text('Delivery Addresses', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const Spacer(),
              TextButton.icon(onPressed: _openAddAddressDialog, icon: const Icon(Icons.add), label: const Text('Add')),
            ],
          ),
          if (_addresses.isEmpty)
            const Text('No saved addresses yet.', style: TextStyle(color: Colors.grey))
          else
            ..._addresses.map((a) => Card(
              child: ListTile(
                title: Text('${a['label']} • ${a['recipient_name']}'),
                subtitle: Text('${a['line1']}, ${a['city']}, ${a['state']} - ${a['postal_code']}'),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline, color: PartzzoColors.danger),
                  onPressed: () async {
                    await ApiService.deleteAddress(a['id'] as int);
                    _load();
                  },
                ),
              ),
            )),
          const SizedBox(height: 14),
          Text('Wishlist (${_wishlist.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          if (_wishlist.isEmpty)
            const Text('No saved spare parts yet.', style: TextStyle(color: Colors.grey))
          else
            ..._wishlist.map((w) {
              final p = w['product_detail'] as Map<String, dynamic>?;
              if (p == null) return const SizedBox.shrink();
              return Card(
                child: ListTile(
                  title: Text(p['name'].toString()),
                  subtitle: Text('₹${p['effective_price']} • ${p['seller_name']}'),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductDetailScreen(productId: p['id'] as int))),
                  trailing: IconButton(
                    icon: const Icon(Icons.favorite, color: Colors.red),
                    onPressed: () async {
                      await ApiService.removeWishlist(p['id'] as int);
                      _load();
                    },
                  ),
                ),
              );
            }),
          const SizedBox(height: 14),
          Row(
            children: [
              Text('Notifications ($unread unread)', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const Spacer(),
              if (unread > 0)
                TextButton(
                  onPressed: () async {
                    await ApiService.markAllNotificationsRead();
                    _load();
                  },
                  child: const Text('Mark all read'),
                ),
            ],
          ),
          ..._notifications.take(5).map((n) => Card(
            child: ListTile(
              leading: Icon(Icons.notifications_outlined, color: n['is_read'] == true ? Colors.grey : PartzzoColors.accent),
              title: Text(n['title'].toString(), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              subtitle: Text(n['body'].toString(), style: const TextStyle(fontSize: 12)),
            ),
          )),
          const SizedBox(height: 14),
          const Text('Help & Legal', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ListTile(leading: const Icon(Icons.help_outline), title: const Text('FAQs'), onTap: _openFaqs),
          ListTile(leading: const Icon(Icons.support_agent), title: const Text('Help & Support'), onTap: () => _openCmsPage('support', 'Support')),
          ListTile(leading: const Icon(Icons.description_outlined), title: const Text('Terms & Conditions'), onTap: () => _openCmsPage('terms', 'Terms & Conditions')),
          ListTile(leading: const Icon(Icons.privacy_tip_outlined), title: const Text('Privacy Policy'), onTap: () => _openCmsPage('privacy', 'Privacy Policy')),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _logout,
            icon: const Icon(Icons.logout, color: PartzzoColors.danger),
            label: const Text('Sign Out', style: TextStyle(color: PartzzoColors.danger)),
          ),
        ],
      ),
    );
  }
}
