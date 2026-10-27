import 'dart:ui';

import 'package:flutter/material.dart';

import 'cicla_theme.dart';

/// Frosted card meant to sit on top of an aura.
class CiclaGlassCard extends StatelessWidget {
  const CiclaGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(CiclaSpace.lg),
  });
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(CiclaRadius.lg);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: const [
          BoxShadow(
            color: Color(0x14D6336C),
            blurRadius: 40,
            offset: Offset(0, 16),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: CiclaColors.surface.withValues(alpha: 0.55),
              borderRadius: radius,
              border: Border.all(
                color: CiclaColors.surface.withValues(alpha: 0.9),
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
