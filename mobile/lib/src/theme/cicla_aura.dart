import 'dart:ui';

import 'package:flutter/material.dart';

import 'cicla_theme.dart';

/// Hero aura: overlapping pink, lilac and peach blobs behind [child].
///
/// The blobs overlap and share a single blur so they read as one soft wash
/// instead of separate circles. The layer is static, so it is cached in its
/// own repaint boundary.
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
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: RepaintBoundary(
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(
                    sigmaX: 40,
                    sigmaY: 40,
                    tileMode: TileMode.decal,
                  ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: -140,
                        top: -160,
                        child: _Blob(
                          color: CiclaColors.auraPink,
                          size: 460,
                          opacity: intensity,
                        ),
                      ),
                      Positioned(
                        right: -160,
                        top: -80,
                        child: _Blob(
                          color: CiclaColors.auraLilac,
                          size: 460,
                          opacity: intensity,
                        ),
                      ),
                      Positioned(
                        left: 20,
                        top: 110,
                        child: _Blob(
                          color: CiclaColors.auraPeach,
                          size: 420,
                          opacity: intensity * 0.85,
                        ),
                      ),
                      Positioned(
                        right: -120,
                        top: 320,
                        child: _Blob(
                          color: CiclaColors.auraPink,
                          size: 380,
                          opacity: intensity * 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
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
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(
        colors: [
          color.withValues(alpha: opacity),
          color.withValues(alpha: opacity * 0.5),
          color.withValues(alpha: 0),
        ],
        stops: const [0, 0.5, 1],
      ),
    ),
  );
}
