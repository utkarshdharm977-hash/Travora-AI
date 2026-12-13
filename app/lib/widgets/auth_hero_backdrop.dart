import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';

/// Handcrafted animated illustrated nature backdrop for [AuthScreen].
///
/// Features smooth organic curved mountains with wavy snow caps, rolling
/// forested hills, cozy round & pine cartoon trees, a drifting striped hot-air
/// balloon, a tiny lakeside camp tent with glowing lantern & curling smoke,
/// a winding river with a gently bobbing sailboat, fluffy clouds, flapping
/// birds, fluttering butterflies, and swaying meadow wildflowers.
class AuthHeroBackdrop extends StatelessWidget {
  const AuthHeroBackdrop({
    super.key,
    required this.entranceProgress,
    required this.modeProgress,
    required this.ambientProgress,
    this.gustProgress = 0.0,
    this.parallaxOffset = Offset.zero,
    required this.child,
  });

  final double entranceProgress;
  final double modeProgress;
  final double ambientProgress;
  final double gustProgress;
  final Offset parallaxOffset;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _IllustratedNaturePainter(
                entrance: entranceProgress.clamp(0.0, 1.0),
                mode: modeProgress.clamp(0.0, 1.0),
                ambient: ambientProgress.clamp(0.0, 1.0),
                gust: gustProgress.clamp(0.0, 1.0),
                parallax: parallaxOffset,
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _IllustratedNaturePainter extends CustomPainter {
  const _IllustratedNaturePainter({
    required this.entrance,
    required this.mode,
    required this.ambient,
    required this.gust,
    required this.parallax,
  });

  final double entrance;
  final double mode;
  final double ambient;
  final double gust;
  final Offset parallax;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final theta = ambient * math.pi * 2;
    final gustWave = math.sin(gust * math.pi);
    final px = parallax.dx.clamp(-1.0, 1.0);
    final py = parallax.dy.clamp(-1.0, 1.0);

    // 1. Warm luminous morning-to-meadow sky canvas
    final skyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color.lerp(const Color(0xFFF3F6EE), const Color(0xFFECEFE9), mode)!,
          Color.lerp(const Color(0xFFFAF0D6), const Color(0xFFF5DFBC), mode)!,
          Color.lerp(const Color(0xFFD5E7D7), const Color(0xFFC4D9CA), mode)!,
          Color.lerp(const Color(0xFFA7C7AC), const Color(0xFF94B69F), mode)!,
          Color.lerp(const Color(0xFFCDE0CA), const Color(0xFFBDD3BF), mode)!,
        ],
        stops: const [0.0, 0.23, 0.45, 0.72, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, skyPaint);

    // 2. Stylized concentric illustrated sun & gentle rays
    final sunPulse = math.sin(theta * 2);
    final sunCenter = Offset(
      w * (0.83 - mode * 0.14) + px * 6 + math.cos(theta) * 3,
      h * (0.115 + mode * 0.025 + (1 - entrance) * 0.04) + py * 4,
    );
    _drawIllustratedSun(canvas, w, sunCenter, theta, sunPulse);

    // 3. Soft sunlit mist bloom behind hero typography
    final haloCenter = Offset(w * (0.18 + mode * 0.10) + px * 4, h * 0.15);
    canvas.drawCircle(
      haloCenter,
      w * 0.50,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.72 * entrance),
            const Color(0xFFEAF2EA).withValues(alpha: 0.25 * entrance),
            Colors.transparent,
          ],
          stops: const [0.0, 0.50, 1.0],
        ).createShader(Rect.fromCircle(center: haloCenter, radius: w * 0.50)),
    );

    // 4. Fluffy illustrated cartoon clouds
    _drawCartoonCloud(
      canvas,
      center: Offset(_wrapX(ambient + 0.08, w + 180) - 90 + px * 5, h * 0.095),
      scale: 0.85,
      alpha: 0.84 * entrance,
    );
    _drawCartoonCloud(
      canvas,
      center: Offset(_wrapX(ambient + 0.48, w + 200) - 100 + px * 8, h * 0.18),
      scale: 0.65,
      alpha: 0.68 * entrance,
    );
    _drawCartoonCloud(
      canvas,
      center: Offset(_wrapX(ambient + 0.78, w + 200) - 100 + px * 4, h * 0.25),
      scale: 0.55,
      alpha: 0.52 * entrance,
    );

    // 5. Self-drawing dotted travel route arc in upper sky
    final routeProgress = Curves.easeOutCubic.transform(
      ((entrance - 0.14) / 0.86).clamp(0.0, 1.0),
    );
    if (routeProgress > 0.01) {
      _drawRouteArc(canvas, w, h, routeProgress, mode, px * 4);
    }

    // 6. Cute drifting striped hot-air balloon
    _drawHotAirBalloon(canvas, w, h, theta, px * 7, py * 3);

    // 7. Flapping cartoon birds in sky
    _drawFlockOfBirds(canvas, w, h, theta);

    // 8. LAYER 1: Smooth rounded illustrated alpine mountains with wavy snow caps
    final rise = (1 - entrance) * 22.0;
    final shift = (mode - 0.5) * 14.0;
    _drawCurvedAlpineRange(
      canvas,
      w,
      h,
      dx: px * 5 + shift * 0.4 + math.sin(theta) * 3,
      dy: rise + py * 2,
    );

    // 9. LAYER 2: Rolling lush green hills + cozy camp tent + swaying round/pine trees
    _drawRollingFoothills(
      canvas,
      w,
      h,
      dx: px * 9 - shift * 0.6 + math.cos(theta) * 4,
      dy: rise * 1.15 + py * 3,
      theta: theta,
      gustWave: gustWave,
    );

    // 10. Winding illustrated river with shimmering ripples & tiny sailboat
    _drawWindingRiverAndBoat(canvas, w, h, theta, mode, px * 11);

    // 11. LAYER 3: Foreground soft botanical valley slopes framing card
    _drawForegroundValley(
      canvas,
      w,
      h,
      dx: px * 13,
      dy: rise * 1.25 + py * 4,
      theta: theta,
      gustWave: gustWave,
    );

    // 12. Soft morning mist band
    _drawMistBand(
      canvas,
      w: w,
      baseY: h * 0.42,
      amplitude: 4,
      phase: theta * 2,
      thickness: 22,
      alpha: 0.34 * entrance,
    );

    // 13. Meadow reeds, scenic valley road + tangent-following camper van, fireflies & butterflies
    _drawMeadowAndReeds(canvas, w, h, dx: px * 14, theta: theta, gustWave: gustWave);
    _drawButterfliesAndParticles(canvas, w, h, theta, gustWave, mode);
  }

  double _wrapX(double t, double span) {
    final norm = t - t.floorToDouble();
    return norm * span;
  }

  void _drawIllustratedSun(
    Canvas canvas,
    double w,
    Offset center,
    double theta,
    double sunPulse,
  ) {
    // Soft outer glow
    final auraR = w * (0.34 + 0.02 * sunPulse);
    canvas.drawCircle(
      center,
      auraR,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Color.lerp(const Color(0xFFFFF6D6), const Color(0xFFFFE4AE), mode)!
                .withValues(alpha: 0.85 * entrance),
            const Color(0xFFF6E7C1).withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: auraR)),
    );

    // Rotating subtle sun rays
    const rays = [
      (angle: 2.22, spread: 0.13, len: 280.0, phase: 0.0, alpha: 0.17),
      (angle: 2.50, spread: 0.10, len: 240.0, phase: 1.5, alpha: 0.13),
      (angle: 1.98, spread: 0.09, len: 220.0, phase: 2.9, alpha: 0.11),
    ];
    for (final r in rays) {
      final shimmer = 0.72 + 0.28 * math.sin(theta * 2 + r.phase);
      final sway = math.sin(theta + r.phase) * 0.025;
      final a1 = r.angle - r.spread * 0.5 + sway;
      final a2 = r.angle + r.spread * 0.5 + sway;
      final p = Path()
        ..moveTo(center.dx, center.dy)
        ..lineTo(center.dx + math.cos(a1) * r.len, center.dy + math.sin(a1) * r.len)
        ..lineTo(center.dx + math.cos(a2) * r.len, center.dy + math.sin(a2) * r.len)
        ..close();
      canvas.drawPath(
        p,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFFFF8DF).withValues(alpha: r.alpha * shimmer * entrance),
              const Color(0xFFFFF8DF).withValues(alpha: 0.0),
            ],
          ).createShader(Rect.fromCircle(center: center, radius: r.len)),
      );
    }

    // Concentric illustrated sun halos
    canvas.drawCircle(
      center,
      26 + 1.8 * sunPulse,
      Paint()..color = const Color(0xFFFFF3CC).withValues(alpha: 0.45 * entrance),
    );
    canvas.drawCircle(
      center,
      20 + 1.2 * sunPulse,
      Paint()..color = const Color(0xFFFFF8E2).withValues(alpha: 0.72 * entrance),
    );
    canvas.drawCircle(
      center,
      14.5 + 0.8 * sunPulse,
      Paint()..color = const Color(0xFFFFFDF4).withValues(alpha: 0.96 * entrance),
    );
  }

  void _drawCartoonCloud(
    Canvas canvas, {
    required Offset center,
    required double scale,
    required double alpha,
  }) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(scale);

    // Subtle soft bottom shadow puff
    final shadowPaint = Paint()
      ..color = const Color(0xFFDCE7DE).withValues(alpha: alpha * 0.65);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-44, -2, 88, 20),
        const Radius.circular(10),
      ),
      shadowPaint,
    );

    // Crisp fluffy cream-white cartoon cloud puffs
    final cloudPaint = Paint()..color = Colors.white.withValues(alpha: alpha);
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-44, -5, 88, 20),
          const Radius.circular(10),
        ),
      )
      ..addOval(Rect.fromCircle(center: const Offset(-20, -4), radius: 14))
      ..addOval(Rect.fromCircle(center: const Offset(2, -10), radius: 19))
      ..addOval(Rect.fromCircle(center: const Offset(23, -3), radius: 13));
    canvas.drawPath(path, cloudPaint);
    canvas.restore();
  }

  void _drawHotAirBalloon(
    Canvas canvas,
    double w,
    double h,
    double theta,
    double dx,
    double dy,
  ) {
    final bx = _wrapX(ambient + 0.72, w + 90) - 45 + dx;
    final by = h * 0.255 + math.sin(theta * 2) * 4.5 + dy;
    final tilt = math.sin(theta) * 0.045;

    canvas.save();
    canvas.translate(bx, by);
    canvas.rotate(tilt);
    canvas.scale(0.92 * entrance.clamp(0.4, 1.0));

    // Balloon envelope (rounded teardrop silhouette)
    final envPath = Path()
      ..moveTo(0, -16)
      ..cubicTo(14, -16, 15, -1, 6, 9)
      ..lineTo(-6, 9)
      ..cubicTo(-15, -1, -14, -16, 0, -16)
      ..close();

    canvas.save();
    canvas.clipPath(envPath);
    // Base warm cream-gold fill
    canvas.drawRect(
      const Rect.fromLTWH(-16, -18, 32, 30),
      Paint()..color = const Color(0xFFF3C66E).withValues(alpha: 0.92),
    );
    // Terracotta-coral side stripes
    canvas.drawPath(
      Path()
        ..moveTo(-14, -18)
        ..quadraticBezierTo(-9, -4, -5, 11)
        ..lineTo(-10, 11)
        ..quadraticBezierTo(-15, -4, -16, -18)
        ..close(),
      Paint()..color = const Color(0xFFD97254).withValues(alpha: 0.90),
    );
    canvas.drawPath(
      Path()
        ..moveTo(14, -18)
        ..quadraticBezierTo(9, -4, 5, 11)
        ..lineTo(10, 11)
        ..quadraticBezierTo(15, -4, 16, -18)
        ..close(),
      Paint()..color = const Color(0xFFD97254).withValues(alpha: 0.90),
    );
    // Center sage stripe
    canvas.drawPath(
      Path()
        ..moveTo(-3.8, -18)
        ..lineTo(3.8, -18)
        ..lineTo(2.4, 11)
        ..lineTo(-2.4, 11)
        ..close(),
      Paint()..color = AppColors.sage.withValues(alpha: 0.92),
    );
    canvas.restore();

    // Soft outline around balloon
    canvas.drawPath(
      envPath,
      Paint()
        ..color = AppColors.sageDark.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // Rigging cords
    final cordPaint = Paint()
      ..color = const Color(0xFF6B5A48).withValues(alpha: 0.75)
      ..strokeWidth = 0.9;
    canvas.drawLine(const Offset(-4, 9), const Offset(-2.8, 14), cordPaint);
    canvas.drawLine(const Offset(4, 9), const Offset(2.8, 14), cordPaint);

    // Tiny woven basket
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-4, 14, 8, 5.5),
        const Radius.circular(1.8),
      ),
      Paint()..color = const Color(0xFF9C6E44),
    );

    canvas.restore();
  }

  /// Smooth, organic curved alpine mountains with wavy rounded snow caps.
  void _drawCurvedAlpineRange(
    Canvas canvas,
    double w,
    double h, {
    required double dx,
    required double dy,
  }) {
    final baseY = h * 0.335 + dy;

    // Back gentle misty mountain silhouette (curved Bezier peaks, no harsh triangles)
    final backPath = Path()
      ..moveTo(-30 + dx * 0.6, baseY + 55)
      ..cubicTo(
        w * 0.04 + dx * 0.6, baseY - h * 0.03,
        w * 0.14 + dx * 0.6, baseY - h * 0.075,
        w * 0.23 + dx * 0.6, baseY - h * 0.04,
      )
      ..cubicTo(
        w * 0.32 + dx * 0.6, baseY - h * 0.005,
        w * 0.42 + dx * 0.6, baseY - h * 0.095,
        w * 0.52 + dx * 0.6, baseY - h * 0.055,
      )
      ..cubicTo(
        w * 0.64 + dx * 0.6, baseY - h * 0.015,
        w * 0.76 + dx * 0.6, baseY - h * 0.11,
        w * 0.87 + dx * 0.6, baseY - h * 0.055,
      )
      ..quadraticBezierTo(w * 0.96 + dx * 0.6, baseY - h * 0.02, w + 30, baseY + 10)
      ..lineTo(w + 30, baseY + 80)
      ..lineTo(-30, baseY + 80)
      ..close();

    canvas.drawPath(
      backPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(const Color(0xFF8AA898), const Color(0xFF7B988D), mode)!
                .withValues(alpha: 0.86 * entrance),
            const Color(0xFFB7CEBD).withValues(alpha: 0.65 * entrance),
          ],
        ).createShader(Rect.fromLTWH(0, baseY - h * 0.12, w, h * 0.20)),
    );

    // Main curved alpine twin peaks with stylized wavy snow caps
    _drawRoundedSnowPeak(
      canvas,
      peak: Offset(w * 0.48 + dx, baseY - h * 0.088),
      leftFoot: Offset(w * 0.20 + dx, baseY + 25),
      rightFoot: Offset(w * 0.76 + dx, baseY + 25),
      bodyTop: Color.lerp(const Color(0xFF6A9276), const Color(0xFF5D8169), mode)!
          .withValues(alpha: 0.94 * entrance),
      bodyBottom: const Color(0xFF93B39B).withValues(alpha: 0.86 * entrance),
      snowAlpha: 0.74 * entrance,
      snowDepth: 26,
    );

    _drawRoundedSnowPeak(
      canvas,
      peak: Offset(w * 0.84 + dx, baseY - h * 0.072),
      leftFoot: Offset(w * 0.60 + dx, baseY + 28),
      rightFoot: Offset(w * 1.12 + dx, baseY + 28),
      bodyTop: Color.lerp(const Color(0xFF5E866B), const Color(0xFF527760), mode)!
          .withValues(alpha: 0.95 * entrance),
      bodyBottom: const Color(0xFF88AA91).withValues(alpha: 0.86 * entrance),
      snowAlpha: 0.68 * entrance,
      snowDepth: 22,
    );

    _drawRoundedSnowPeak(
      canvas,
      peak: Offset(w * 0.14 + dx, baseY - h * 0.056),
      leftFoot: Offset(-w * 0.12 + dx, baseY + 28),
      rightFoot: Offset(w * 0.38 + dx, baseY + 28),
      bodyTop: Color.lerp(const Color(0xFF658E72), const Color(0xFF597D66), mode)!
          .withValues(alpha: 0.92 * entrance),
      bodyBottom: const Color(0xFF8FB097).withValues(alpha: 0.84 * entrance),
      snowAlpha: 0.64 * entrance,
      snowDepth: 19,
    );
  }

  void _drawRoundedSnowPeak(
    Canvas canvas, {
    required Offset peak,
    required Offset leftFoot,
    required Offset rightFoot,
    required Color bodyTop,
    required Color bodyBottom,
    required double snowAlpha,
    required double snowDepth,
  }) {
    final peakPath = Path()
      ..moveTo(leftFoot.dx, leftFoot.dy)
      ..quadraticBezierTo(
        (leftFoot.dx + peak.dx) * 0.50,
        (leftFoot.dy + peak.dy) * 0.56,
        peak.dx - 10,
        peak.dy + 3,
      )
      ..quadraticBezierTo(peak.dx, peak.dy - 3, peak.dx + 10, peak.dy + 3)
      ..quadraticBezierTo(
        (peak.dx + rightFoot.dx) * 0.50,
        (peak.dy + rightFoot.dy) * 0.56,
        rightFoot.dx,
        rightFoot.dy,
      )
      ..close();

    canvas.drawPath(
      peakPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [bodyTop, bodyBottom],
        ).createShader(
          Rect.fromLTRB(leftFoot.dx, peak.dy - 4, rightFoot.dx, leftFoot.dy),
        ),
    );

    // Clip stylized wavy snow cap + subtle sunlit/shaded shoulder inside peak
    canvas.save();
    canvas.clipPath(peakPath);

    // Sunlit warm left slope highlight
    canvas.drawPath(
      Path()
        ..moveTo(peak.dx, peak.dy - 4)
        ..lineTo(leftFoot.dx, leftFoot.dy)
        ..lineTo(peak.dx + 4, leftFoot.dy)
        ..close(),
      Paint()..color = const Color(0xFFAEC7AE).withValues(alpha: 0.25 * entrance),
    );

    // Wavy cartoon snow cap
    final sy = peak.dy + snowDepth;
    final snowCap = Path()
      ..moveTo(peak.dx - 70, peak.dy - 10)
      ..lineTo(peak.dx + 70, peak.dy - 10)
      ..lineTo(peak.dx + 70, sy)
      ..quadraticBezierTo(peak.dx + 24, sy - 7, peak.dx + 12, sy + 3)
      ..quadraticBezierTo(peak.dx, sy + 10, peak.dx - 11, sy + 1)
      ..quadraticBezierTo(peak.dx - 24, sy - 6, peak.dx - 70, sy + 2)
      ..close();
    canvas.drawPath(
      snowCap,
      Paint()..color = const Color(0xFFFDFCF6).withValues(alpha: snowAlpha),
    );
    canvas.restore();
  }

  /// Rolling organic green hills + cozy camp tent + cartoon trees.
  void _drawRollingFoothills(
    Canvas canvas,
    double w,
    double h, {
    required double dx,
    required double dy,
    required double theta,
    required double gustWave,
  }) {
    final baseY = h * 0.37 + dy;

    // Smooth rolling sage-emerald hill (left-to-right S-curve)
    final hill1 = Path()
      ..moveTo(-24 + dx, baseY + 12)
      ..cubicTo(
        w * 0.16 + dx, baseY - 22,
        w * 0.36 + dx, baseY - 14,
        w * 0.56 + dx, baseY + 10,
      )
      ..cubicTo(
        w * 0.74 + dx, baseY + 26,
        w * 0.88 + dx, baseY - 12,
        w + 24 + dx, baseY + 2,
      )
      ..lineTo(w + 30, h)
      ..lineTo(-30, h)
      ..close();

    canvas.drawPath(
      hill1,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(const Color(0xFF638E6B), const Color(0xFF557D5F), mode)!,
            Color.lerp(const Color(0xFF89B090), const Color(0xFF799F83), mode)!,
            Color.lerp(const Color(0xFFC3D9C4), const Color(0xFFB5CDB8), mode)!,
          ],
          stops: const [0.0, 0.45, 1.0],
        ).createShader(Rect.fromLTWH(0, baseY - 24, w, h - baseY + 24)),
    );

    // Tiny cozy traveler camp tent with warm glowing lantern & curling smoke on left hill
    _drawCozyCampTent(
      canvas,
      base: Offset(w * 0.21 + dx, baseY - 4),
      theta: theta,
    );

    // Cute swaying cartoon trees (mix of fluffy round canopies & soft pines)
    final roundTrees = [
      (x: w * 0.08 + dx, y: baseY + 2, r: 12.0, phase: 0.4),
      (x: w * 0.13 + dx, y: baseY - 3, r: 14.5, phase: 1.1),
      (x: w * 0.31 + dx, y: baseY - 4, r: 11.5, phase: 2.0),
      (x: w * 0.84 + dx, y: baseY - 2, r: 13.5, phase: 2.8),
      (x: w * 0.91 + dx, y: baseY - 5, r: 15.0, phase: 3.6),
      (x: w * 0.96 + dx, y: baseY + 1, r: 11.0, phase: 4.5),
    ];

    for (final t in roundTrees) {
      final sway = (math.sin(theta * 3 + t.phase) + gustWave * 1.5) * 1.8;
      _drawCartoonRoundTree(
        canvas,
        base: Offset(t.x, t.y + 4),
        radius: t.r,
        sway: sway,
      );
    }
  }

  void _drawCozyCampTent(Canvas canvas, {required Offset base, required double theta}) {
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.scale(entrance.clamp(0.4, 1.0));

    // Curling smoke wisps rising gently from tiny campfire beside tent
    final smokePhase = theta * 3;
    for (int i = 0; i < 3; i++) {
      final sy = -8.0 - i * 6.5 - (math.sin(smokePhase + i) * 1.5);
      final sx = 14.0 + math.sin(smokePhase + i * 1.2) * 3.0;
      canvas.drawCircle(
        Offset(sx, sy),
        2.2 + i * 0.8,
        Paint()..color = Colors.white.withValues(alpha: (0.45 - i * 0.12) * entrance),
      );
    }

    // Warm A-frame terracotta-amber cartoon tent
    final tentBody = Path()
      ..moveTo(-12, 0)
      ..lineTo(0, -17)
      ..lineTo(12, 0)
      ..close();
    canvas.drawPath(
      tentBody,
      Paint()..color = const Color(0xFFD9844E).withValues(alpha: 0.94),
    );
    // Shaded right tent flap
    canvas.drawPath(
      Path()
        ..moveTo(0, -17)
        ..lineTo(12, 0)
        ..lineTo(3, 0)
        ..close(),
      Paint()..color = const Color(0xFFC26A39).withValues(alpha: 0.92),
    );
    // Cozy warm glowing tent entrance
    final glowPulse = 0.78 + 0.22 * math.sin(theta * 5);
    canvas.drawPath(
      Path()
        ..moveTo(-4, 0)
        ..lineTo(0, -9)
        ..lineTo(4, 0)
        ..close(),
      Paint()..color = const Color(0xFFFFE082).withValues(alpha: glowPulse),
    );
    // Tiny campfire ember dot beside tent
    canvas.drawCircle(
      const Offset(14, -2),
      2.3,
      Paint()
        ..color = const Color(0xFFFFB74D).withValues(alpha: glowPulse)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
    );

    canvas.restore();
  }

  void _drawCartoonRoundTree(
    Canvas canvas, {
    required Offset base,
    required double radius,
    required double sway,
  }) {
    // Trunk
    canvas.drawLine(
      base,
      Offset(base.dx + sway * 0.4, base.dy - radius * 0.9),
      Paint()
        ..color = const Color(0xFF6B5341).withValues(alpha: 0.85 * entrance)
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );

    final c = Offset(base.dx + sway, base.dy - radius * 1.15);
    // Shaded canopy base
    canvas.drawCircle(
      c,
      radius * 0.72,
      Paint()
        ..color = Color.lerp(const Color(0xFF426C4B), const Color(0xFF35593E), mode)!
            .withValues(alpha: 0.92 * entrance),
    );
    // Sunlit top-left highlight puff
    canvas.drawCircle(
      Offset(c.dx - radius * 0.18, c.dy - radius * 0.20),
      radius * 0.50,
      Paint()
        ..color = Color.lerp(const Color(0xFF629169), const Color(0xFF537B5C), mode)!
            .withValues(alpha: 0.85 * entrance),
    );
  }

  /// Smooth S-curve alpine river with sparkling ripples and tiny bobbing sailboat.
  void _drawWindingRiverAndBoat(
    Canvas canvas,
    double w,
    double h,
    double theta,
    double mode,
    double dx,
  ) {
    final ry = h * 0.39;
    final riverPath = Path()
      ..moveTo(w * 0.46 + dx * 0.5, ry - 8)
      ..cubicTo(
        w * 0.62 + dx * 0.6, ry + 4,
        w * 0.42 + dx * 0.7, ry + 26,
        w * 0.82 + dx * 0.8, ry + 44,
      )
      ..lineTo(w + 20, ry + 56)
      ..lineTo(w + 20, ry + 24)
      ..cubicTo(
        w * 0.64 + dx * 0.7, ry + 14,
        w * 0.70 + dx * 0.6, ry - 4,
        w * 0.52 + dx * 0.5, ry - 10,
      )
      ..close();

    canvas.drawPath(
      riverPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(const Color(0xFF8AC0B8), const Color(0xFF7CAFA8), mode)!
                .withValues(alpha: 0.85 * entrance),
            Color.lerp(const Color(0xFFABD6CC), const Color(0xFF9AC5BD), mode)!
                .withValues(alpha: 0.70 * entrance),
          ],
        ).createShader(Rect.fromLTWH(w * 0.4, ry - 12, w * 0.6, 70)),
    );

    // Sparkling water ripples
    final ripplePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.55 * entrance)
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < 5; i++) {
      final rx = w * (0.56 + i * 0.06) + math.sin(theta * 3 + i) * 6 + dx * 0.6;
      final y = ry + 6 + i * 6.5;
      canvas.drawLine(Offset(rx, y), Offset(rx + 12, y), ripplePaint);
    }

    // Tiny cute sailboat gently bobbing on the river
    final boatX = w * 0.66 + math.sin(theta * 2) * 8 + dx * 0.7;
    final boatY = ry + 17 + math.cos(theta * 3) * 1.8;
    final boatRock = math.sin(theta * 4) * 0.07;

    canvas.save();
    canvas.translate(boatX, boatY);
    canvas.rotate(boatRock);
    canvas.scale(entrance.clamp(0.4, 1.0));
    // Hull
    canvas.drawPath(
      Path()
        ..moveTo(-9, 0)
        ..lineTo(9, 0)
        ..lineTo(6, 4.5)
        ..lineTo(-6, 4.5)
        ..close(),
      Paint()..color = const Color(0xFF8B5E3C),
    );
    // Cream sail
    canvas.drawPath(
      Path()
        ..moveTo(-1, -1)
        ..lineTo(-1, -13)
        ..lineTo(7, -2)
        ..close(),
      Paint()..color = const Color(0xFFFFFBF0),
    );
    // Tiny accent pennant
    canvas.drawPath(
      Path()
        ..moveTo(-1, -1)
        ..lineTo(-1, -11)
        ..lineTo(-6.5, -2.5)
        ..close(),
      Paint()..color = const Color(0xFFE08D5B),
    );
    canvas.restore();
  }

  void _drawForegroundValley(
    Canvas canvas,
    double w,
    double h, {
    required double dx,
    required double dy,
    required double theta,
    required double gustWave,
  }) {
    final baseY = h * 0.45 + dy;
    final path = Path()
      ..moveTo(-24 + dx, baseY + 6)
      ..quadraticBezierTo(w * 0.28 + dx, baseY + 26, w * 0.56 + dx, baseY + 12)
      ..quadraticBezierTo(w * 0.82 + dx, baseY - 2, w + 24 + dx, baseY + 14)
      ..lineTo(w + 30, h)
      ..lineTo(-30, h)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(const Color(0xFF7FA886), const Color(0xFF6F9678), mode)!
                .withValues(alpha: 0.76),
            Color.lerp(const Color(0xFFB4D0B6), const Color(0xFFA3C0A8), mode)!
                .withValues(alpha: 0.86),
            Color.lerp(const Color(0xFFD5E5D3), const Color(0xFFC7D9C6), mode)!
                .withValues(alpha: 0.94),
          ],
          stops: const [0.0, 0.45, 1.0],
        ).createShader(Rect.fromLTWH(0, baseY - 10, w, h - baseY + 10)),
    );
  }

  void _drawMeadowAndReeds(
    Canvas canvas,
    double w,
    double h, {
    required double dx,
    required double theta,
    required double gustWave,
  }) {
    final meadowWave = Path()
      ..moveTo(-20, h * 0.90)
      ..quadraticBezierTo(w * 0.26 + dx * 0.5, h * 0.85, w * 0.56 + dx * 0.5, h * 0.91)
      ..quadraticBezierTo(w * 0.82 + dx * 0.5, h * 0.95, w + 20, h * 0.88)
      ..lineTo(w + 20, h + 10)
      ..lineTo(-20, h + 10)
      ..close();

    canvas.drawPath(
      meadowWave,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(const Color(0xFFAEC8B0), const Color(0xFF9FBBA3), mode)!
                .withValues(alpha: 0.78),
            Color.lerp(const Color(0xFFCBE0C9), const Color(0xFFBDD3BE), mode)!
                .withValues(alpha: 0.94),
          ],
        ).createShader(Rect.fromLTWH(0, h * 0.84, w, h * 0.16)),
    );

    _drawScenicValleyRoadAndCamper(
      canvas,
      w,
      h,
      dx: dx,
      theta: theta,
      gustWave: gustWave,
    );

    final reedSpecs = [
      (x: 0.05, height: 34.0, bend: 8.0, phase: 0.2, flower: true),
      (x: 0.09, height: 46.0, bend: 12.0, phase: 1.0, flower: false),
      (x: 0.14, height: 28.0, bend: -6.0, phase: 1.8, flower: true),
      (x: 0.21, height: 22.0, bend: 6.0, phase: 2.5, flower: false),
      (x: 0.79, height: 24.0, bend: -7.0, phase: 3.1, flower: false),
      (x: 0.85, height: 38.0, bend: -10.0, phase: 3.9, flower: true),
      (x: 0.91, height: 48.0, bend: -13.0, phase: 4.7, flower: false),
      (x: 0.95, height: 32.0, bend: -8.0, phase: 5.4, flower: true),
    ];

    final reedPaint = Paint()
      ..color = AppColors.sage.withValues(alpha: 0.58 * entrance)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    final budPaint = Paint()
      ..color = const Color(0xFFD2A64E).withValues(alpha: 0.82 * entrance);

    for (final r in reedSpecs) {
      final bx = w * r.x + dx * 0.35;
      final by = h + 2;
      final sway = (math.sin(theta * 3 + r.phase) + gustWave * 1.6) * 5.0;
      final tip = Offset(bx + r.bend + sway, by - r.height);
      final ctrl = Offset(bx + (r.bend + sway) * 0.35, by - r.height * 0.55);
      canvas.drawPath(
        Path()
          ..moveTo(bx, by)
          ..quadraticBezierTo(ctrl.dx, ctrl.dy, tip.dx, tip.dy),
        reedPaint,
      );
      if (r.flower) {
        canvas.drawCircle(tip, 2.7, budPaint);
      }
    }

    // Top corner hanging botanical vines
    canvas.save();
    canvas.translate(-4, -2);
    canvas.rotate((math.sin(theta * 2) * 0.045 + gustWave * 0.07) * entrance);
    _drawHangingVine(canvas, flip: false, alpha: 0.34 * entrance);
    canvas.restore();

    canvas.save();
    canvas.translate(w + 4, h * 0.02);
    canvas.rotate((math.cos(theta * 2 + 0.8) * 0.045 - gustWave * 0.06) * entrance);
    _drawHangingVine(canvas, flip: true, alpha: 0.28 * entrance);
    canvas.restore();
  }

  void _drawScenicValleyRoadAndCamper(
    Canvas canvas,
    double w,
    double h, {
    required double dx,
    required double theta,
    required double gustWave,
  }) {
    final roadPath = Path()
      ..moveTo(-28, h * 0.905)
      ..cubicTo(
        w * 0.30 + dx * 0.35,
        h * 0.858,
        w * 0.68 + dx * 0.35,
        h * 0.946,
        w + 28,
        h * 0.898,
      );

    // Soft earthy road edge + warm cream-sand surface
    canvas.drawPath(
      roadPath,
      Paint()
        ..color = const Color(0xFF7D9A80).withValues(alpha: 0.38 * entrance)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 15
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      roadPath,
      Paint()
        ..color = const Color(0xFFF3EFE2).withValues(alpha: 0.86 * entrance)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 11
        ..strokeCap = StrokeCap.round,
    );

    final metrics = roadPath.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final metric = metrics.first;

    // Subtle dashed center lane lines
    final dashPaint = Paint()
      ..color = const Color(0xFF8AA48D).withValues(alpha: 0.55 * entrance)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    const dashLen = 10.0;
    const gapLen = 12.0;
    for (double d = 0; d < metric.length; d += dashLen + gapLen) {
      final end = (d + dashLen).clamp(0.0, metric.length);
      canvas.drawPath(metric.extractPath(d, end), dashPaint);
    }

    // Smoothly wrap camper position along road (integer frequency 1.0 -> zero jumps)
    final tRaw = ambient + 0.16;
    final t = tRaw - tRaw.floorToDouble();
    final tangent = metric.getTangentForOffset(metric.length * t);
    if (tangent == null) return;

    final bounce = math.sin(theta * 16) * 0.55 + gustWave * 0.4;
    canvas.save();
    canvas.translate(tangent.position.dx, tangent.position.dy - 5.5 + bounce);
    canvas.rotate(-tangent.angle);

    // Warm headlight cone ahead of camper
    final headlightPath = Path()
      ..moveTo(15, -1)
      ..lineTo(44, -9)
      ..lineTo(44, 5)
      ..close();
    canvas.drawPath(
      headlightPath,
      Paint()
        ..shader = LinearGradient(
          colors: [
            const Color(0xFFFFE596).withValues(alpha: 0.52 * entrance),
            const Color(0xFFFFE596).withValues(alpha: 0.0),
          ],
        ).createShader(const Rect.fromLTWH(15, -9, 30, 15)),
    );

    // Tiny trailing breeze puffs behind van
    for (int i = 0; i < 2; i++) {
      final puffPhase = (theta * 6 + i * 1.4);
      final puffNorm = (math.sin(puffPhase) + 1) * 0.5;
      final px = -19.0 - i * 7.5 - puffNorm * 4;
      final py = 2.0 - puffNorm * 4.5;
      canvas.drawCircle(
        Offset(px, py),
        2.6 - i * 0.6,
        Paint()..color = Colors.white.withValues(alpha: (0.45 - puffNorm * 0.25) * entrance),
      );
    }

    // Soft ground shadow under camper
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 5.8), width: 32, height: 4.5),
      Paint()..color = const Color(0xFF28422C).withValues(alpha: 0.22 * entrance),
    );

    // Roof luggage carrier + travel bag
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-9, -12.5, 13, 3.2), const Radius.circular(1.5)),
      Paint()..color = const Color(0xFFC59945).withValues(alpha: 0.92 * entrance),
    );
    canvas.drawLine(
      const Offset(-11, -9.5),
      const Offset(8, -9.5),
      Paint()
        ..color = AppColors.sageDark.withValues(alpha: 0.75 * entrance)
        ..strokeWidth = 1.1,
    );

    // Camper body (ivory top + sage lower + terracotta belt)
    final bodyRRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-15, -9.5, 30, 13.5),
      const Radius.circular(5.5),
    );
    canvas.save();
    canvas.clipRRect(bodyRRect);
    canvas.drawRect(
      const Rect.fromLTWH(-16, -10, 32, 8),
      Paint()..color = const Color(0xFFFFFDF7).withValues(alpha: 0.96 * entrance),
    );
    canvas.drawRect(
      const Rect.fromLTWH(-16, -2.5, 32, 7.5),
      Paint()..color = AppColors.sage.withValues(alpha: 0.95 * entrance),
    );
    canvas.drawRect(
      const Rect.fromLTWH(-16, -3.4, 32, 1.8),
      Paint()..color = const Color(0xFFD97254).withValues(alpha: 0.92 * entrance),
    );
    canvas.restore();

    canvas.drawRRect(
      bodyRRect,
      Paint()
        ..color = AppColors.sageDark.withValues(alpha: 0.45 * entrance)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // Warm glowing cabin windows
    final windowPaint = Paint()..color = const Color(0xFFFFE79B).withValues(alpha: 0.92 * entrance);
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-11.5, -7.5, 6.5, 4), const Radius.circular(1.3)),
      windowPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-3, -7.5, 6.5, 4), const Radius.circular(1.3)),
      windowPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(5.5, -7.5, 6.5, 4), const Radius.circular(1.3)),
      windowPaint,
    );

    // Spinning wheels
    for (final wx in const [-8.5, 8.5]) {
      canvas.drawCircle(
        Offset(wx, 4.0),
        3.5,
        Paint()..color = AppColors.ink.withValues(alpha: 0.90 * entrance),
      );
      canvas.drawCircle(
        Offset(wx, 4.0),
        1.5,
        Paint()..color = const Color(0xFFF3EFE2).withValues(alpha: 0.95 * entrance),
      );
      final spokeAngle = theta * 18;
      canvas.drawLine(
        Offset(wx + math.cos(spokeAngle) * 2.2, 4.0 + math.sin(spokeAngle) * 2.2),
        Offset(wx - math.cos(spokeAngle) * 2.2, 4.0 - math.sin(spokeAngle) * 2.2),
        Paint()
          ..color = const Color(0xFFC59945).withValues(alpha: 0.85 * entrance)
          ..strokeWidth = 0.8,
      );
    }

    canvas.restore();

    // Glowing meadow fireflies above the road
    const fireflies = [
      (x: 0.16, y: 0.84, phase: 0.3),
      (x: 0.36, y: 0.86, phase: 1.7),
      (x: 0.54, y: 0.83, phase: 2.9),
      (x: 0.74, y: 0.85, phase: 4.1),
      (x: 0.88, y: 0.87, phase: 5.2),
    ];
    for (final f in fireflies) {
      final glow = 0.45 + 0.55 * math.sin(theta * 5 + f.phase).abs();
      final fx = w * f.x + math.sin(theta * 2 + f.phase) * 11;
      final fy = h * f.y + math.cos(theta * 3 + f.phase) * 6;
      canvas.drawCircle(
        Offset(fx, fy),
        5.5,
        Paint()
          ..color = const Color(0xFFFFE588).withValues(alpha: 0.28 * glow * entrance)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawCircle(
        Offset(fx, fy),
        1.9,
        Paint()..color = const Color(0xFFFFF7D1).withValues(alpha: 0.92 * glow * entrance),
      );
    }
  }

  void _drawHangingVine(
    Canvas canvas, {
    required bool flip,
    required double alpha,
  }) {
    final dir = flip ? -1.0 : 1.0;
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(dir * 26, 28, dir * 18, 66),
      Paint()
        ..color = AppColors.sageDark.withValues(alpha: alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round,
    );

    final leafPaint = Paint()
      ..color = AppColors.sage.withValues(alpha: alpha * 0.95);
    const leaves = [
      (x: 11.0, y: 14.0, angle: 0.55, len: 15.0),
      (x: 19.0, y: 28.0, angle: -0.45, len: 14.0),
      (x: 21.0, y: 44.0, angle: 0.45, len: 13.0),
      (x: 18.0, y: 60.0, angle: 0.15, len: 12.0),
    ];
    for (final l in leaves) {
      canvas.save();
      canvas.translate(dir * l.x, l.y);
      canvas.rotate(dir * l.angle);
      canvas.drawPath(
        Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(dir * l.len * 0.45, -l.len * 0.34, dir * l.len, 0)
          ..quadraticBezierTo(dir * l.len * 0.45, l.len * 0.34, 0, 0)
          ..close(),
        leafPaint,
      );
      canvas.restore();
    }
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

  void _drawFlockOfBirds(Canvas canvas, double w, double h, double theta) {
    const flock = [
      (offset: 0.12, yFactor: 0.155, size: 7.2, flapCycles: 38, alpha: 0.62),
      (offset: 0.17, yFactor: 0.175, size: 5.8, flapCycles: 44, alpha: 0.52),
      (offset: 0.58, yFactor: 0.210, size: 6.2, flapCycles: 40, alpha: 0.54),
      (offset: 0.63, yFactor: 0.230, size: 4.8, flapCycles: 46, alpha: 0.44),
    ];

    for (final b in flock) {
      final bx = _wrapX(ambient + b.offset, w + 90) - 45;
      final wingPhase = theta * b.flapCycles + b.offset * 15;
      final wingStroke = math.sin(wingPhase);
      final bodyBob = -wingStroke * (b.size * 0.14);
      final by = h * b.yFactor + math.sin(theta * 2 + b.offset * 9) * 4 + bodyBob;
      final span = b.size * (0.86 + 0.14 * (1 - wingStroke.abs()));
      final tipDrop = wingStroke * (b.size * 0.60);
      final midArch = -b.size * 0.24 + wingStroke * (b.size * 0.35);

      canvas.drawPath(
        Path()
          ..moveTo(bx - span, by - tipDrop)
          ..quadraticBezierTo(bx - span * 0.48, by + midArch, bx, by)
          ..quadraticBezierTo(bx + span * 0.48, by + midArch, bx + span, by - tipDrop),
        Paint()
          ..color = AppColors.sageDark.withValues(alpha: b.alpha * entrance)
          ..style = PaintingStyle.stroke
          ..strokeWidth = b.size > 6.5 ? 1.5 : 1.25
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  void _drawRouteArc(
    Canvas canvas,
    double w,
    double h,
    double progress,
    double mode,
    double dx,
  ) {
    final start = Offset(w * 0.56 + dx, h * (0.145 + mode * 0.012));
    final control = Offset(w * 0.74 + dx, h * (0.052 - mode * 0.008));
    final end = Offset(w * 0.91 + dx, h * (0.125 - mode * 0.01));

    final arcPath = Path()
      ..moveTo(start.dx, start.dy)
      ..quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);

    final metrics = arcPath.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final metric = metrics.first;
    final drawnLen = metric.length * progress;

    final dashPaint = Paint()
      ..color = AppColors.sageDark.withValues(alpha: 0.26)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    const dashLen = 4.2;
    const gapLen = 4.8;
    double dist = 0;
    while (dist < drawnLen) {
      final next = math.min(dist + dashLen, drawnLen);
      canvas.drawPath(metric.extractPath(dist, next), dashPaint);
      dist += dashLen + gapLen;
    }

    canvas.drawCircle(
      start,
      3.0 * progress,
      Paint()..color = AppColors.sage.withValues(alpha: 0.48),
    );

    final tangent = metric.getTangentForOffset(drawnLen);
    if (tangent != null) {
      canvas.save();
      canvas.translate(tangent.position.dx, tangent.position.dy);
      canvas.rotate(-tangent.angle);
      canvas.drawPath(
        Path()
          ..moveTo(6.0, 0)
          ..lineTo(-4.2, -3.8)
          ..lineTo(-2.0, 0)
          ..lineTo(-4.2, 3.8)
          ..close(),
        Paint()..color = AppColors.sageDark.withValues(alpha: 0.68),
      );
      canvas.restore();
    }
  }

  void _drawButterfliesAndParticles(
    Canvas canvas,
    double w,
    double h,
    double theta,
    double gustWave,
    double mode,
  ) {
    // 2 cute fluttering amber/sage butterflies in the valley & meadow
    const butterflies = [
      (baseX: 0.34, baseY: 0.29, phase: 0.5, color: Color(0xFFE3A84C)),
      (baseX: 0.12, baseY: 0.92, phase: 2.3, color: Color(0xFF7CA882)),
    ];
    for (final bf in butterflies) {
      final bx = w * bf.baseX + math.sin(theta * 3 + bf.phase) * (16 + gustWave * 12);
      final by = h * bf.baseY + math.cos(theta * 4 + bf.phase) * 9;
      final flap = 0.45 + 0.55 * math.sin(theta * 24 + bf.phase).abs();

      canvas.save();
      canvas.translate(bx, by);
      canvas.rotate(math.sin(theta * 3 + bf.phase) * 0.25);
      final wingPaint = Paint()..color = bf.color.withValues(alpha: 0.85 * entrance);
      // Left & right wings scaling with beat
      canvas.drawOval(
        Rect.fromCenter(center: Offset(-3.2 * flap, -1), width: 5.5 * flap, height: 6.5),
        wingPaint,
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset(3.2 * flap, -1), width: 5.5 * flap, height: 6.5),
        wingPaint,
      );
      canvas.restore();
    }

    // Glowing sunlit pollen motes
    const motes = [
      (x: 0.12, y: 0.22, r: 2.2, phase: 0.4),
      (x: 0.56, y: 0.26, r: 2.5, phase: 2.0),
      (x: 0.88, y: 0.28, r: 2.4, phase: 3.7),
      (x: 0.48, y: 0.93, r: 2.3, phase: 3.9),
      (x: 0.24, y: 0.91, r: 2.4, phase: 5.6),
      (x: 0.78, y: 0.92, r: 2.2, phase: 0.9),
    ];

    for (final m in motes) {
      final pulse = 0.5 + 0.5 * math.sin(theta * 4 + m.phase);
      final alpha = (0.38 + 0.48 * pulse + mode * 0.12) * entrance;
      final mx = w * m.x + math.sin(theta * 2 + m.phase) * (8 + gustWave * 10);
      final my = h * m.y + math.cos(theta * 2 + m.phase) * 7;
      canvas.drawCircle(
        Offset(mx, my),
        m.r * (0.9 + 0.25 * pulse),
        Paint()
          ..color = Color.lerp(
            const Color(0xFFFFF4C7),
            const Color(0xFFFFDF80),
            mode,
          )!.withValues(alpha: alpha.clamp(0.0, 1.0))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _IllustratedNaturePainter oldDelegate) =>
      oldDelegate.entrance != entrance ||
      oldDelegate.mode != mode ||
      oldDelegate.ambient != ambient ||
      oldDelegate.gust != gust ||
      oldDelegate.parallax != parallax;
}
