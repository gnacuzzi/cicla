import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../calendar/calendar_dates.dart';
import '../theme/cicla_theme.dart';

class CycleReviewCalendar extends StatefulWidget {
  const CycleReviewCalendar({
    super.key,
    required this.start,
    required this.end,
    required this.selected,
    required this.periodDays,
    required this.symptomDates,
    required this.onSelected,
  });

  final DateTime start;
  final DateTime end;
  final DateTime selected;
  final Set<String> periodDays;
  final Set<String> symptomDates;
  final ValueChanged<DateTime> onSelected;

  @override
  State<CycleReviewCalendar> createState() => _CycleReviewCalendarState();
}

class _CycleReviewCalendarState extends State<CycleReviewCalendar> {
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    _month = DateTime(widget.selected.year, widget.selected.month);
  }

  @override
  Widget build(BuildContext context) {
    final offset = _month.weekday - 1;
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    final firstMonth = DateTime(widget.start.year, widget.start.month);
    final lastMonth = DateTime(widget.end.year, widget.end.month);
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${monthNames[_month.month - 1]} de ${_month.year}',
                style: editorialStyle.copyWith(fontSize: 22),
              ),
            ),
            IconButton(
              tooltip: 'Mes anterior del ciclo',
              onPressed: _month.isAfter(firstMonth)
                  ? () => setState(
                      () => _month = DateTime(_month.year, _month.month - 1),
                    )
                  : null,
              icon: const Icon(Icons.chevron_left),
            ),
            IconButton(
              tooltip: 'Mes siguiente del ciclo',
              onPressed: _month.isBefore(lastMonth)
                  ? () => setState(
                      () => _month = DateTime(_month.year, _month.month + 1),
                    )
                  : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final day in ['L', 'M', 'X', 'J', 'V', 'S', 'D'])
              Expanded(
                child: Center(
                  child: Text(
                    day,
                    style: const TextStyle(
                      fontSize: 12,
                      color: CiclaColors.muted,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: ((offset + days + 6) ~/ 7) * 7,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 6,
            crossAxisSpacing: 4,
            mainAxisExtent: math.max(
              48,
              MediaQuery.textScalerOf(context).scale(14) + 25,
            ),
          ),
          itemBuilder: (context, index) {
            final day = index - offset + 1;
            if (day < 1 || day > days) return const SizedBox.shrink();
            final date = DateTime(_month.year, _month.month, day);
            final inCycle =
                !date.isBefore(widget.start) && !date.isAfter(widget.end);
            final key = dateKey(date);
            final period = inCycle && widget.periodDays.contains(key);
            final symptoms = inCycle && widget.symptomDates.contains(key);
            final selected = date == widget.selected;
            return Semantics(
              label:
                  '${dateLabel(date)}${period ? ', período' : ''}${symptoms ? ', con síntomas' : ''}',
              selected: selected,
              button: inCycle,
              enabled: inCycle,
              excludeSemantics: true,
              child: Material(
                color: period
                    ? CiclaColors.primary
                    : inCycle
                    ? CiclaColors.softRose
                    : Colors.transparent,
                shape: CircleBorder(
                  side: selected
                      ? const BorderSide(color: CiclaColors.text, width: 1.5)
                      : BorderSide.none,
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: Key('cycle-day-$key'),
                  onTap: inCycle ? () => widget.onSelected(date) : null,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$day',
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.2,
                          letterSpacing: 0,
                          color: period
                              ? CiclaColors.surface
                              : inCycle
                              ? CiclaColors.text
                              : CiclaColors.muted.withValues(alpha: 0.4),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Container(
                        key: symptoms ? Key('cycle-symptoms-$key') : null,
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: symptoms
                              ? CiclaColors.success
                              : Colors.transparent,
                          border: symptoms
                              ? Border.all(color: CiclaColors.surface)
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        const Wrap(
          spacing: 18,
          runSpacing: 8,
          children: [
            _Legend(color: CiclaColors.primary, label: 'Período'),
            _Legend(color: CiclaColors.success, label: 'Con síntomas'),
          ],
        ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.circle, color: color, size: 10),
      const SizedBox(width: 6),
      Text(
        label,
        style: const TextStyle(fontSize: 12, color: CiclaColors.muted),
      ),
    ],
  );
}
