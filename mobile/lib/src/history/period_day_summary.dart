import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../symptoms/symptom_pill.dart';
import '../theme/cicla_theme.dart';

/// One card per day of the period, stacked so the patient scrolls down
/// through them.
class PeriodDaySummary extends StatelessWidget {
  const PeriodDaySummary({
    super.key,
    required this.period,
    required this.symptoms,
    required this.onManageSymptoms,
  });

  final PeriodRegistration period;
  final List<SymptomRegistration> symptoms;
  final ValueChanged<DateTime> onManageSymptoms;

  @override
  Widget build(BuildContext context) {
    final byDate = <String, List<SymptomRegistration>>{};
    for (final symptom in symptoms) {
      if (symptom.patientId == period.patientId) {
        (byDate[symptom.date] ??= []).add(symptom);
      }
    }
    final dates = period.menstruationDates.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < dates.length; index++) ...[
          if (index > 0) const SizedBox(height: CiclaSpace.sm),
          _DaySummaryCard(
            date: dates[index],
            day: index + 1,
            totalDays: dates.length,
            symptoms: byDate[dateKey(dates[index])] ?? [],
            onManageSymptoms: () => onManageSymptoms(dates[index]),
          ),
        ],
      ],
    );
  }
}

class _DaySummaryCard extends StatelessWidget {
  const _DaySummaryCard({
    required this.date,
    required this.day,
    required this.totalDays,
    required this.symptoms,
    required this.onManageSymptoms,
  });
  final DateTime date;
  final int day;
  final int totalDays;
  final List<SymptomRegistration> symptoms;
  final VoidCallback onManageSymptoms;

  @override
  Widget build(BuildContext context) {
    final boundary = totalDays == 1
        ? 'Inicio y fin'
        : day == 1
        ? 'Inicio'
        : day == totalDays
        ? 'Finalización'
        : null;
    final weekday = weekdayNames[date.weekday - 1];
    return Container(
      key: Key('period-detail-day-${dateKey(date)}'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: CiclaColors.surface,
        borderRadius: BorderRadius.circular(CiclaRadius.lg),
        boxShadow: CiclaShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Día $day de $totalDays'.toUpperCase(),
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: CiclaColors.primaryStrong),
                ),
              ),
              if (boundary != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: CiclaColors.menstruationSoft,
                    borderRadius: BorderRadius.circular(CiclaRadius.pill),
                  ),
                  child: Text(
                    boundary,
                    style: const TextStyle(
                      color: CiclaColors.menstruation,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: CiclaSpace.xs),
          Text(
            '${weekday[0].toUpperCase()}${weekday.substring(1)} ${date.day} de ${monthNames[date.month - 1]}',
            semanticsLabel: dateLabel(date),
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontSize: 17),
          ),
          const SizedBox(height: CiclaSpace.sm),
          Text(
            'SÍNTOMAS',
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: CiclaColors.muted),
          ),
          const SizedBox(height: CiclaSpace.xs),
          if (symptoms.isEmpty)
            const Text(
              'No registraste síntomas este día.',
              style: CiclaText.secondary,
            )
          else
            Wrap(
              spacing: CiclaSpace.xs - 2,
              runSpacing: CiclaSpace.xs - 2,
              children: [
                for (final symptom in symptoms)
                  SymptomPill(
                    key: Key('period-detail-symptom-${symptom.id}'),
                    symptom: symptom.symptom,
                    onTap: onManageSymptoms,
                  ),
              ],
            ),
          const SizedBox(height: CiclaSpace.md),
          OutlinedButton(
            key: Key('add-period-symptom-${dateKey(date)}'),
            onPressed: onManageSymptoms,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 44),
              textStyle: const TextStyle(
                fontFamily: ciclaFontFamily,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: const Text('Administrar síntomas'),
          ),
        ],
      ),
    );
  }
}
