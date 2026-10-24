import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../cycles/cycle_symptom_frequency_card.dart';
import '../theme/cicla_theme.dart';
import 'medical_history_state.dart';

class MedicalHistoryContraceptiveSummary extends StatelessWidget {
  const MedicalHistoryContraceptiveSummary({
    super.key,
    required this.selection,
  });

  final ContraceptiveSelection? selection;

  @override
  Widget build(BuildContext context) {
    final current = selection;
    if (current == null) {
      return const Text(
        'Todavía no registraste un método anticonceptivo.',
        style: TextStyle(color: CiclaColors.muted, height: 1.6),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          current.methodDisplayName,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            height: 1.5,
          ),
        ),
        if (current.methodName case final name?) ...[
          const SizedBox(height: 4),
          Text(
            name,
            style: const TextStyle(color: CiclaColors.muted, height: 1.6),
          ),
        ],
      ],
    );
  }
}

class MedicalHistoryMenstruationSummary extends StatelessWidget {
  const MedicalHistoryMenstruationSummary({
    super.key,
    required this.menstruation,
  });

  final MedicalHistoryMenstruation menstruation;

  @override
  Widget build(BuildContext context) {
    final period = menstruation.period;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Inicio: ${shortDateLabel(period.start)}',
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            height: 1.6,
          ),
        ),
        Text(
          'Fin: ${shortDateLabel(period.end)}',
          style: const TextStyle(height: 1.6),
        ),
        const SizedBox(height: 4),
        Text(
          '${period.durationDays} ${period.durationDays == 1 ? 'día' : 'días'}',
          style: const TextStyle(color: CiclaColors.muted, height: 1.6),
        ),
        const SizedBox(height: 12),
        CycleSymptomFrequencyCard(
          key: ValueKey('menstruation-symptoms-${period.id}'),
          frequencies: menstruation.frequencies,
          emptyMessage: 'No registraste síntomas durante esta menstruación.',
        ),
      ],
    );
  }
}
