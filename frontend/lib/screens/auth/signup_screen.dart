import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../services/api_service.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/company_policies_screen.dart';
import 'otp_verification_screen.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  // Public roles ONLY: Admin is never offered on public signup
  String _role = 'user';
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _businessCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _stateCtrl = TextEditingController();
  final _gstCtrl = TextEditingController();

  XFile? _docFile;
  Uint8List? _docPreview;
  bool _loading = false;
  String? _error;

  bool get _isSeller => _role == 'dealer' || _role == 'workshop';

  Future<void> _pickDocument() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
    if (picked != null) {
      final bytes = await picked.readAsBytes();
      setState(() {
        _docFile = picked;
        _docPreview = bytes;
      });
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final fields = <String, String>{
        'name': _nameCtrl.text.trim(),
        'email': _emailCtrl.text.trim(),
        'phone_number': _phoneCtrl.text.trim(),
        'password': _passwordCtrl.text,
        'role': _role,
      };
      if (_isSeller) {
        fields['business_name'] = _businessCtrl.text.trim();
        fields['address'] = _addressCtrl.text.trim();
        fields['city'] = _cityCtrl.text.trim();
        fields['state'] = _stateCtrl.text.trim();
        fields['gst_or_tax_id'] = _gstCtrl.text.trim();
      }

      final resp = await ApiService.signup(fields, docFile: _docFile);
      if (resp.statusCode == 201) {
        final data = json.decode(resp.body) as Map<String, dynamic>;
        if (!mounted) return;
        if (_role == 'user') {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (_) => OtpVerificationScreen(
                email: _emailCtrl.text.trim(),
                devOtpHint: data['dev_otp']?.toString(),
              ),
            ),
          );
        } else {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Verification Submitted'),
              content: Text(data['detail']?.toString() ?? 'Your business account is pending admin verification.'),
              actions: [
                FilledButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    Navigator.pop(context);
                  },
                  child: const Text('Back to Login'),
                ),
              ],
            ),
          );
        }
      } else {
        setState(() => _error = ApiService.extractError(resp, fallback: 'Registration failed'));
      }
    } catch (_) {
      setState(() => _error = 'Network error. Please try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Account')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Select Account Type', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final showIcons = constraints.maxWidth >= 380;
                      return SegmentedButton<String>(
                        showSelectedIcon: false,
                        segments: [
                          ButtonSegment(value: 'user', label: const Text('Customer', maxLines: 1, overflow: TextOverflow.ellipsis), icon: showIcons ? const Icon(Icons.person_outline, size: 18) : null),
                          ButtonSegment(value: 'dealer', label: const Text('Dealer', maxLines: 1, overflow: TextOverflow.ellipsis), icon: showIcons ? const Icon(Icons.storefront_outlined, size: 18) : null),
                          ButtonSegment(value: 'workshop', label: const Text('Workshop', maxLines: 1, overflow: TextOverflow.ellipsis), icon: showIcons ? const Icon(Icons.build_outlined, size: 18) : null),
                        ],
                        selected: {_role},
                        onSelectionChanged: (s) => setState(() => _role = s.first),
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  if (_error != null)
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(color: PartzzoColors.danger.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
                      child: Text(_error!, style: const TextStyle(color: PartzzoColors.danger)),
                    ),
                  TextFormField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(labelText: 'Full Name', border: OutlineInputBorder()),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Email Address', border: OutlineInputBorder()),
                    validator: (v) => (v == null || !v.contains('@')) ? 'Valid email required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Phone Number', border: OutlineInputBorder()),
                    validator: (v) => (v == null || v.trim().length < 8) ? 'Valid phone required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _passwordCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Password (min 8 chars)', border: OutlineInputBorder()),
                    validator: (v) => (v == null || v.length < 8) ? 'At least 8 characters' : null,
                  ),
                  if (_isSeller) ...[
                    const Divider(height: 28),
                    Text(
                      _role == 'dealer' ? 'Dealer Business & KYC Details' : 'Workshop Details & Verification',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    const SizedBox(height: 4),
                    Text('An Admin will review and verify your account before you can publish listings.', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _businessCtrl,
                      decoration: InputDecoration(labelText: _role == 'dealer' ? 'Store / Business Name' : 'Workshop Name', border: const OutlineInputBorder()),
                      validator: (v) => (_isSeller && (v == null || v.trim().isEmpty)) ? 'Required' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _addressCtrl,
                      decoration: const InputDecoration(labelText: 'Business Address', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(child: TextFormField(controller: _cityCtrl, decoration: const InputDecoration(labelText: 'City', border: OutlineInputBorder()))),
                        const SizedBox(width: 10),
                        Expanded(child: TextFormField(controller: _stateCtrl, decoration: const InputDecoration(labelText: 'State', border: OutlineInputBorder()))),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _gstCtrl,
                      decoration: const InputDecoration(labelText: 'GST / Tax ID (Optional)', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _pickDocument,
                      icon: const Icon(Icons.upload_file),
                      label: Text(_docFile == null ? 'Upload Verification Document (Image)' : 'Selected: ${_docFile!.name}'),
                    ),
                    if (_docPreview != null) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.memory(_docPreview!, height: 140, fit: BoxFit.cover),
                      ),
                    ],
                  ],
                  const SizedBox(height: 12),
                  TextButton.icon(
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CompanyPoliciesScreen())),
                    icon: const Icon(Icons.policy_outlined, size: 18),
                    label: const Text('Review Terms & Conditions, Privacy Policy & Company Details', textAlign: TextAlign.center),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 48,
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: PartzzoColors.accent),
                      onPressed: _loading ? null : _submit,
                      child: _loading
                          ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : Text(_isSeller ? 'Submit for Admin Verification' : 'Register & Verify Email'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
