import 'package:flutter/material.dart';

import '../theme/cicla_theme.dart';

enum ResultClassification {
  aboveRange('Alto', CiclaColors.error, CiclaColors.softRose),
  belowRange('Bajo', CiclaColors.primary, CiclaColors.softRose),
  withinRange('Dentro del rango', CiclaColors.success, Color(0xFFE4F1ED)),
  unclassified('Sin clasificar', CiclaColors.muted, CiclaColors.background);

  const ResultClassification(this.label, this.foreground, this.background);

  final String label;
  final Color foreground;
  final Color background;

  static ResultClassification fromApi(String? value) => switch (value) {
    'ABOVE_RANGE' => aboveRange,
    'BELOW_RANGE' => belowRange,
    'WITHIN_RANGE' => withinRange,
    _ => unclassified,
  };
}
