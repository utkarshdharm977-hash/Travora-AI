import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:tripcraft_ai/widgets/aurora_background.dart';

/// High-craft editorial hero typography with staggered clip-mask reveal,
/// variable-weight Outfit + Playfair Display Italic pairing, flowing gradient
/// shimmer, and a self-drawing calligraphic accent underline.
class AnimatedHeroHeadline extends StatefulWidget {
  const AnimatedHeroHeadline({super.key});

  @override
  State<AnimatedHeroHeadline> createState() => _AnimatedHeroHeadlineState();
}

class _AnimatedHeroHeadlineState extends State<AnimatedHeroHeadline>
    with TickerProviderStateMixin {
  late final AnimationController _introController;
  late final AnimationController _ambientController;

  late final Animation<double> _line1Anim;
  late final Animation<double> _line2Anim;
  late final Animation<double> _line3Anim;
  late final Animation<double> _underlineAnim;
  late final Animation<double> _subtitleAnim;

  @override
  void initState() {
    super.initState();

    _introController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1250),
    );

    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    );

    _line1Anim = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.0, 0.44, curve: Curves.easeOutCubic),
    );
    _line2Anim = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.16, 0.62, curve: Curves.easeOutCubic),
    );
    _line3Anim = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.32, 0.78, curve: Curves.easeOutCubic),
    );
    _underlineAnim = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.52, 0.94, curve: Curves.easeInOutCubic),
    );
    _subtitleAnim = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.56, 1.0, curve: Curves.easeOutCubic),
    );

    _introController.forward();
    _ambientController.repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _introController.value = 1.0;
      _ambientController.stop();
    } else if (!_ambientController.isAnimating) {
      _ambientController.repeat();
    }
  }

  @override
  void dispose() {
    _introController.dispose();
    _ambientController.dispose();
    super.dispose();
  }

  void _replayEntrance() {
    if (MediaQuery.disableAnimationsOf(context)) return;
    _introController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: _replayEntrance,
      child: AnimatedBuilder(
        animation: Listenable.merge([_introController, _ambientController]),
        builder: (context, _) {
          final shimmer = _ambientController.value;
          final pulse = 0.5 + 0.5 * math.sin(shimmer * math.pi * 2);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Line 1: Clean modern geometric Outfit
              _MaskedLineReveal(
                progress: _line1Anim.value,
                child: Text(
                  'Your Journey,',
                  style: TextStyle(
                    fontFamily: 'Outfit',
                    fontVariations: const [FontVariation.weight(700)],
                    fontSize: 30,
                    height: 1.06,
                    letterSpacing: -0.6 + (1 - _line1Anim.value) * 1.4,
                    color: AppColors.ink,
                  ),
                ),
              ),

              // Line 2: Editorial Playfair Display Bold Italic with flowing shimmer
              _MaskedLineReveal(
                progress: _line2Anim.value,
                child: _ShimmerGradientText(
                  progress: shimmer,
                  child: Text(
                    'Intelligently',
                    style: TextStyle(
                      fontFamily: 'PlayfairDisplay',
                      fontStyle: FontStyle.italic,
                      fontVariations: const [FontVariation.weight(700)],
                      fontSize: 34,
                      height: 1.06,
                      letterSpacing: -0.3 + (1 - _line2Anim.value) * 1.2,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),

              // Line 3: Bold Outfit + drawn gradient swoosh + twinkling AI star
              _MaskedLineReveal(
                progress: _line3Anim.value,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _ShimmerGradientText(
                      progress: (shimmer + 0.18) % 1.0,
                      child: Text(
                        'Planned.',
                        style: TextStyle(
                          fontFamily: 'Outfit',
                          fontVariations: const [FontVariation.weight(800)],
                          fontSize: 32,
                          height: 1.06,
                          letterSpacing: -0.7 + (1 - _line3Anim.value) * 1.2,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Transform.translate(
                      offset: Offset(0, -4 + math.sin(shimmer * math.pi * 2) * 2.0),
                      child: Transform.rotate(
                        angle: shimmer * math.pi * 0.5,
                        child: Icon(
                          Icons.auto_awesome_rounded,
                          size: 16 + pulse * 2.5,
                          color: Color.lerp(
                            AppColors.sage,
                            const Color(0xFFC8963E),
                            pulse * 0.65,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 3),

              // Self-drawing calligraphic underline swoosh
              SizedBox(
                width: 158,
                height: 8,
                child: CustomPaint(
                  painter: _UnderlineSwooshPainter(
                    drawProgress: _underlineAnim.value,
                    glowPulse: pulse,
                  ),
                ),
              ),

              const SizedBox(height: 8),

              // Crisp frosted glass subtitle pill for instant legibility over peaks
              Opacity(
                opacity: _subtitleAnim.value.clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset((1 - _subtitleAnim.value) * -14, (1 - _subtitleAnim.value) * 6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.66),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.82),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.ink.withValues(alpha: 0.04),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.bolt_rounded,
                          size: 14,
                          color: AppColors.sage,
                        ),
                        SizedBox(width: 5),
                        Text(
                          'AI-powered travel planning made effortless.',
                          style: TextStyle(
                            fontFamily: 'Outfit',
                            fontVariations: [FontVariation.weight(500)],
                            color: AppColors.ink,
                            fontSize: 11.8,
                            height: 1.25,
                            letterSpacing: 0.05,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _MaskedLineReveal extends StatelessWidget {
  const _MaskedLineReveal({
    required this.progress,
    required this.child,
  });

  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = progress.clamp(0.0, 1.0);
    return ClipRect(
      child: Opacity(
        opacity: p,
        child: Transform.translate(
          offset: Offset(0, (1 - p) * 26),
          child: Transform.scale(
            scale: 0.96 + 0.04 * p,
            alignment: Alignment.centerLeft,
            child: child,
          ),
        ),
      ),
    );
  }
}

class _ShimmerGradientText extends StatelessWidget {
  const _ShimmerGradientText({
    required this.progress,
    required this.child,
  });

  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Sweeping highlight position from left (-1.8) across to right (+1.8)
    final sweep = -1.6 + progress * 3.2;
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) {
        return LinearGradient(
          begin: Alignment(sweep - 0.9, -0.35),
          end: Alignment(sweep + 0.9, 0.35),
          colors: const [
            Color(0xFF335238),
            Color(0xFF4B6F50),
            Color(0xFF7FA87E),
            Color(0xFFC59945), // Warm sunlit gold glint
            Color(0xFF4B6F50),
            Color(0xFF335238),
          ],
          stops: const [0.0, 0.28, 0.44, 0.52, 0.62, 1.0],
        ).createShader(bounds);
      },
      child: child,
    );
  }
}

class _UnderlineSwooshPainter extends CustomPainter {
  const _UnderlineSwooshPainter({
    required this.drawProgress,
    required this.glowPulse,
  });

  final double drawProgress;
  final double glowPulse;

  @override
  void paint(Canvas canvas, Size size) {
    if (drawProgress <= 0.01) return;

    final fullPath = Path()
      ..moveTo(2, size.height * 0.72)
      ..quadraticBezierTo(
        size.width * 0.45,
        size.height * 0.05,
        size.width - 4,
        size.height * 0.48,
      );

    final metric = fullPath.computeMetrics().first;
    final subPath = metric.extractPath(0, metric.length * drawProgress.clamp(0.0, 1.0));

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(
        colors: [
          AppColors.sage,
          Color.lerp(const Color(0xFF6FA074), const Color(0xFFC59945), glowPulse)!,
          AppColors.sage.withValues(alpha: 0.25),
        ],
      ).createShader(Offset.zero & size);

    canvas.drawPath(subPath, paint);
  }

  @override
  bool shouldRepaint(covariant _UnderlineSwooshPainter oldDelegate) =>
      oldDelegate.drawProgress != drawProgress || oldDelegate.glowPulse != glowPulse;
}
