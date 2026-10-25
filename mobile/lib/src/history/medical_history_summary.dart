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
    required this.onEdit,
  });

  final ContraceptiveSelection? selection;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final current = selection;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: current == null
              ? const Text(
                  'Todavía no registraste un método anticonceptivo.',
                  style: TextStyle(color: CiclaColors.muted, height: 1.6),
                )
              : Wrap(
                  spacing: 8,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      current.methodDisplayName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (current.methodName case final name?)
                      Text(
                        name,
                        style: const TextStyle(color: CiclaColors.muted),
                      ),
                  ],
                ),
        ),
        IconButton(
          key: const Key('history-edit-contraceptive'),
          tooltip: current == null ? 'Elegir método' : 'Cambiar método',
          onPressed: onEdit,
          icon: Icon(
            current == null ? Icons.add_rounded : Icons.edit_outlined,
            color: CiclaColors.primary,
            size: 21,
          ),
        ),
      ],
    );
  }
}

class MedicalHistoryMenstruationSummary extends StatelessWidget {
  const MedicalHistoryMenstruationSummary({
    super.key,
    required this.menstruation,
    required this.onOpen,
  });

  final MedicalHistoryMenstruation menstruation;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final period = menstruation.period;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 2,
                    children: [
                      Text(
                        'Inicio: ${shortDateLabel(period.start)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          height: 1.5,
                        ),
                      ),
                      Text(
                        'Fin: ${shortDateLabel(period.end)}',
                        style: const TextStyle(height: 1.5),
                      ),
                      Text(
                        '${period.durationDays} ${period.durationDays == 1 ? 'día' : 'días'}',
                        style: const TextStyle(
                          color: CiclaColors.muted,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.chevron_right_rounded, size: 20),
              ],
            ),
            const SizedBox(height: 8),
            CycleSymptomFrequencyCard(
              key: ValueKey('menstruation-symptoms-${period.id}'),
              frequencies: menstruation.frequencies,
              compact: true,
              emptyMessage:
                  'No registraste síntomas durante esta menstruación.',
            ),
          ],
        ),
      ),
    );
  }
}
