import 'package:flutter/material.dart';

import '../theme/cicla_theme.dart';

class ResultClassificationBadge extends StatelessWidget {
  const ResultClassificationBadge({super.key, required this.classification});

  final String classification;

  @override
  Widget build(BuildContext context) {
    final presentation = switch (classification) {
      'WITHIN_RANGE' => (
        label: 'Dentro del rango',
        foreground: CiclaColors.success,
        background: const Color(0xFFE4F1ED),
      ),
      'BELOW_RANGE' => (
        label: 'Bajo',
        foreground: CiclaColors.primary,
        background: CiclaColors.softRose,
      ),
      'ABOVE_RANGE' => (
        label: 'Alto',
        foreground: CiclaColors.error,
        background: CiclaColors.softRose,
      ),
      _ => (
        label: 'Sin clasificar',
        foreground: CiclaColors.muted,
        background: CiclaColors.background,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: presentation.background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        presentation.label,
        style: TextStyle(
          color: presentation.foreground,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
