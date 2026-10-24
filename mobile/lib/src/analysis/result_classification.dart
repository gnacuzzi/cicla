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

  String? explanation(String? reason) {
    if (this != unclassified) return null;
    return switch (reason) {
      'AMBIGUOUS_REFERENCE_RANGE' => 'El rango informado es ambiguo o depende de condiciones.',
      'MISSING_REFERENCE_RANGE' => 'El estudio no informa un rango de referencia.',
      'NON_NUMERIC_VALUE' =>
        'El resultado no es numérico.',
      'BOUNDED_VALUE' =>
        'El resultado expresa un límite.',
      'UNPARSABLE_VALUE' =>
        'No se pudo interpretar el valor del resultado.',
      'UNPARSABLE_REFERENCE_RANGE' => 'No se pudieron interpretar los límites del rango de referencia para comparar este resultado.',
      _ =>
        'No se pudo clasificar este resultado con la información disponible.',
    };
  }

  static ResultClassification fromApi(String? value) => switch (value) {
    'ABOVE_RANGE' => aboveRange,
    'BELOW_RANGE' => belowRange,
    'WITHIN_RANGE' => withinRange,
    _ => unclassified,
  };
}
