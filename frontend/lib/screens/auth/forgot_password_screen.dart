import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import '../../widgets/common_widgets.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _step1FormKey = GlobalKey<FormState>();
  final _step2FormKey = GlobalKey<FormState>();

  final _emailCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();

  int _step = 0; // 0: Enter email, 1: Verify OTP & new password, 2: Success
  bool _loading = false;
  bool _obscurePass = true;
  bool _obscureConfirm = true;
  String? _error;
  String? _devOtpHint;

  Timer? _resendTimer;
  int _resendSeconds = 0;

  @override
  void dispose() {
    _resendTimer?.cancel();
    _emailCtrl.dispose();
    _otpCtrl.dispose();
    _passCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  void _startResendCooldown() {
    _resendTimer?.cancel();
    setState(() => _resendSeconds = 60);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_resendSeconds <= 1) {
        t.cancel();
        setState(() => _resendSeconds = 0);
      } else {
        setState(() => _resendSeconds--);
      }
    });
  }

  Future<void> _requestCode({bool isResend = false}) async {
    if (!isResend && !_step1FormKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final resp = await ApiService.requestPasswordReset(_emailCtrl.text.trim());
      if (resp.statusCode == 200) {
        final data = json.decode(resp.body) as Map<String, dynamic>;
        _startResendCooldown();
        setState(() {
          _step = 1;
          _devOtpHint = data['dev_reset_otp']?.toString();
        });
        if (isResend && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('A new verification code has been sent to your email.')),
          );
        }
      } else {
        setState(() => _error = ApiService.extractError(resp, fallback: 'Unable to send reset code.'));
      }
    } catch (_) {
      setState(() => _error = 'Connection failed. Please check your internet and try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _confirmReset() async {
    if (!_step2FormKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final resp = await ApiService.confirmPasswordReset(
        _emailCtrl.text.trim(),
        _otpCtrl.text.trim(),
        _passCtrl.text,
      );
      if (resp.statusCode == 200) {
        _resendTimer?.cancel();
        setState(() => _step = 2);
      } else {
        setState(() => _error = ApiService.extractError(resp, fallback: 'Password reset failed.'));
      }
    } catch (_) {
      setState(() => _error = 'Connection failed. Please try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  double _passwordStrength(String pass) {
    if (pass.isEmpty) return 0;
    double score = 0;
    if (pass.length >= 8) score += 0.35;
    if (RegExp(r'[A-Z]').hasMatch(pass) && RegExp(r'[a-z]').hasMatch(pass)) score += 0.3;
    if (RegExp(r'[0-9]').hasMatch(pass)) score += 0.2;
    if (RegExp(r'[!@#\$%^&*(),.?":{}|<>_\-]').hasMatch(pass)) score += 0.15;
    return score.clamp(0.0, 1.0);
  }

  Widget _buildStepper() {
    if (_step == 2) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        children: [
          Flexible(child: _stepBadge(1, 'Verify Email', active: _step == 0, completed: _step > 0)),
          Container(
            width: 24,
            height: 2,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            color: _step > 0 ? PartzzoColors.accent : Colors.grey.shade300,
          ),
          Flexible(child: _stepBadge(2, 'New Password', active: _step == 1, completed: _step > 1)),
        ],
      ),
    );
  }

  Widget _stepBadge(int num, String label, {required bool active, required bool completed}) {
    final bg = completed || active ? PartzzoColors.accent : Colors.grey.shade300;
    final fg = completed || active ? Colors.white : Colors.grey.shade700;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(
          radius: 12,
          backgroundColor: bg,
          child: completed
              ? const Icon(Icons.check, size: 14, color: Colors.white)
              : Text('$num', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: fg)),
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: active || completed ? FontWeight.w700 : FontWeight.w500,
              color: active || completed ? null : Colors.grey.shade600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildErrorBanner() {
    if (_error == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PartzzoColors.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PartzzoColors.danger.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, color: PartzzoColors.danger, size: 19),
          const SizedBox(width: 10),
          Expanded(child: Text(_error!, style: const TextStyle(color: PartzzoColors.danger, fontSize: 13))),
        ],
      ),
    );
  }

  Widget _buildStep1() {
    return Form(
      key: _step1FormKey,
      child: Column(
        key: const ValueKey('step1'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: PartzzoColors.accent.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.lock_reset_rounded, size: 34, color: PartzzoColors.accent),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Forgot Your Password?',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Enter the email address associated with your Partzzo account and we will send you a 6-digit verification code.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Colors.grey.shade600, height: 1.45),
          ),
          const SizedBox(height: 22),
          _buildErrorBanner(),
          TextFormField(
            controller: _emailCtrl,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: InputDecoration(
              labelText: 'Email Address',
              hintText: 'you@example.com',
              prefixIcon: const Icon(Icons.email_outlined),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            validator: (v) {
              final s = v?.trim() ?? '';
              if (s.isEmpty || !s.contains('@') || !s.contains('.')) {
                return 'Please enter a valid email address';
              }
              return null;
            },
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 50,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: PartzzoColors.accent,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _loading ? null : () => _requestCode(),
              child: _loading
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Send Verification Code', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep2() {
    final strength = _passwordStrength(_passCtrl.text);
    final strengthColor = strength >= 0.75
        ? PartzzoColors.success
        : strength >= 0.45
            ? PartzzoColors.warning
            : PartzzoColors.danger;
    final strengthLabel = strength >= 0.75
        ? 'Strong'
        : strength >= 0.45
            ? 'Fair'
            : 'Weak';

    return Form(
      key: _step2FormKey,
      child: Column(
        key: const ValueKey('step2'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: PartzzoColors.accent.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.mark_email_read_outlined, size: 32, color: PartzzoColors.accent),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Create New Password',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Code sent to ', style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
              Text(_emailCtrl.text.trim(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              TextButton(
                style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6), visualDensity: VisualDensity.compact),
                onPressed: _loading
                    ? null
                    : () => setState(() {
                          _step = 0;
                          _error = null;
                        }),
                child: const Text('Change', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          if (_devOtpHint != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: PartzzoColors.accent.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.developer_mode, size: 16, color: PartzzoColors.accent),
                  const SizedBox(width: 6),
                  Text('Dev Reset Code: $_devOtpHint', style: const TextStyle(fontWeight: FontWeight.bold, color: PartzzoColors.accent, fontSize: 13)),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          _buildErrorBanner(),
          TextFormField(
            controller: _otpCtrl,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, letterSpacing: 8, fontWeight: FontWeight.bold),
            decoration: InputDecoration(
              labelText: '6-Digit Verification Code',
              counterText: '',
              prefixIcon: const Icon(Icons.pin_outlined),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            validator: (v) => (v == null || v.trim().length != 6) ? 'Enter the 6-digit code' : null,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: (_loading || _resendSeconds > 0) ? null : () => _requestCode(isResend: true),
              child: Text(_resendSeconds > 0 ? 'Resend code in ${_resendSeconds}s' : 'Resend Code', style: const TextStyle(fontSize: 12)),
            ),
          ),
          const SizedBox(height: 4),
          TextFormField(
            controller: _passCtrl,
            obscureText: _obscurePass,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'New Password',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                icon: Icon(_obscurePass ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _obscurePass = !_obscurePass),
              ),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            validator: (v) => (v == null || v.length < 8) ? 'Password must be at least 8 characters' : null,
          ),
          if (_passCtrl.text.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: strength,
                      minHeight: 5,
                      backgroundColor: Colors.grey.shade200,
                      valueColor: AlwaysStoppedAnimation<Color>(strengthColor),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(strengthLabel, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: strengthColor)),
              ],
            ),
          ],
          const SizedBox(height: 14),
          TextFormField(
            controller: _confirmPassCtrl,
            obscureText: _obscureConfirm,
            decoration: InputDecoration(
              labelText: 'Confirm New Password',
              prefixIcon: const Icon(Icons.lock_person_outlined),
              suffixIcon: IconButton(
                icon: Icon(_obscureConfirm ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
              ),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            validator: (v) => (v != _passCtrl.text) ? 'Passwords do not match' : null,
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 50,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: PartzzoColors.accent,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _loading ? null : _confirmReset,
              child: _loading
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Update Password', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuccess() {
    return Column(
      key: const ValueKey('step3'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              color: PartzzoColors.success.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.check_circle_rounded, size: 46, color: PartzzoColors.success),
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          'Password Updated!',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Text(
          'Your password has been reset securely. You can now sign in with your new credentials.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13.5, color: Colors.grey.shade600, height: 1.45),
        ),
        const SizedBox(height: 24),
        SizedBox(
          height: 50,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: PartzzoColors.accent,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.login),
            label: const Text('Back to Sign In', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 360;
    return Scaffold(
      appBar: AppBar(title: const Text('Account Recovery')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(compact ? 14 : 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                elevation: 2,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                child: Padding(
                  padding: EdgeInsets.all(compact ? 18 : 26),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildStepper(),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 280),
                        child: _step == 0
                            ? _buildStep1()
                            : _step == 1
                                ? _buildStep2()
                                : _buildSuccess(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
