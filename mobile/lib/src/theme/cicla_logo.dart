import 'package:flutter/material.dart';

import 'cicla_theme.dart';

/// The Cicla mark as an app-icon tile; its artwork has a white background,
/// so it is shown with rounded corners and a soft shadow.
class CiclaLogo extends StatelessWidget {
  const CiclaLogo({super.key, this.size = 72});
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'Cicla',
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: CiclaShadows.card,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.28),
        child: Image.asset(
          'assets/images/cicla_logo.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      ),
    ),
  );
}
