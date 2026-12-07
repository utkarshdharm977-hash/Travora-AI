import 'package:flutter/material.dart';

class AppColors {
  static const Color bg = Color(0xFFF6F7F4); // Warm alabaster cream
  static const Color card = Color(0xFFFFFFFF); // Pure crisp white
  static const Color sage = Color(0xFF4B6F50); // Editorial botanical sage green
  static const Color sageDark = Color(0xFF36553B);
  static const Color sageSoft = Color(0xFFEBF1EC);
  static const Color ink = Color(0xFF1A221B); // Deep charcoal-green text
  static const Color muted = Color(0xFF6B756D); // Muted slate-sage
  static const Color border = Color(0xFFE6EBE4);
  static const Color emerald = Color(0xFF3E7B52);
  static const Color amber = Color(0xFFD97706);
  static const Color coral = Color(0xFFDC2626);
  static const Color cyan = Color(0xFF4B6F50);
  static const Color violet = Color(0xFF5D7661);
}

class CleanBackground extends StatelessWidget {
  const CleanBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.bg,
      child: child,
    );
  }
}

class CleanCard extends StatelessWidget {
  const CleanCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
    this.backgroundColor,
    this.borderRadius = 20,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final Color? backgroundColor;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? AppColors.card,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: borderColor ?? AppColors.border,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1A221B).withValues(alpha: 0.045),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }
}

class SoftPillBadge extends StatelessWidget {
  const SoftPillBadge({
    super.key,
    required this.label,
    required this.color,
    this.backgroundColor,
    this.icon,
  });

  final String label;
  final Color color;
  final Color? backgroundColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor ?? color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }
}
