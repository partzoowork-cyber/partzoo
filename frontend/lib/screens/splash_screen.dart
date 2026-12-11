import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/token_storage.dart';
import '../main.dart';
import '../widgets/common_widgets.dart';
import 'auth/login_screen.dart';

class SplashScreen extends StatefulWidget {
  final Duration duration;
  final bool autoNavigate;

  const SplashScreen({
    super.key,
    this.duration = const Duration(milliseconds: 2400),
    this.autoNavigate = true,
  });

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late final AnimationController _introCtrl;
  late final AnimationController _orbitCtrl;
  late final Animation<double> _logoScale;
  late final Animation<double> _logoOpacity;
  late final Animation<double> _titleOpacity;
  late final Animation<Offset> _titleSlide;
  late final Animation<double> _taglineOpacity;
  late final Animation<double> _progressAnim;

  @override
  void initState() {
    super.initState();

    _introCtrl = AnimationController(vsync: this, duration: widget.duration);
    _orbitCtrl = AnimationController(vsync: this, duration: const Duration(seconds: 12))..repeat();

    _logoScale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.55, end: 1.06).chain(CurveTween(curve: Curves.easeOutCubic)), weight: 55),
      TweenSequenceItem(tween: Tween(begin: 1.06, end: 1.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 45),
    ]).animate(CurvedAnimation(parent: _introCtrl, curve: const Interval(0.0, 0.55)));

    _logoOpacity = CurvedAnimation(parent: _introCtrl, curve: const Interval(0.0, 0.35, curve: Curves.easeOut));

    _titleOpacity = CurvedAnimation(parent: _introCtrl, curve: const Interval(0.28, 0.62, curve: Curves.easeOut));
    _titleSlide = Tween<Offset>(begin: const Offset(0, 0.35), end: Offset.zero)
        .animate(CurvedAnimation(parent: _introCtrl, curve: const Interval(0.28, 0.65, curve: Curves.easeOutCubic)));

    _taglineOpacity = CurvedAnimation(parent: _introCtrl, curve: const Interval(0.48, 0.78, curve: Curves.easeOut));

    _progressAnim = CurvedAnimation(parent: _introCtrl, curve: const Interval(0.15, 0.96, curve: Curves.easeInOutCubic));

    _introCtrl.forward();
    if (widget.autoNavigate) {
      _bootstrapAndNavigate();
    }
  }

  Future<void> _bootstrapAndNavigate() async {
    final results = await Future.wait([
      TokenStorage.getAccessToken(),
      TokenStorage.getRole(),
      Future.delayed(widget.duration),
    ]);
    if (!mounted) return;
    final token = results[0] as String?;
    final role = results[1] as String?;
    final Widget destination = (token != null && token.isNotEmpty && role != null && role.isNotEmpty)
        ? dashboardForRole(role)
        : const LoginScreen();

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (_, _, _) => destination,
        transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _introCtrl.dispose();
    _orbitCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isCompact = size.width < 360 || size.height < 600;
    final ringSize = isCompact ? 156.0 : 204.0;
    final logoSize = isCompact ? 86.0 : 112.0;

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.15),
            radius: 1.15,
            colors: [
              Color(0xFF231C18),
              Color(0xFF141418),
              Color(0xFF0B0B0E),
            ],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Column(
              children: [
                const Spacer(flex: 3),
                // Animated Mechanical Gear & Speedometer Rings + Hero Logo
                SizedBox(
                  width: ringSize,
                  height: ringSize,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Pulsing ambient orange halo
                      AnimatedBuilder(
                        animation: _orbitCtrl,
                        builder: (_, _) {
                          final pulse = 0.88 + 0.12 * math.sin(_orbitCtrl.value * 2 * math.pi * 2);
                          return Transform.scale(
                            scale: pulse,
                            child: Container(
                              width: logoSize * 1.45,
                              height: logoSize * 1.45,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  colors: [
                                    PartzzoColors.accent.withValues(alpha: 0.30),
                                    PartzzoColors.accent.withValues(alpha: 0.0),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      // Outer rotating speedometer tick ring
                      AnimatedBuilder(
                        animation: _orbitCtrl,
                        builder: (_, _) => Transform.rotate(
                          angle: _orbitCtrl.value * 2 * math.pi,
                          child: CustomPaint(
                            size: Size.square(ringSize),
                            painter: _PrecisionRingPainter(
                              color: PartzzoColors.accent.withValues(alpha: 0.45),
                              tickCount: 24,
                              strokeWidth: 2.0,
                            ),
                          ),
                        ),
                      ),
                      // Inner counter-rotating dashed gear arc
                      AnimatedBuilder(
                        animation: _orbitCtrl,
                        builder: (_, _) => Transform.rotate(
                          angle: -_orbitCtrl.value * 2 * math.pi * 1.4,
                          child: CustomPaint(
                            size: Size.square(ringSize * 0.78),
                            painter: _GearArcPainter(color: Colors.white.withValues(alpha: 0.22)),
                          ),
                        ),
                      ),
                      // Hero Logo Card
                      FadeTransition(
                        opacity: _logoOpacity,
                        child: ScaleTransition(
                          scale: _logoScale,
                          child: Container(
                            width: logoSize,
                            height: logoSize,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(color: PartzzoColors.accent.withValues(alpha: 0.8), width: 2),
                              boxShadow: [
                                BoxShadow(
                                  color: PartzzoColors.accent.withValues(alpha: 0.35),
                                  blurRadius: 24,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Image.asset(
                              'assets/logo2.jpeg',
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Container(
                                color: const Color(0xFF1A1A20),
                                child: const Icon(Icons.directions_car_filled, size: 52, color: PartzzoColors.accent),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: isCompact ? 20 : 28),
                // Brand Wordmark
                FadeTransition(
                  opacity: _titleOpacity,
                  child: SlideTransition(
                    position: _titleSlide,
                    child: ShaderMask(
                      shaderCallback: (bounds) => const LinearGradient(
                        colors: [Colors.white, Color(0xFFFFD0B0), PartzzoColors.accent],
                      ).createShader(bounds),
                      child: Text(
                        'PARTZZO',
                        style: TextStyle(
                          fontSize: isCompact ? 30 : 38,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 6,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                // Tagline
                FadeTransition(
                  opacity: _taglineOpacity,
                  child: Text(
                    'GENUINE SPARE PARTS  •  DEALERS  •  WORKSHOPS',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: isCompact ? 10 : 11.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.6,
                      color: Colors.white.withValues(alpha: 0.70),
                    ),
                  ),
                ),
                const Spacer(flex: 3),
                // Sleek animated progress bar
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 220),
                  child: Column(
                    children: [
                      AnimatedBuilder(
                        animation: _progressAnim,
                        builder: (_, _) => ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: _progressAnim.value,
                            minHeight: 4,
                            backgroundColor: Colors.white.withValues(alpha: 0.12),
                            valueColor: const AlwaysStoppedAnimation<Color>(PartzzoColors.accent),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      FadeTransition(
                        opacity: _taglineOpacity,
                        child: Text(
                          'Powering every drive',
                          style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: 0.45), letterSpacing: 0.8),
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(flex: 1),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PrecisionRingPainter extends CustomPainter {
  final Color color;
  final int tickCount;
  final double strokeWidth;

  const _PrecisionRingPainter({required this.color, required this.tickCount, required this.strokeWidth});

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final outerRadius = size.width / 2;
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < tickCount; i++) {
      final angle = (2 * math.pi * i) / tickCount;
      final isMajor = i % 3 == 0;
      final inner = outerRadius - (isMajor ? 11 : 6);
      final p1 = Offset(center.dx + inner * math.cos(angle), center.dy + inner * math.sin(angle));
      final p2 = Offset(center.dx + outerRadius * math.cos(angle), center.dy + outerRadius * math.sin(angle));
      paint.color = isMajor ? color : color.withValues(alpha: 0.35);
      canvas.drawLine(p1, p2, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _PrecisionRingPainter oldDelegate) => false;
}

class _GearArcPainter extends CustomPainter {
  final Color color;
  const _GearArcPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: size.width / 2);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;

    const segments = 4;
    const sweep = math.pi / 3.2;
    for (var i = 0; i < segments; i++) {
      canvas.drawArc(rect, i * (2 * math.pi / segments), sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _GearArcPainter oldDelegate) => false;
}
