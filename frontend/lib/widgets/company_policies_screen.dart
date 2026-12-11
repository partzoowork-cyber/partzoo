import 'dart:convert';
import 'package:flutter/material.dart';
import '../services/api_service.dart';
import 'common_widgets.dart';
import 'responsive_layout.dart';

class CompanyPoliciesScreen extends StatefulWidget {
  final String? initialSlug;
  const CompanyPoliciesScreen({super.key, this.initialSlug});

  @override
  State<CompanyPoliciesScreen> createState() => _CompanyPoliciesScreenState();
}

class _CompanyPoliciesScreenState extends State<CompanyPoliciesScreen> {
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
      final resp = await ApiService.getCompanyPolicies();
      if (resp.statusCode == 200) {
        _data = json.decode(resp.body) as Map<String, dynamic>;
      } else {
        _error = ApiService.extractError(resp);
      }
    } catch (_) {
      _error = 'Unable to load company policies and details.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final company = (_data?['company'] as Map<String, dynamic>?) ?? {};
    final pages = (_data?['pages'] as List?) ?? [];
    final faqs = (_data?['faqs'] as List?) ?? [];
    final announcements = (_data?['announcements'] as List?) ?? [];
    final currency = company['currency_symbol']?.toString() ?? '₹';
    final methods = ((company['enabled_payment_methods'] as List?) ?? []).map((e) => e.toString().toUpperCase()).join(', ');

    return Scaffold(
      appBar: AppBar(title: const Text('Company Policies & Details')),
      body: _loading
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
                      // Company & Platform Details Card
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.business_outlined, color: PartzzoColors.accent),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${company['platform_name'] ?? 'Partzzo'} — Platform Details',
                                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                              const Divider(height: 18),
                              _infoRow('Support Email', company['support_email']?.toString() ?? '-'),
                              _infoRow('Support Phone', company['support_phone']?.toString() ?? '-'),
                              _infoRow('Platform Commission', '${company['default_commission_percent'] ?? 0}%'),
                              _infoRow('Standard Tax Rate', '${company['tax_rate_percent'] ?? 0}%'),
                              _infoRow('Default Delivery Fee', '$currency${company['default_delivery_fee'] ?? 0}'),
                              _infoRow('Free Delivery Above', '$currency${company['free_delivery_threshold'] ?? 0}'),
                              _infoRow('Payment Methods', methods.isEmpty ? 'Configured by Admin' : methods),
                              _infoRow(
                                'Listing Moderation',
                                company['require_product_approval'] == true ? 'Admin Approval Required' : 'Auto-Published for Verified Sellers',
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Admin Announcements
                      if (announcements.isNotEmpty) ...[
                        const Text('Admin Announcements', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        ...announcements.map((a) => Card(
                          color: PartzzoColors.accent.withValues(alpha: 0.08),
                          child: ListTile(
                            leading: const Icon(Icons.campaign_outlined, color: PartzzoColors.accent),
                            title: Text(a['title']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text(a['message']?.toString() ?? ''),
                          ),
                        )),
                        const SizedBox(height: 14),
                      ],

                      // Terms, Privacy, Partner Policy & Other CMS Pages
                      const Text('Terms, Privacy & Platform Policies', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      if (pages.isEmpty)
                        const Text('No policy pages published yet.', style: TextStyle(color: Colors.grey))
                      else
                        ...pages.map((pg) {
                          final slug = pg['slug']?.toString() ?? '';
                          final initiallyExpanded = widget.initialSlug != null && widget.initialSlug == slug;
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ExpansionTile(
                              initiallyExpanded: initiallyExpanded,
                              leading: Icon(
                                slug == 'privacy'
                                    ? Icons.privacy_tip_outlined
                                    : slug == 'terms'
                                        ? Icons.description_outlined
                                        : slug == 'seller-policy'
                                            ? Icons.handshake_outlined
                                            : Icons.info_outline,
                                color: PartzzoColors.accent,
                              ),
                              title: Text(pg['title']?.toString() ?? slug, style: const TextStyle(fontWeight: FontWeight.w600)),
                              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                              children: [
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(pg['content']?.toString() ?? '', style: const TextStyle(height: 1.45)),
                                ),
                              ],
                            ),
                          );
                        }),

                      // FAQs
                      if (faqs.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        const Text('Frequently Asked Questions', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        ...faqs.map((f) => Card(
                          margin: const EdgeInsets.only(bottom: 6),
                          child: ExpansionTile(
                            title: Text(f['question']?.toString() ?? '', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                            children: [
                              Align(alignment: Alignment.centerLeft, child: Text(f['answer']?.toString() ?? '')),
                            ],
                          ),
                        )),
                      ],
                      ],
                    ),
                  ),
                ),
    );
  }

  Widget _infoRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Expanded(flex: 5, child: Text(label, style: TextStyle(color: Colors.grey.shade700, fontSize: 13))),
            Expanded(flex: 6, child: Text(value, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
          ],
        ),
      );
}
