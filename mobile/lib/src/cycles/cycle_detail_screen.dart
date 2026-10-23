import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_theme.dart';
import '../theme/cicla_feedback_panel.dart';
import 'cycle_review_calendar.dart';
import 'cycle_symptom_frequency_card.dart';

class CycleDetailScreen extends StatefulWidget {
  const CycleDetailScreen({
    super.key,
    required this.start,
    required this.end,
    this.isCurrent = false,
    required this.apiClient,
  });

  final DateTime start;
  final DateTime end;
  final bool isCurrent;
  final CiclaApiClient apiClient;

  @override
  State<CycleDetailScreen> createState() => _CycleDetailScreenState();
}

class _CycleDetailScreenState extends State<CycleDetailScreen> {
  CycleSymptomSummary? _summary;
  Map<String, List<SymptomRegistration>> _symptomsByDate = {};
  Set<String> _periodDays = {};
  late DateTime _selected;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _selected = widget.isCurrent ? widget.end : widget.start;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      late CycleSymptomSummary summary;
      late List<PeriodRegistration> periods;
      await Future.wait([
        widget.apiClient
            .getCycleSymptoms(widget.start)
            .then((value) => summary = value),
        widget.apiClient.getPeriods().then((value) => periods = value),
      ]);
      final byDate = <String, List<SymptomRegistration>>{};
      for (final symptom in summary.symptoms) {
        (byDate[symptom.date] ??= []).add(symptom);
      }
      if (mounted) {
        setState(() {
          if ((_summary == null && summary.isCurrent) ||
              _selected.isBefore(summary.start) ||
              _selected.isAfter(summary.through)) {
            _selected = summary.isCurrent ? summary.through : summary.start;
          }
          _summary = summary;
          _symptomsByDate = byDate;
          _periodDays = {
            for (final period in periods)
              for (final date in period.menstruationDates)
                if (!date.isBefore(summary.start) &&
                    !date.isAfter(summary.through))
                  dateKey(date),
          };
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final start = _summary?.start ?? widget.start;
    final end = _summary?.through ?? widget.end;
    final isCurrent = _summary?.isCurrent ?? widget.isCurrent;
    final startLabel =
        '${start.day} ${monthNames[start.month - 1].substring(0, 3)}${start.year == end.year ? '' : ' ${start.year}'}';
    final rangeLabel =
        '$startLabel – ${end.day} ${monthNames[end.month - 1].substring(0, 3)} ${end.year}';
    final days =
        DateTime.utc(
          end.year,
          end.month,
          end.day,
        ).difference(DateTime.utc(start.year, start.month, start.day)).inDays +
        1;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          isCurrent ? 'Ciclo actual' : 'Ciclo',
          style: editorialStyle.copyWith(fontSize: 24),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
              children: [
                Text(
                  isCurrent ? 'Desde el ${dateLabel(start)}' : rangeLabel,
                  style: editorialStyle.copyWith(fontSize: 22, height: 1.35),
                ),
                const SizedBox(height: 8),
                Text(
                  isCurrent
                      ? 'En curso · Día $days'
                      : '$days ${days == 1 ? 'día' : 'días'}',
                  style: const TextStyle(color: CiclaColors.muted),
                ),
                const SizedBox(height: 24),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_failed) ...[
                  CiclaFeedbackPanel(
                    icon: Icons.cloud_off_outlined,
                    title: 'No pudimos cargar los registros de este ciclo.',
                    description: 'Revisá tu conexión e intentá de nuevo.',
                    actionLabel: 'Reintentar',
                    onAction: _load,
                  ),
                ] else ...[
                  CycleReviewCalendar(
                    start: start,
                    end: end,
                    selected: _selected,
                    periodDays: _periodDays,
                    symptomDates: _symptomsByDate.keys.toSet(),
                    onSelected: (date) => setState(() => _selected = date),
                  ),
                  const SizedBox(height: 24),
                  Container(
                    key: const Key('cycle-selected-day'),
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: CiclaColors.surface,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: CiclaColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Síntomas del día',
                          style: TextStyle(
                            color: CiclaColors.muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          dateLabel(_selected),
                          style: editorialStyle.copyWith(fontSize: 22),
                        ),
                        const SizedBox(height: 12),
                        if ((_symptomsByDate[dateKey(_selected)] ?? []).isEmpty)
                          const Text(
                            'No registraste síntomas este día.',
                            style: TextStyle(
                              color: CiclaColors.muted,
                              height: 1.6,
                            ),
                          ),
                        for (final symptom
                            in _symptomsByDate[dateKey(_selected)] ??
                                <SymptomRegistration>[])
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.spa_outlined,
                                  color: CiclaColors.success,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(child: Text(symptom.symptom)),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  CycleSymptomFrequencyCard(
                    key: ValueKey(
                      'cycle-frequencies-${_summary!.startDate}-${_summary!.throughDate}',
                    ),
                    frequencies: _summary!.frequencies,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
