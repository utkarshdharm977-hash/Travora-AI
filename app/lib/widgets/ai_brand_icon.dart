import 'dart:math' as math;
import 'package:flutter/material.dart';

bool _isTestBinding() {
  return WidgetsBinding.instance.runtimeType
      .toString()
      .contains('TestWidgetsFlutterBinding');
}

/// Flipkart "Ask AI" style swirling multi-color vortex/starburst icon.
class FlipkartStyleAiIcon extends StatelessWidget {
  const FlipkartStyleAiIcon({
    super.key,
    this.size = 24,
    this.useDarkContrast = false,
  });

  final double size;
  final bool useDarkContrast;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _FlipkartAiVortexPainter(useDarkContrast: useDarkContrast),
      ),
    );
  }
}

/// Continuously slowly rotating wrapper around [FlipkartStyleAiIcon].
class RotatingFlipkartAiIcon extends StatefulWidget {
  const RotatingFlipkartAiIcon({
    super.key,
    this.size = 24,
    this.useDarkContrast = false,
    this.period = const Duration(seconds: 8),
    this.animate,
  });

  final double size;
  final bool useDarkContrast;
  final Duration period;
  final bool? animate;

  @override
  State<RotatingFlipkartAiIcon> createState() => _RotatingFlipkartAiIconState();
}

class _RotatingFlipkartAiIconState extends State<RotatingFlipkartAiIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  bool get _shouldAnimate => widget.animate ?? !_isTestBinding();

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.period,
    );
    if (_shouldAnimate) {
      _controller.repeat();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_shouldAnimate || MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return Transform.rotate(
            angle: _controller.value * 2 * math.pi,
            child: child,
          );
        },
        child: FlipkartStyleAiIcon(
          size: widget.size,
          useDarkContrast: widget.useDarkContrast,
        ),
      ),
    );
  }
}

class _FlipkartAiVortexPainter extends CustomPainter {
  const _FlipkartAiVortexPainter({required this.useDarkContrast});
  final bool useDarkContrast;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2;

    final rect = Rect.fromCircle(center: center, radius: radius);
    final gradient = LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: useDarkContrast
          ? const [
              Color(0xFF1D4ED8),
              Color(0xFF6D28D9),
              Color(0xFFDB2777),
              Color(0xFFF97316),
            ]
          : const [
              Color(0xFF3B82F6),
              Color(0xFF8B5CF6),
              Color(0xFFEC4899),
              Color(0xFFFF7A45),
            ],
      stops: const [0.0, 0.36, 0.68, 1.0],
    );

    final paint = Paint()
      ..shader = gradient.createShader(rect)
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    const armCount = 6;
    final innerR = radius * 0.24;
    final outerR = radius * 0.90;

    for (var i = 0; i < armCount; i++) {
      final baseAngle = (i * 2 * math.pi) / armCount - math.pi / 2;
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(baseAngle);

      final path = Path()
        ..moveTo(innerR * 0.12, -innerR)
        ..cubicTo(
          radius * 0.34,
          -radius * 0.62,
          radius * 0.32,
          -outerR * 0.96,
          radius * 0.08,
          -outerR,
        )
        ..arcToPoint(
          Offset(-radius * 0.05, -outerR * 0.94),
          radius: Radius.circular(radius * 0.075),
          clockwise: false,
        )
        ..cubicTo(
          radius * 0.14,
          -outerR * 0.72,
          radius * 0.14,
          -radius * 0.42,
          -innerR * 0.16,
          -innerR * 0.94,
        )
        ..arcToPoint(
          Offset(innerR * 0.12, -innerR),
          radius: Radius.circular(radius * 0.07),
          clockwise: false,
        )
        ..close();

      canvas.drawPath(path, paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _FlipkartAiVortexPainter oldDelegate) {
    return oldDelegate.useDarkContrast != useDarkContrast;
  }
}

/// Circular glowing aurora orb matching the Flipkart floating AI button,
/// with a smooth slow clockwise rotation on the central swirl icon.
class FlipkartStyleAiOrb extends StatefulWidget {
  const FlipkartStyleAiOrb({
    super.key,
    this.size = 58,
    this.active = false,
    this.animate,
  });

  final double size;
  final bool active;
  final bool? animate;

  @override
  State<FlipkartStyleAiOrb> createState() => _FlipkartStyleAiOrbState();
}

class _FlipkartStyleAiOrbState extends State<FlipkartStyleAiOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  bool get _shouldAnimate => widget.animate ?? !_isTestBinding();

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
    );
    if (_shouldAnimate) {
      _controller.repeat();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_shouldAnimate || MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      width: widget.size,
      height: widget.size,
      padding: EdgeInsets.all(widget.size * 0.055),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: Border.all(
          color: widget.active ? const Color(0xFF7C3AED) : const Color(0xFFE5E7EB),
          width: widget.active ? 2.0 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF7C3AED).withValues(alpha: widget.active ? 0.34 : 0.18),
            blurRadius: widget.active ? 18 : 12,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: const Color(0xFFFB7185).withValues(alpha: widget.active ? 0.24 : 0.12),
            blurRadius: 14,
            offset: const Offset(2, 4),
          ),
        ],
      ),
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            final angle = _controller.value * 2 * math.pi;
            return Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: SweepGradient(
                  center: Alignment.center,
                  startAngle: 0,
                  transform: GradientRotation(-angle * 0.5),
                  colors: widget.active
                      ? const [
                          Color(0xFFC4B5FD),
                          Color(0xFFF9A8D4),
                          Color(0xFFFDBA74),
                          Color(0xFF93C5FD),
                          Color(0xFFC4B5FD),
                        ]
                      : const [
                          Color(0xFFE0E7FF),
                          Color(0xFFFCE7F3),
                          Color(0xFFFFEDD5),
                          Color(0xFFDBEAFE),
                          Color(0xFFE0E7FF),
                        ],
                ),
              ),
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Colors.white.withValues(alpha: 0.92),
                      Colors.white.withValues(alpha: 0.45),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.55, 1.0],
                  ),
                ),
                alignment: Alignment.center,
                child: Transform.rotate(
                  angle: angle,
                  child: child,
                ),
              ),
            );
          },
          child: FlipkartStyleAiIcon(
            size: widget.size * 0.52,
            useDarkContrast: true,
          ),
        ),
      ),
    );
  }
}
