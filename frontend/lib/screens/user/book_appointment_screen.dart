import 'dart:convert';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/responsive_layout.dart';
import 'user_appointments_screen.dart';

class BookAppointmentScreen extends StatefulWidget {
  final int workshopId;
  final String? workshopName;
  const BookAppointmentScreen({super.key, required this.workshopId, this.workshopName});

  @override
  State<BookAppointmentScreen> createState() => _BookAppointmentScreenState();
}

class _BookAppointmentScreenState extends State<BookAppointmentScreen> {
  final _formKey = GlobalKey<FormState>();
  DateTime _selectedDate = DateTime.now();
  String? _selectedSlotStart;
  String? _selectedService;

  final _makeCtrl = TextEditingController();
  final _modelCtrl = TextEditingController();
  final _yearCtrl = TextEditingController();
  final _regCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  Map<String, dynamic>? _slotPayload;
  bool _loading = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSlots();
  }

  @override
  void dispose() {
    _makeCtrl.dispose();
    _modelCtrl.dispose();
    _yearCtrl.dispose();
    _regCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _loadSlots() async {
    setState(() {
      _loading = true;
      _error = null;
      _selectedSlotStart = null;
    });
    try {
      final resp = await ApiService.getWorkshopSlots(widget.workshopId, _isoDate(_selectedDate));
      if (resp.statusCode == 200) {
        final data = json.decode(resp.body) as Map<String, dynamic>;
        final services = (data['service_types'] as List?) ?? [];
        setState(() {
          _slotPayload = data;
          if (_selectedService == null && services.isNotEmpty) {
            _selectedService = services.first.toString();
          }
        });
      } else {
        _error = ApiService.extractError(resp);
      }
    } catch (_) {
      _error = 'Unable to load workshop slots.';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: now,
      lastDate: now.add(const Duration(days: 30)),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
      _loadSlots();
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedSlotStart == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select an available time slot.')));
      return;
    }
    setState(() => _submitting = true);
    try {
      final resp = await ApiService.bookAppointment({
        'workshop': widget.workshopId,
        'appointment_date': _isoDate(_selectedDate),
        'start_time': _selectedSlotStart,
        'service_type': _selectedService ?? 'General Service',
        'vehicle_make': _makeCtrl.text.trim(),
        'vehicle_model': _modelCtrl.text.trim(),
        if (_yearCtrl.text.trim().isNotEmpty) 'vehicle_year': int.tryParse(_yearCtrl.text.trim()),
        'vehicle_registration': _regCtrl.text.trim(),
        'issue_notes': _notesCtrl.text.trim(),
      });
      if (!mounted) return;
      if (resp.statusCode == 201) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Workshop appointment booked!')));
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const UserAppointmentsScreen()));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ApiService.extractError(resp)), backgroundColor: PartzzoColors.danger),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final openStatus = (_slotPayload?['open_status'] as Map<String, dynamic>?) ?? {};
    final isOpen = openStatus['is_open'] == true;
    final statusLabel = openStatus['status_label']?.toString() ?? (isOpen ? 'Open Now' : 'Closed');
    final slots = (_slotPayload?['slots'] as List?) ?? [];
    final services = (_slotPayload?['service_types'] as List?) ?? [];
    final isClosedDay = _slotPayload?['is_closed_day'] == true;
    final accepting = _slotPayload?['accepting_bookings'] != false;

    return Scaffold(
      appBar: AppBar(title: Text('Book: ${widget.workshopName ?? 'Workshop'}')),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? ErrorRetryView(message: _error!, onRetry: _loadSlots)
                : ResponsiveBody(
                    maxWidth: 760,
                    child: Form(
                      key: _formKey,
                      child: ListView(
                        padding: EdgeInsets.all(Responsive.horizontalPadding(context)),
                        children: [
                          // Live Workshop Open/Closed Card
                          Card(
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: (isOpen ? PartzzoColors.success : PartzzoColors.danger).withValues(alpha: 0.14),
                                child: Icon(Icons.build_circle_outlined, color: isOpen ? PartzzoColors.success : PartzzoColors.danger),
                              ),
                              title: Text(_slotPayload?['workshop']?['business_name']?.toString() ?? widget.workshopName ?? 'Workshop', style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Text('Hours: ${_slotPayload?['opening_time'] ?? '09:00'} - ${_slotPayload?['closing_time'] ?? '19:00'} • ${_slotPayload?['slot_duration_minutes'] ?? 60} min slots'),
                              trailing: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: (isOpen ? PartzzoColors.success : PartzzoColors.danger).withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  statusLabel,
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isOpen ? PartzzoColors.success : PartzzoColors.danger),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Date Picker
                          Row(
                            children: [
                              const Text('1. Select Date', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                              const Spacer(),
                              OutlinedButton.icon(
                                onPressed: _pickDate,
                                icon: const Icon(Icons.calendar_today, size: 16),
                                label: Text(_isoDate(_selectedDate)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // Slots Grid
                          const Text('2. Choose Time Slot', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          if (!accepting)
                            const Card(child: Padding(padding: EdgeInsets.all(14), child: Text('This workshop is currently paused for new bookings.')))
                          else if (isClosedDay || slots.isEmpty)
                            const Card(child: Padding(padding: EdgeInsets.all(14), child: Text('Workshop is closed on this date. Please choose another day.')))
                          else
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: slots.map((s) {
                                final start = s['start_time'].toString();
                                final end = s['end_time'].toString();
                                final avail = s['available'] == true;
                                final rem = s['remaining'];
                                final selected = _selectedSlotStart == start;
                                return ChoiceChip(
                                  selected: selected,
                                  label: Text('$start-$end (${avail ? "$rem left" : "Full"})', style: const TextStyle(fontSize: 12)),
                                  onSelected: avail ? (_) => setState(() => _selectedSlotStart = start) : null,
                                );
                              }).toList(),
                            ),
                          const SizedBox(height: 16),

                          // Service Type
                          const Text('3. Service Type', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: services.map((sv) {
                              final label = sv.toString();
                              return ChoiceChip(
                                selected: _selectedService == label,
                                label: Text(label, style: const TextStyle(fontSize: 12)),
                                onSelected: (_) => setState(() => _selectedService = label),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 16),

                          // Vehicle Details
                          const Text('4. Vehicle Details', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: _makeCtrl,
                                  decoration: const InputDecoration(labelText: 'Make (e.g. Honda)', border: OutlineInputBorder(), isDense: true),
                                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextFormField(
                                  controller: _modelCtrl,
                                  decoration: const InputDecoration(labelText: 'Model (e.g. City)', border: OutlineInputBorder(), isDense: true),
                                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: _yearCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(labelText: 'Year (e.g. 2018)', border: OutlineInputBorder(), isDense: true),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextFormField(
                                  controller: _regCtrl,
                                  decoration: const InputDecoration(labelText: 'Reg. No. (Optional)', border: OutlineInputBorder(), isDense: true),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          TextFormField(
                            controller: _notesCtrl,
                            maxLines: 3,
                            decoration: const InputDecoration(labelText: 'Describe issue or service notes (Optional)', border: OutlineInputBorder()),
                          ),
                          const SizedBox(height: 18),
                          SizedBox(
                            height: 50,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(backgroundColor: PartzzoColors.accent),
                              onPressed: (_submitting || !accepting || isClosedDay) ? null : _submit,
                              icon: const Icon(Icons.event_available),
                              label: _submitting
                                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                  : const Text('Confirm Appointment', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
      ),
    );
  }
}
