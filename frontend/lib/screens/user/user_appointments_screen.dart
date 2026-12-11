import 'dart:convert';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/responsive_layout.dart';

class UserAppointmentsScreen extends StatefulWidget {
  const UserAppointmentsScreen({super.key});

  @override
  State<UserAppointmentsScreen> createState() => _UserAppointmentsScreenState();
}

class _UserAppointmentsScreenState extends State<UserAppointmentsScreen> {
  List<dynamic> _appointments = [];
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
      final resp = await ApiService.getMyAppointments();
      if (resp.statusCode == 200) {
        final d = json.decode(resp.body);
        _appointments = d is Map ? ((d['results'] as List?) ?? []) : (d as List);
      } else {
        _error = ApiService.extractError(resp);
      }
    } catch (_) {
      _error = 'Unable to load appointments.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _cancel(int id) async {
    final resp = await ApiService.cancelAppointment(id, reason: 'Cancelled by customer');
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(resp.statusCode == 200 ? 'Appointment cancelled.' : ApiService.extractError(resp))),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My Workshop Appointments')),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? ErrorRetryView(message: _error!, onRetry: _load)
                : _appointments.isEmpty
                    ? const EmptyStateView(
                        icon: Icons.calendar_month_outlined,
                        title: 'No workshop appointments yet',
                        subtitle: 'Select any verified workshop from Home to book a service slot.',
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ResponsiveBody(
                          maxWidth: 860,
                          child: ListView.builder(
                            padding: EdgeInsets.all(Responsive.horizontalPadding(context)),
                            itemCount: _appointments.length,
                            itemBuilder: (_, i) {
                              final a = _appointments[i] as Map<String, dynamic>;
                              final st = a['status']?.toString() ?? 'pending';
                              final canCancel = st == 'pending' || st == 'confirmed';
                              return Card(
                                margin: const EdgeInsets.only(bottom: 12),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              '${a['workshop_name']} • ${a['booking_number']}',
                                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                            ),
                                          ),
                                          StatusChip(status: st),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text('Date & Slot: ${a['appointment_date']} • ${a['start_time'].toString().substring(0, 5)} - ${a['end_time'].toString().substring(0, 5)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                                      Text('Service: ${a['service_type']}'),
                                      Text('Vehicle: ${a['vehicle_make']} ${a['vehicle_model']} ${a['vehicle_year'] ?? ''} ${a['vehicle_registration'] ?? ''}'.trim()),
                                      if ((a['workshop_notes']?.toString() ?? '').isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text('Workshop Note: ${a['workshop_notes']}', style: const TextStyle(color: PartzzoColors.accent, fontSize: 12)),
                                      ],
                                      if (canCancel)
                                        Align(
                                          alignment: Alignment.centerRight,
                                          child: TextButton.icon(
                                            onPressed: () => _cancel(a['id'] as int),
                                            icon: const Icon(Icons.cancel_outlined, color: PartzzoColors.danger, size: 16),
                                            label: const Text('Cancel Slot', style: TextStyle(color: PartzzoColors.danger)),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
      ),
    );
  }
}
