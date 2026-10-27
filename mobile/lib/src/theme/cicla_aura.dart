import 'package:flutter/material.dart';

import 'cicla_theme.dart';

/// Hero aura: soft pink, lilac and peach blobs behind [child].
///
/// Blobs are radial gradients that already fade out, so no blur filter is
/// needed and the effect stays cheap on web.
class CiclaAuraBackground extends StatelessWidget {
  const CiclaAuraBackground({
    super.key,
    required this.child,
    this.intensity = 0.7,
  });
  final Widget child;
  final double intensity;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: CiclaColors.background,
    child: Stack(
      children: [
        Positioned(
          left: -120,
          top: -140,
          child: _Blob(
            color: CiclaColors.auraPink,
            size: 380,
            opacity: intensity,
          ),
        ),
        Positioned(
          right: -140,
          top: -60,
          child: _Blob(
            color: CiclaColors.auraLilac,
            size: 360,
            opacity: intensity,
          ),
        ),
        Positioned(
          left: 60,
          top: 150,
          child: _Blob(
            color: CiclaColors.auraPeach,
            size: 300,
            opacity: intensity,
          ),
        ),
        Positioned.fill(child: child),
      ],
    ),
  );
}

class _Blob extends StatelessWidget {
  const _Blob({required this.color, required this.size, required this.opacity});
  final Color color;
  final double size, opacity;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              color.withValues(alpha: opacity),
              color.withValues(alpha: opacity * 0.45),
              color.withValues(alpha: 0),
            ],
            stops: const [0, 0.35, 0.7],
          ),
        ),
      ),
    ),
  );
}
