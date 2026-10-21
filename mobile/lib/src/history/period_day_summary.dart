import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_theme.dart';

class PeriodDaySummary extends StatelessWidget {
  const PeriodDaySummary({
    super.key,
    required this.period,
    required this.symptoms,
    required this.onAddSymptom,
    required this.onEditSymptom,
  });

  final PeriodRegistration period;
  final List<SymptomRegistration> symptoms;
  final ValueChanged<DateTime> onAddSymptom;
  final ValueChanged<SymptomRegistration>? onEditSymptom;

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
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (dates.length > 1) ...[
          const Text(
            'Deslizá para recorrer los días de tu período.',
            style: TextStyle(
              color: CiclaColors.muted,
              fontSize: 13,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 16),
        ],
        LayoutBuilder(
          key: const Key('period-day-scroll'),
          builder: (context, constraints) {
            final cardWidth =
                constraints.maxWidth - (dates.length > 1 ? 24 : 0);
            return SingleChildScrollView(
              key: PageStorageKey(
                'period-days-${period.id}-${period.startDate}-${period.durationDays}',
              ),
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var index = 0; index < dates.length; index++) ...[
                    if (index > 0) const SizedBox(width: 12),
                    SizedBox(
                      width: cardWidth,
                      child: _DaySummaryCard(
                        date: dates[index],
                        day: index + 1,
                        totalDays: dates.length,
                        symptoms: byDate[dateKey(dates[index])] ?? [],
                        onAddSymptom: () => onAddSymptom(dates[index]),
                        onEditSymptom: onEditSymptom,
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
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
    required this.onAddSymptom,
    required this.onEditSymptom,
  });
  final DateTime date;
  final int day;
  final int totalDays;
  final List<SymptomRegistration> symptoms;
  final VoidCallback onAddSymptom;
  final ValueChanged<SymptomRegistration>? onEditSymptom;

  @override
  Widget build(BuildContext context) {
    final boundary = totalDays == 1
        ? 'Inicio y fin'
        : day == 1
        ? 'Inicio'
        : day == totalDays
        ? 'Finalización'
        : null;
    return Container(
      key: Key('period-detail-day-${dateKey(date)}'),
      constraints: const BoxConstraints(minHeight: 260),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: CiclaColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: CiclaColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Día $day de $totalDays',
                style: const TextStyle(
                  color: CiclaColors.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (boundary != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: CiclaColors.softRose,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    boundary,
                    style: const TextStyle(
                      color: CiclaColors.primary,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text(dateLabel(date), style: editorialStyle.copyWith(fontSize: 24)),
          const SizedBox(height: 20),
          const Divider(height: 1, color: CiclaColors.border),
          const SizedBox(height: 18),
          const Text(
            'Síntomas',
            style: TextStyle(color: CiclaColors.muted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          if (symptoms.isEmpty)
            const Text(
              'No registraste síntomas este día.',
              style: TextStyle(
                color: CiclaColors.muted,
                fontSize: 14,
                height: 1.6,
              ),
            ),
          for (final symptom in symptoms)
            Padding(
              key: Key('period-detail-symptom-${symptom.id}'),
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.spa_outlined,
                    size: 18,
                    color: CiclaColors.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      symptom.symptom,
                      style: const TextStyle(
                        color: CiclaColors.text,
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                  ),
                  IconButton.outlined(
                    key: Key('edit-summary-symptom-${symptom.id}'),
                    tooltip: 'Editar síntoma',
                    onPressed: onEditSymptom == null
                        ? null
                        : () => onEditSymptom!(symptom),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    color: CiclaColors.primary,
                  ),
                ],
              ),
            ),
          const SizedBox(height: 18),
          Center(
            child: TextButton(
              key: Key('add-period-symptom-${dateKey(date)}'),
              onPressed: onAddSymptom,
              child: const Text('Agregar síntoma'),
            ),
          ),
        ],
      ),
    );
  }
}
