import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';

/// Cinematic multi-layered animated alpine mountain hero backdrop.
///
/// Renders 3D-faceted sunlit/shadowed peaks, snow-dusted distant summits,
/// procedural pine forest ridgelines, volumetric sunbeams, Z-layered drifting
/// clouds and mist, actively flapping birds, and swaying foreground foliage.
class AnimatedMountainHero extends StatefulWidget {
  const AnimatedMountainHero({super.key});

  @override
  State<AnimatedMountainHero> createState() => _AnimatedMountainHeroState();
}

class _AnimatedMountainHeroState extends State<AnimatedMountainHero>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
    )..repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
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
        builder: (context, _) {
          return CustomPaint(
            painter: _AlpineHeroPainter(progress: _controller.value),
            size: Size.infinite,
          );
        },
      ),
    );
  }
}

class _AlpineHeroPainter extends CustomPainter {
  const _AlpineHeroPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final theta = progress * math.pi * 2;

    // 1. Atmospheric alabaster-to-golden-mist sky
    final fullRect = Offset.zero & size;
    final skyPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFFF6F7F4),
          Color(0xFFF2F1E8),
          Color(0xFFE3EBE0),
          Color(0xFFD2DFD1),
        ],
        stops: [0.0, 0.35, 0.72, 1.0],
      ).createShader(fullRect);
    canvas.drawRect(fullRect, skyPaint);

    // 2. Breathing golden morning sun & volumetric god-rays behind right summit
    final sunPulse = math.sin(theta);
    final sunCenter = Offset(
      w * 0.80 + math.cos(theta) * 4,
      h * 0.29 + sunPulse * 3,
    );
    _drawSunAndGodRays(canvas, w, h, sunCenter, theta, sunPulse);

    // 3. Far slow-drifting high-altitude clouds (behind peaks)
    _drawCloud(
      canvas,
      center: Offset(_wrapX(progress + 0.10, w + 180) - 90, h * 0.22),
      scale: 0.92,
      alpha: 0.62,
    );
    _drawCloud(
      canvas,
      center: Offset(_wrapX(progress + 0.58, w + 200) - 100, h * 0.32),
      scale: 0.72,
      alpha: 0.45,
    );

    // 4. LAYER 1: Distant snow-kissed alpine summits (subtle parallax)
    final p1x = math.sin(theta) * 5;
    final p1y = math.cos(theta) * 1.8;
    _drawDistantAlpineRange(canvas, w, h, dx: p1x, dy: p1y);

    // 5. Mid-altitude cloud ribbon weaving IN FRONT of distant peaks
    _drawCloud(
      canvas,
      center: Offset(_wrapX(progress * 2.0 + 0.32, w + 220) - 110, h * 0.42),
      scale: 1.05,
      alpha: 0.34,
    );

    // 6. Actively flapping birds soaring in the valley sky
    _drawFlockOfBirds(canvas, w, h, progress, theta);

    // 7. LAYER 2: Mid-back sculpted 3D faceted mountain range
    final p2x = math.sin(theta + 0.9) * 8;
    final p2y = math.sin(theta + 0.4) * 2.2;
    _drawFacetedMidRange(canvas, w, h, dx: p2x, dy: p2y);

    // 8. Volumetric valley mist drifting between Layer 2 & Layer 3
    _drawMistBand(
      canvas,
      w: w,
      baseY: h * 0.63,
      amplitude: 7,
      phase: theta * 2,
      thickness: 36,
      alpha: 0.38,
    );

    // 9. LAYER 3: Fore-mid pine-crowned sage ridge with 3D sunlit/shaded faces
    final p3x = math.cos(theta + 0.3) * 10;
    final p3y = math.cos(theta + 1.1) * 2.4;
    _drawPineForeRidge(canvas, w, h, dx: p3x, dy: p3y, theta: theta);

    // 10. Lower valley mist + shimmering water/sunlight glints
    _drawMistBand(
      canvas,
      w: w,
      baseY: h * 0.75,
      amplitude: 5,
      phase: -theta * 2 + 1.2,
      thickness: 30,
      alpha: 0.32,
    );

    // 11. LAYER 4: Foreground rolling botanical slope & swaying pine/foliage
    final p4x = math.sin(theta + 1.9) * 12;
    _drawForegroundSlope(canvas, w, h, dx: p4x, theta: theta);

    // 12. Floating warm sunlight motes
    _drawSunlightMotes(canvas, w, h, theta);

    // 13. Seamless top & bottom alabaster fade so typography & search bar stay crisp
    final edgeFade = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          AppColors.bg.withValues(alpha: 0.72),
          AppColors.bg.withValues(alpha: 0.14),
          Colors.transparent,
          AppColors.bg.withValues(alpha: 0.82),
          AppColors.bg,
        ],
        stops: const [0.0, 0.24, 0.64, 0.89, 1.0],
      ).createShader(fullRect);
    canvas.drawRect(fullRect, edgeFade);
  }

  double _wrapX(double t, double span) {
    final norm = t - t.floorToDouble();
    return norm * span;
  }

  void _drawSunAndGodRays(
    Canvas canvas,
    double w,
    double h,
    Offset sunCenter,
    double theta,
    double sunPulse,
  ) {
    // Soft radial sun aura
    final auraRadius = w * (0.38 + 0.025 * sunPulse);
    final auraPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFFFF8DF).withValues(alpha: 0.92),
          const Color(0xFFF6ECD0).withValues(alpha: 0.45),
          const Color(0xFFE7EFE5).withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.42, 1.0],
      ).createShader(Rect.fromCircle(center: sunCenter, radius: auraRadius));
    canvas.drawCircle(sunCenter, auraRadius, auraPaint);

    // Volumetric diagonal god-rays fanning down-left into the valley
    const rays = [
      (angle: 2.32, spread: 0.13, len: 260.0, phase: 0.0, alpha: 0.16),
      (angle: 2.55, spread: 0.10, len: 230.0, phase: 1.6, alpha: 0.12),
      (angle: 2.08, spread: 0.09, len: 210.0, phase: 3.1, alpha: 0.11),
    ];

    for (final r in rays) {
      final shimmer = 0.75 + 0.25 * math.sin(theta * 2 + r.phase);
      final a1 = r.angle - r.spread * 0.5 + math.sin(theta + r.phase) * 0.025;
      final a2 = r.angle + r.spread * 0.5 + math.sin(theta + r.phase) * 0.025;

      final p1 = sunCenter + Offset(math.cos(a1) * r.len, math.sin(a1) * r.len);
      final p2 = sunCenter + Offset(math.cos(a2) * r.len, math.sin(a2) * r.len);

      final rayPath = Path()
        ..moveTo(sunCenter.dx, sunCenter.dy)
        ..lineTo(p1.dx, p1.dy)
        ..lineTo(p2.dx, p2.dy)
        ..close();

      final rayPaint = Paint()
        ..shader = RadialGradient(
          center: Alignment.center,
          colors: [
            const Color(0xFFFFFAE8).withValues(alpha: r.alpha * shimmer),
            const Color(0xFFFFF8E2).withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: sunCenter, radius: r.len));
      canvas.drawPath(rayPath, rayPaint);
    }

    // Crisp sun disc
    canvas.drawCircle(
      sunCenter,
      19 + 1.5 * sunPulse,
      Paint()..color = const Color(0xFFFFFCF0).withValues(alpha: 0.90),
    );
  }

  void _drawCloud(
    Canvas canvas, {
    required Offset center,
    required double scale,
    required double alpha,
  }) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: alpha)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(scale);
    canvas.drawOval(const Rect.fromLTWH(-52, -9, 104, 22), paint);
    canvas.drawCircle(const Offset(-20, -8), 16, paint);
    canvas.drawCircle(const Offset(6, -13), 21, paint);
    canvas.drawCircle(const Offset(30, -6), 14, paint);
    canvas.restore();
  }

  void _drawDistantAlpineRange(
    Canvas canvas,
    double w,
    double h, {
    required double dx,
    required double dy,
  }) {
    // High Himalayan ridge line peaking on right-center & far-right
    final ridge = [
      Offset(-24 + dx, h * 0.57 + dy),
      Offset(w * 0.16 + dx, h * 0.51 + dy),
      Offset(w * 0.30 + dx, h * 0.56 + dy),
      Offset(w * 0.50 + dx, h * 0.41 + dy), // Secondary peak
      Offset(w * 0.62 + dx, h * 0.48 + dy),
      Offset(w * 0.77 + dx, h * 0.30 + dy), // Tallest summit
      Offset(w * 0.92 + dx, h * 0.42 + dy),
      Offset(w + 24 + dx, h * 0.37 + dy),
    ];

    final path = Path()..moveTo(ridge.first.dx, ridge.first.dy);
    for (int i = 1; i < ridge.length; i++) {
      path.lineTo(ridge[i].dx, ridge[i].dy);
    }
    path
      ..lineTo(w + 30, h)
      ..lineTo(-30, h)
      ..close();

    final basePaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFC7D7C7), Color(0xFFE3ECE2)],
      ).createShader(Rect.fromLTWH(0, h * 0.30, w, h * 0.70));
    canvas.drawPath(path, basePaint);

    // Sunlit right/upper ridge facets + snow-dusted summit caps
    void drawHighlightFacet(Offset peak, Offset sunlitShoulder, Offset valleyMid) {
      final facet = Path()
        ..moveTo(peak.dx, peak.dy)
        ..lineTo(sunlitShoulder.dx, sunlitShoulder.dy)
        ..lineTo(valleyMid.dx, valleyMid.dy)
        ..close();
      canvas.drawPath(
        facet,
        Paint()..color = const Color(0xFFF6F9F3).withValues(alpha: 0.65),
      );
    }

    // Main tallest summit snow-cap
    final mainPeak = ridge[5];
    drawHighlightFacet(
      mainPeak,
      Offset(mainPeak.dx + w * 0.06, mainPeak.dy + h * 0.06),
      Offset(mainPeak.dx + w * 0.01, mainPeak.dy + h * 0.085),
    );
    // Secondary summit highlight
    final secPeak = ridge[3];
    drawHighlightFacet(
      secPeak,
      Offset(secPeak.dx + w * 0.045, secPeak.dy + h * 0.045),
      Offset(secPeak.dx + w * 0.005, secPeak.dy + h * 0.062),
    );

    // Left shadow faces for 3D sculpted volume
    final shadow1 = Path()
      ..moveTo(ridge[5].dx, ridge[5].dy)
      ..lineTo(ridge[4].dx, ridge[4].dy)
      ..lineTo(ridge[5].dx - w * 0.02, h * 0.65)
      ..close();
    canvas.drawPath(
      shadow1,
      Paint()..color = const Color(0xFF9EB5A0).withValues(alpha: 0.32),
    );
  }

  void _drawFacetedMidRange(
    Canvas canvas,
    double w,
    double h, {
    required double dx,
    required double dy,
  }) {
    final ridge = [
      Offset(-24 + dx, h * 0.64 + dy),
      Offset(w * 0.14 + dx, h * 0.56 + dy),
      Offset(w * 0.34 + dx, h * 0.64 + dy),
      Offset(w * 0.55 + dx, h * 0.49 + dy),
      Offset(w * 0.72 + dx, h * 0.57 + dy),
      Offset(w * 0.89 + dx, h * 0.43 + dy),
      Offset(w + 24 + dx, h * 0.49 + dy),
    ];

    final path = Path()..moveTo(ridge.first.dx, ridge.first.dy);
    for (int i = 1; i < ridge.length; i++) {
      path.lineTo(ridge[i].dx, ridge[i].dy);
    }
    path
      ..lineTo(w + 30, h)
      ..lineTo(-30, h)
      ..close();

    final fillPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFA2BA9F), Color(0xFFC8D7C6)],
      ).createShader(Rect.fromLTWH(0, h * 0.42, w, h * 0.58));
    canvas.drawPath(path, fillPaint);

    // Shadowed left slopes & sunlit right faces (since sun is upper-right)
    final shadowPaint = Paint()
      ..color = const Color(0xFF7B987D).withValues(alpha: 0.38);
    final lightPaint = Paint()
      ..color = const Color(0xFFDFE9DC).withValues(alpha: 0.42);

    // Peak at index 3
    canvas.drawPath(
      Path()
        ..moveTo(ridge[3].dx, ridge[3].dy)
        ..lineTo(ridge[2].dx, ridge[2].dy)
        ..lineTo(ridge[3].dx - w * 0.02, h * 0.76)
        ..close(),
      shadowPaint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(ridge[3].dx, ridge[3].dy)
        ..lineTo(ridge[4].dx, ridge[4].dy)
        ..lineTo(ridge[3].dx + w * 0.01, h * 0.74)
        ..close(),
      lightPaint,
    );

    // Peak at index 5
    canvas.drawPath(
      Path()
        ..moveTo(ridge[5].dx, ridge[5].dy)
        ..lineTo(ridge[4].dx, ridge[4].dy)
        ..lineTo(ridge[5].dx - w * 0.02, h * 0.78)
        ..close(),
      shadowPaint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(ridge[5].dx, ridge[5].dy)
        ..lineTo(ridge[6].dx, ridge[6].dy)
        ..lineTo(ridge[5].dx + w * 0.01, h * 0.76)
        ..close(),
      lightPaint,
    );
  }

  void _drawPineForeRidge(
    Canvas canvas,
    double w,
    double h, {
    required double dx,
    required double dy,
    required double theta,
  }) {
    final pts = [
      Offset(-24 + dx, h * 0.70 + dy),
      Offset(w * 0.18 + dx, h * 0.74 + dy),
      Offset(w * 0.44 + dx, h * 0.62 + dy),
      Offset(w * 0.66 + dx, h * 0.67 + dy),
      Offset(w * 0.87 + dx, h * 0.56 + dy),
      Offset(w + 24 + dx, h * 0.60 + dy),
    ];

    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (int i = 0; i < pts.length - 1; i++) {
      final mid = Offset((pts[i].dx + pts[i + 1].dx) / 2, (pts[i].dy + pts[i + 1].dy) / 2);
      path.quadraticBezierTo(pts[i].dx, pts[i].dy, mid.dx, mid.dy);
    }
    path
      ..lineTo(pts.last.dx, pts.last.dy)
      ..lineTo(w + 30, h)
      ..lineTo(-30, h)
      ..close();

    final paint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF7B977D), Color(0xFFA7BAA7)],
      ).createShader(Rect.fromLTWH(0, h * 0.55, w, h * 0.45));
    canvas.drawPath(path, paint);

    // Procedural pine trees along the ridge crest
    final treePaint = Paint()..color = const Color(0xFF69866B);
    final treeSpecs = [
      (x: w * 0.39 + dx, y: h * 0.65 + dy, height: 15.0),
      (x: w * 0.43 + dx, y: h * 0.63 + dy, height: 18.0),
      (x: w * 0.47 + dx, y: h * 0.64 + dy, height: 14.0),
      (x: w * 0.82 + dx, y: h * 0.58 + dy, height: 16.0),
      (x: w * 0.86 + dx, y: h * 0.565 + dy, height: 21.0),
      (x: w * 0.90 + dx, y: h * 0.575 + dy, height: 15.0),
      (x: w * 0.94 + dx, y: h * 0.59 + dy, height: 17.0),
    ];
    for (int i = 0; i < treeSpecs.length; i++) {
      final t = treeSpecs[i];
      final sway = math.sin(theta * 2 + i * 0.7) * 1.1;
      _drawPineTree(canvas, base: Offset(t.x, t.y + 4), height: t.height, sway: sway, paint: treePaint);
    }
  }

  void _drawForegroundSlope(
    Canvas canvas,
    double w,
    double h, {
    required double dx,
    required double theta,
  }) {
    final pts = [
      Offset(-24 + dx, h * 0.81),
      Offset(w * 0.16 + dx, h * 0.77),
      Offset(w * 0.42 + dx, h * 0.82),
      Offset(w * 0.72 + dx, h * 0.72),
      Offset(w * 0.94 + dx, h * 0.67),
      Offset(w + 24 + dx, h * 0.70),
    ];

    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (int i = 0; i < pts.length - 1; i++) {
      final mid = Offset((pts[i].dx + pts[i + 1].dx) / 2, (pts[i].dy + pts[i + 1].dy) / 2);
      path.quadraticBezierTo(pts[i].dx, pts[i].dy, mid.dx, mid.dy);
    }
    path
      ..lineTo(pts.last.dx, pts.last.dy)
      ..lineTo(w + 30, h)
      ..lineTo(-30, h)
      ..close();

    final paint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF59785C), Color(0xFF8CA48E)],
      ).createShader(Rect.fromLTWH(0, h * 0.66, w, h * 0.34));
    canvas.drawPath(path, paint);

    // Foreground pine silhouettes on left & right shoulders
    final fgPinePaint = Paint()..color = const Color(0xFF47664A);
    final fgPines = [
      (x: w * 0.06 + dx, y: h * 0.80, height: 24.0),
      (x: w * 0.11 + dx, y: h * 0.785, height: 29.0),
      (x: w * 0.16 + dx, y: h * 0.785, height: 21.0),
      (x: w * 0.88 + dx, y: h * 0.695, height: 26.0),
      (x: w * 0.94 + dx, y: h * 0.68, height: 32.0),
    ];
    for (int i = 0; i < fgPines.length; i++) {
      final p = fgPines[i];
      final sway = math.sin(theta * 2 + i) * 1.4;
      _drawPineTree(canvas, base: Offset(p.x, p.y + 6), height: p.height, sway: sway, paint: fgPinePaint);
    }

    // Swaying botanical sprigs framing bottom corners
    canvas.save();
    canvas.translate(-2, h * 0.90);
    canvas.rotate(math.sin(theta * 2) * 0.055);
    _drawSprig(canvas, flip: false, alpha: 0.65);
    canvas.restore();

    canvas.save();
    canvas.translate(w + 2, h * 0.89);
    canvas.rotate(math.cos(theta * 2 + 0.6) * 0.055);
    _drawSprig(canvas, flip: true, alpha: 0.65);
    canvas.restore();
  }

  void _drawPineTree(
    Canvas canvas, {
    required Offset base,
    required double height,
    required double sway,
    required Paint paint,
  }) {
    final halfW = height * 0.34;
    final tip = Offset(base.dx + sway, base.dy - height);
    final path = Path()
      // Top tier
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(base.dx - halfW * 0.55 + sway * 0.6, base.dy - height * 0.58)
      ..lineTo(base.dx - halfW * 0.28 + sway * 0.5, base.dy - height * 0.58)
      // Mid tier
      ..lineTo(base.dx - halfW * 0.82 + sway * 0.3, base.dy - height * 0.28)
      ..lineTo(base.dx - halfW * 0.45 + sway * 0.25, base.dy - height * 0.28)
      // Bottom tier
      ..lineTo(base.dx - halfW, base.dy)
      ..lineTo(base.dx + halfW, base.dy)
      ..lineTo(base.dx + halfW * 0.45 + sway * 0.25, base.dy - height * 0.28)
      ..lineTo(base.dx + halfW * 0.82 + sway * 0.3, base.dy - height * 0.28)
      ..lineTo(base.dx + halfW * 0.28 + sway * 0.5, base.dy - height * 0.58)
      ..lineTo(base.dx + halfW * 0.55 + sway * 0.6, base.dy - height * 0.58)
      ..close();
    canvas.drawPath(path, paint);
  }

  void _drawMistBand(
    Canvas canvas, {
    required double w,
    required double baseY,
    required double amplitude,
    required double phase,
    required double thickness,
    required double alpha,
  }) {
    final path = Path();
    const steps = 14;
    path.moveTo(-20, baseY + math.sin(phase) * amplitude);
    for (int i = 1; i <= steps; i++) {
      final x = (w + 40) * (i / steps) - 20;
      final y = baseY + math.sin(phase + i * 0.6) * amplitude;
      path.lineTo(x, y);
    }
    for (int i = steps; i >= 0; i--) {
      final x = (w + 40) * (i / steps) - 20;
      final y = baseY + thickness + math.cos(phase + i * 0.5) * (amplitude * 0.65);
      path.lineTo(x, y);
    }
    path.close();

    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white.withValues(alpha: alpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
  }

  /// Renders a flock of birds with lively, physically realistic wing flapping
  /// (high-frequency integer cycles so the 20s loop wraps seamlessly).
  void _drawFlockOfBirds(
    Canvas canvas,
    double w,
    double h,
    double t,
    double theta,
  ) {
    // Integer flapCounts (34-44 cycles per 20s = ~2 flaps/sec) guarantee zero jump at loop seam
    const flock = [
      (offset: 0.08, yFactor: 0.29, size: 8.5, flapCycles: 34, speed: 1.0, alpha: 0.62),
      (offset: 0.14, yFactor: 0.33, size: 6.8, flapCycles: 40, speed: 1.0, alpha: 0.52),
      (offset: 0.19, yFactor: 0.27, size: 5.8, flapCycles: 44, speed: 1.0, alpha: 0.45),
      (offset: 0.56, yFactor: 0.36, size: 7.4, flapCycles: 36, speed: 1.0, alpha: 0.55),
      (offset: 0.62, yFactor: 0.39, size: 5.4, flapCycles: 42, speed: 1.0, alpha: 0.42),
    ];

    for (final b in flock) {
      final bx = _wrapX(t * b.speed + b.offset, w + 90) - 45;
      final wingPhase = theta * b.flapCycles + b.offset * 15;
      final wingStroke = math.sin(wingPhase); // -1 (downstroke) .. +1 (upstroke)

      // Body gently bobs opposite to wing stroke for natural flight physics
      final bodyBob = -wingStroke * (b.size * 0.14);
      final by = h * b.yFactor + math.sin(theta * 2 + b.offset * 9) * 5 + bodyBob;

      // Wings pull slightly inward at extremes of stroke
      final span = b.size * (0.86 + 0.14 * (1 - wingStroke.abs()));
      final tipDrop = wingStroke * (b.size * 0.62);
      final midArch = -b.size * 0.24 + wingStroke * (b.size * 0.36);

      final birdPaint = Paint()
        ..color = AppColors.sageDark.withValues(alpha: b.alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = b.size > 7 ? 1.65 : 1.35
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      final path = Path()
        ..moveTo(bx - span, by - tipDrop)
        ..quadraticBezierTo(bx - span * 0.48, by + midArch, bx, by)
        ..quadraticBezierTo(bx + span * 0.48, by + midArch, bx + span, by - tipDrop);
      canvas.drawPath(path, birdPaint);
    }
  }

  void _drawSunlightMotes(Canvas canvas, double w, double h, double theta) {
    const motes = [
      (x: 0.55, y: 0.45, r: 2.1, phase: 0.3),
      (x: 0.69, y: 0.38, r: 2.7, phase: 1.2),
      (x: 0.83, y: 0.49, r: 1.9, phase: 2.4),
      (x: 0.64, y: 0.58, r: 2.3, phase: 3.1),
      (x: 0.48, y: 0.54, r: 1.7, phase: 4.2),
      (x: 0.89, y: 0.35, r: 2.1, phase: 5.0),
      (x: 0.76, y: 0.64, r: 2.0, phase: 5.8),
    ];

    for (final m in motes) {
      final glow = 0.32 + 0.42 * (0.5 + 0.5 * math.sin(theta * 3 + m.phase));
      final dx = w * m.x + math.sin(theta * 2 + m.phase) * 8;
      final dy = h * m.y + math.cos(theta * 2 + m.phase) * 7;
      canvas.drawCircle(
        Offset(dx, dy),
        m.r,
        Paint()
          ..color = const Color(0xFFFFF8DF).withValues(alpha: glow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.8),
      );
    }
  }

  void _drawSprig(Canvas canvas, {required bool flip, required double alpha}) {
    final dir = flip ? -1.0 : 1.0;
    final stemPaint = Paint()
      ..color = AppColors.sageDark.withValues(alpha: alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round;

    final stemPath = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(dir * 22, -36, dir * 34, -76);
    canvas.drawPath(stemPath, stemPaint);

    final leafPaint = Paint()
      ..color = AppColors.sage.withValues(alpha: alpha * 0.92)
      ..style = PaintingStyle.fill;

    const leaves = [
      (x: 10.0, y: -18.0, angle: -0.65, len: 19.0),
      (x: 16.0, y: -32.0, angle: 0.45, len: 18.0),
      (x: 23.0, y: -47.0, angle: -0.55, len: 16.0),
      (x: 28.0, y: -60.0, angle: 0.35, len: 14.0),
      (x: 34.0, y: -76.0, angle: -0.15, len: 15.0),
    ];

    for (final leaf in leaves) {
      canvas.save();
      canvas.translate(dir * leaf.x, leaf.y);
      canvas.rotate(dir * leaf.angle);
      final p = Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(dir * leaf.len * 0.45, -leaf.len * 0.34, dir * leaf.len, 0)
        ..quadraticBezierTo(dir * leaf.len * 0.45, leaf.len * 0.34, 0, 0)
        ..close();
      canvas.drawPath(p, leafPaint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _AlpineHeroPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
