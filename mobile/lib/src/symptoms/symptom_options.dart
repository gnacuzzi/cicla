import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';

const predefinedSymptoms = [
  'Dolor de cabeza',
  'Dolor abdominal',
  'Dolor de espalda',
  'Cansancio',
  'Hinchazón',
  'Náuseas',
  'Sensibilidad en los senos',
  'Cambios de ánimo',
];

/// The MVP's predefined list, most used first; free text is not offered.
List<String> orderedSymptomOptions(Iterable<SymptomRegistration> history) {
  final counts = <String, int>{};
  for (final record in history) {
    final key = record.symptom.trim().toLowerCase();
    counts[key] = (counts[key] ?? 0) + 1;
  }
  return [...predefinedSymptoms]..sort((a, b) {
    final byCount = (counts[b.toLowerCase()] ?? 0).compareTo(
      counts[a.toLowerCase()] ?? 0,
    );
    return byCount != 0
        ? byCount
        : predefinedSymptoms
              .indexOf(a)
              .compareTo(predefinedSymptoms.indexOf(b));
  });
}

const _symptomIcons = {
  'dolor de cabeza': Icons.psychology_outlined,
  'dolor abdominal': Icons.healing_outlined,
  'dolor de espalda': Icons.accessibility_new_rounded,
  'cansancio': Icons.battery_2_bar_rounded,
  'hinchazón': Icons.bubble_chart_outlined,
  'náuseas': Icons.sick_outlined,
  'sensibilidad en los senos': Icons.favorite_border_rounded,
  'cambios de ánimo': Icons.mood_outlined,
};

/// Icon for a symptom; older free-text records share a leaf.
IconData symptomIcon(String symptom) =>
    _symptomIcons[symptom.trim().toLowerCase()] ?? Icons.eco_outlined;
