import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_theme.dart';
import 'medical_history_state.dart';
import 'period_row.dart';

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
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: CiclaColors.lilacSoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.medication_outlined,
              size: 22,
              color: CiclaColors.lilac,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: current == null
                ? Text(
                    'Todavía no registraste un método anticonceptivo.',
                    style: CiclaText.secondary,
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        current.methodDisplayName,
                        style: CiclaText.body.copyWith(
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                      if (current.methodName case final name?)
                        Text(name, style: CiclaText.secondary),
                    ],
                  ),
          ),
          const SizedBox(width: CiclaSpace.xs),
          TextButton(
            key: const Key('history-edit-contraceptive'),
            onPressed: onEdit,
            style: TextButton.styleFrom(
              backgroundColor: CiclaColors.surfaceSoft,
              foregroundColor: CiclaColors.primaryStrong,
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
            child: Text(current == null ? 'Elegir' : 'Cambiar'),
          ),
        ],
      ),
    );
  }
}

/// A menstruation as a row: its dates, length and most frequent symptoms.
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
    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: CiclaColors.menstruationSoft,
                borderRadius: BorderRadius.circular(CiclaRadius.sm),
              ),
              child: const Icon(
                Icons.water_drop_outlined,
                size: 20,
                color: CiclaColors.menstruation,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    rangeLabel(period.start, period.end),
                    style: CiclaText.body.copyWith(
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${durationLabel(period.durationDays)} · ${symptomsLabel(menstruation.frequencies)}',
                    style: CiclaText.secondary,
                  ),
                ],
              ),
            ),
            const SizedBox(width: CiclaSpace.xs),
            const Icon(
              Icons.chevron_right_rounded,
              color: CiclaColors.muted,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

/// "Cólicos, Cansancio y 2 más": the two most frequent, then how many others.
String symptomsLabel(List<SymptomFrequency> frequencies) {
  if (frequencies.isEmpty) return 'Sin síntomas';
  final names = [
    for (final frequency in frequencies.take(2)) frequency.symptom,
  ];
  final others = frequencies.length - names.length;
  return others > 0 ? '${names.join(', ')} y $others más' : names.join(', ');
}
