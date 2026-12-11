import 'dart:convert';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/responsive_layout.dart';

class WorkshopAppointmentsScreen extends StatefulWidget {
  const WorkshopAppointmentsScreen({super.key});

  @override
  State<WorkshopAppointmentsScreen> createState() => _WorkshopAppointmentsScreenState();
}

class _WorkshopAppointmentsScreenState extends State<WorkshopAppointmentsScreen> {
  Map<String, dynamic>? _settings;
  List<dynamic> _appointments = [];
  String _statusFilter = 'all';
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
        ApiService.getWorkshopBookingSettings(),
        ApiService.getWorkshopAppointments(status: _statusFilter),
      ]);
      if (res[0].statusCode == 200) _settings = json.decode(res[0].body) as Map<String, dynamic>;
      if (res[1].statusCode == 200) {
        final d = json.decode(res[1].body);
        _appointments = d is Map ? ((d['results'] as List?) ?? []) : (d as List);
      }
    } catch (_) {
      _error = 'Failed to load workshop appointments.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _patchSetting(Map<String, dynamic> patch) async {
    final resp = await ApiService.updateWorkshopBookingSettings(patch);
    if (resp.statusCode == 200 && mounted) {
      setState(() => _settings = json.decode(resp.body) as Map<String, dynamic>);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Workshop availability updated.')));
    }
  }

  Future<void> _updateStatus(int id, String newStatus) async {
    final resp = await ApiService.updateWorkshopAppointmentStatus(id, {'status': newStatus});
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(resp.statusCode == 200 ? 'Appointment marked $newStatus' : ApiService.extractError(resp))),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final isOpenNow = _settings?['is_open_now'] == true;
    final accepting = _settings?['accepting_bookings'] == true;
    final openStatus = (_settings?['open_status'] as Map<String, dynamic>?) ?? {};
    final slotDuration = int.tryParse(_settings?['slot_duration_minutes']?.toString() ?? '60') ?? 60;
    final maxPerSlot = int.tryParse(_settings?['max_bookings_per_slot']?.toString() ?? '2') ?? 2;

    return Scaffold(
      appBar: AppBar(title: const Text('Appointments & Slot Control')),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? ErrorRetryView(message: _error!, onRetry: _load)
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ResponsiveBody(
                      maxWidth: 900,
                      child: ListView(
                        padding: EdgeInsets.all(Responsive.horizontalPadding(context)),
                        children: [
                          // Live Open/Closed & Slot Settings Card
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Text('Live Workshop Status & Slots', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                                      const Spacer(),
                                      StatusChip(status: openStatus['is_open'] == true ? 'active' : 'closed'),
                                    ],
                                  ),
                                  Text(openStatus['status_label']?.toString() ?? '', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                                  SwitchListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: const Text('Workshop Open Now'),
                                    subtitle: const Text('Toggle OFF if temporarily closed'),
                                    value: isOpenNow,
                                    onChanged: (v) => _patchSetting({'is_open_now': v}),
                                  ),
                                  SwitchListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: const Text('Accepting Service Appointments'),
                                    value: accepting,
                                    onChanged: (v) => _patchSetting({'accepting_bookings': v}),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: DropdownButtonFormField<int>(
                                          initialValue: [30, 60, 90, 120].contains(slotDuration) ? slotDuration : 60,
                                          decoration: const InputDecoration(labelText: 'Slot Duration', border: OutlineInputBorder(), isDense: true),
                                          items: const [
                                            DropdownMenuItem(value: 30, child: Text('30 mins')),
                                            DropdownMenuItem(value: 60, child: Text('60 mins')),
                                            DropdownMenuItem(value: 90, child: Text('90 mins')),
                                            DropdownMenuItem(value: 120, child: Text('120 mins')),
                                          ],
                                          onChanged: (v) {
                                            if (v != null) _patchSetting({'slot_duration_minutes': v});
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: DropdownButtonFormField<int>(
                                          initialValue: maxPerSlot.clamp(1, 6),
                                          decoration: const InputDecoration(labelText: 'Bays / Slot', border: OutlineInputBorder(), isDense: true),
                                          items: [1, 2, 3, 4, 5, 6]
                                              .map((n) => DropdownMenuItem(value: n, child: Text('$n vehicles')))
                                              .toList(),
                                          onChanged: (v) {
                                            if (v != null) _patchSetting({'max_bookings_per_slot': v});
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Status Filters
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: ['all', 'pending', 'confirmed', 'in_progress', 'completed', 'cancelled']
                                  .map((st) => Padding(
                                        padding: const EdgeInsets.only(right: 6),
                                        child: ChoiceChip(
                                          selected: _statusFilter == st,
                                          label: Text(st.replaceAll('_', ' ').toUpperCase(), style: const TextStyle(fontSize: 11)),
                                          onSelected: (_) {
                                            setState(() => _statusFilter = st);
                                            _load();
                                          },
                                        ),
                                      ))
                                  .toList(),
                            ),
                          ),
                          const SizedBox(height: 12),

                          if (_appointments.isEmpty)
                            const EmptyStateView(icon: Icons.event_busy_outlined, title: 'No appointments found')
                          else
                            ..._appointments.map((a) {
                              final st = a['status']?.toString() ?? 'pending';
                              return Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(child: Text('${a['booking_number']} • ${a['service_type']}', style: const TextStyle(fontWeight: FontWeight.bold))),
                                          StatusChip(status: st),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text('Slot: ${a['appointment_date']} (${a['start_time'].toString().substring(0, 5)} - ${a['end_time'].toString().substring(0, 5)})', style: const TextStyle(fontWeight: FontWeight.w600)),
                                      Text('Customer: ${a['customer_name']} (${a['customer_phone']})'),
                                      Text('Vehicle: ${a['vehicle_make']} ${a['vehicle_model']} ${a['vehicle_year'] ?? ''} ${a['vehicle_registration'] ?? ''}'.trim()),
                                      if ((a['issue_notes']?.toString() ?? '').isNotEmpty)
                                        Text('Notes: ${a['issue_notes']}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        children: [
                                          if (st == 'pending')
                                            FilledButton.tonal(onPressed: () => _updateStatus(a['id'] as int, 'confirmed'), child: const Text('Confirm')),
                                          if (st == 'confirmed')
                                            FilledButton.tonal(onPressed: () => _updateStatus(a['id'] as int, 'in_progress'), child: const Text('Start Service')),
                                          if (st == 'in_progress')
                                            FilledButton(
                                              style: FilledButton.styleFrom(backgroundColor: PartzzoColors.success),
                                              onPressed: () => _updateStatus(a['id'] as int, 'completed'),
                                              child: const Text('Complete'),
                                            ),
                                          if (st == 'pending' || st == 'confirmed')
                                            OutlinedButton(onPressed: () => _updateStatus(a['id'] as int, 'cancelled'), child: const Text('Cancel')),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                        ],
                      ),
                    ),
                  ),
      ),
    );
  }
}
