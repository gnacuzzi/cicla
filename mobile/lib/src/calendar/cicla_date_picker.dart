import 'package:flutter/material.dart';

import '../theme/cicla_theme.dart';
import 'calendar_dates.dart';

/// Opens the date picker as a bottom sheet and returns the chosen day.
Future<DateTime?> showCiclaDatePicker(
  BuildContext context, {
  required DateTime initialDate,
  required DateTime firstDate,
  DateTime? lastDate,
  required String title,
}) => showModalBottomSheet<DateTime>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: CiclaColors.background,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
  ),
  builder: (_) => CiclaDatePicker(
    initialDate: initialDate,
    firstDate: firstDate,
    lastDate: lastDate,
    title: title,
  ),
);

class CiclaDatePicker extends StatefulWidget {
  const CiclaDatePicker({
    super.key,
    required this.initialDate,
    required this.firstDate,
    this.lastDate,
    required this.title,
  });

  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime? lastDate;
  final String title;

  @override
  State<CiclaDatePicker> createState() => _CiclaDatePickerState();
}

class _CiclaDatePickerState extends State<CiclaDatePicker> {
  late DateTime _selected = DateUtils.dateOnly(widget.initialDate);
  late DateTime _month = DateTime(_selected.year, _selected.month);
  bool _choosingYear = false;

  DateTime get _lastDate => widget.lastDate ?? DateTime(9999, 12, 31);
  DateTime get _firstMonth =>
      DateTime(widget.firstDate.year, widget.firstDate.month);
  DateTime get _lastMonth => DateTime(_lastDate.year, _lastDate.month);

  bool _isSelectable(DateTime date) =>
      !date.isBefore(DateUtils.dateOnly(widget.firstDate)) &&
      !date.isAfter(_lastDate);

  void _moveMonth(int step) => setState(() {
    _month = DateTime(_month.year, _month.month + step);
  });

  void _chooseYear(int year) => setState(() {
    var month = DateTime(year, _month.month);
    if (month.isAfter(_lastMonth)) month = _lastMonth;
    if (month.isBefore(_firstMonth)) month = _firstMonth;
    _month = month;
    _choosingYear = false;
  });

  @override
  Widget build(BuildContext context) {
    final name = monthNames[_month.month - 1];
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(20, 10, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 5,
              decoration: BoxDecoration(
                color: CiclaColors.border,
                borderRadius: BorderRadius.circular(CiclaRadius.pill),
              ),
            ),
          ),
          const SizedBox(height: CiclaSpace.sm),
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: 'Cerrar',
                onPressed: () => Navigator.of(context).pop(),
                style: IconButton.styleFrom(
                  backgroundColor: CiclaColors.surface,
                  minimumSize: const Size(44, 44),
                  side: const BorderSide(color: CiclaColors.border),
                ),
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
            ],
          ),
          const SizedBox(height: CiclaSpace.sm),
          Flexible(
            child: SingleChildScrollView(
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
                decoration: BoxDecoration(
                  color: CiclaColors.surface,
                  borderRadius: BorderRadius.circular(CiclaRadius.lg),
                  boxShadow: CiclaShadows.card,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        _MonthButton(
                          tooltip: 'Mes anterior',
                          icon: Icons.chevron_left_rounded,
                          onPressed:
                              !_choosingYear && _month.isAfter(_firstMonth)
                              ? () => _moveMonth(-1)
                              : null,
                        ),
                        Expanded(
                          child: TextButton(
                            key: const Key('picker-choose-year'),
                            onPressed: () =>
                                setState(() => _choosingYear = !_choosingYear),
                            style: TextButton.styleFrom(
                              foregroundColor: CiclaColors.text,
                              minimumSize: const Size(0, 44),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text.rich(
                                    TextSpan(
                                      text:
                                          '${name[0].toUpperCase()}${name.substring(1)} ',
                                      children: [
                                        TextSpan(
                                          text: '${_month.year}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w500,
                                            color: CiclaColors.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Icon(
                                  _choosingYear
                                      ? Icons.expand_less_rounded
                                      : Icons.expand_more_rounded,
                                  size: 18,
                                  color: CiclaColors.muted,
                                ),
                              ],
                            ),
                          ),
                        ),
                        _MonthButton(
                          tooltip: 'Mes siguiente',
                          icon: Icons.chevron_right_rounded,
                          onPressed:
                              !_choosingYear && _month.isBefore(_lastMonth)
                              ? () => _moveMonth(1)
                              : null,
                        ),
                      ],
                    ),
                    const SizedBox(height: CiclaSpace.xs),
                    if (_choosingYear)
                      _YearGrid(
                        firstYear: widget.firstDate.year,
                        lastYear: _lastDate.year,
                        selectedYear: _month.year,
                        onSelected: _chooseYear,
                      )
                    else
                      _MonthGrid(
                        month: _month,
                        selected: _selected,
                        isSelectable: _isSelectable,
                        onSelected: (date) => setState(() => _selected = date),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: CiclaSpace.md),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: TextButton.styleFrom(
                    foregroundColor: CiclaColors.primaryStrong,
                    minimumSize: const Size(0, 56),
                  ),
                  child: const Text('Cancelar'),
                ),
              ),
              const SizedBox(width: CiclaSpace.xs),
              Expanded(
                flex: 2,
                child: FilledButton(
                  key: const Key('confirm-date'),
                  onPressed: _isSelectable(_selected)
                      ? () => Navigator.of(context).pop(_selected)
                      : null,
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
                  child: Text(
                    'Elegir ${_selected.day} de ${monthNames[_selected.month - 1]}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MonthButton extends StatelessWidget {
  const _MonthButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: CiclaColors.surfaceSoft,
      disabledBackgroundColor: CiclaColors.surfaceSoft.withValues(alpha: 0.5),
      minimumSize: const Size(44, 44),
    ),
    icon: Icon(icon, size: 20),
  );
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.selected,
    required this.isSelectable,
    required this.onSelected,
  });

  final DateTime month;
  final DateTime selected;
  final bool Function(DateTime) isSelectable;
  final ValueChanged<DateTime> onSelected;

  @override
  Widget build(BuildContext context) {
    final offset = month.weekday - 1;
    final days = DateTime(month.year, month.month + 1, 0).day;
    final cells = ((offset + days) / 7).ceil() * 7;
    final today = DateUtils.dateOnly(DateTime.now());
    final extent =
        44 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4);
    return Column(
      children: [
        Row(
          children: [
            for (final label in ['L', 'M', 'X', 'J', 'V', 'S', 'D'])
              Expanded(
                child: Center(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: CiclaColors.muted,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: CiclaSpace.xxs),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: cells,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisExtent: extent,
          ),
          itemBuilder: (context, index) {
            final day = index - offset + 1;
            if (day < 1 || day > days) return const SizedBox.shrink();
            final date = DateTime(month.year, month.month, day);
            final enabled = isSelectable(date);
            final isSelected = DateUtils.isSameDay(date, selected);
            final isToday = DateUtils.isSameDay(date, today);
            return Semantics(
              label: '${dateLabel(date)}${isToday ? ', hoy' : ''}',
              button: true,
              selected: isSelected,
              enabled: enabled,
              child: ExcludeSemantics(
                child: Center(
                  child: SizedBox.square(
                    dimension: 40,
                    child: Material(
                      color: isSelected
                          ? CiclaColors.primary
                          : Colors.transparent,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: Key('picker-day-${dateKey(date)}'),
                        onTap: enabled ? () => onSelected(date) : null,
                        child: Center(
                          child: FittedBox(
                            child: Text(
                              '$day',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: isSelected || isToday
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                                color: isSelected
                                    ? CiclaColors.surface
                                    : enabled
                                    ? CiclaColors.text
                                    : const Color(0xFFC9BDC3),
                                decoration: isToday && !isSelected
                                    ? TextDecoration.underline
                                    : null,
                                decorationColor: CiclaColors.lilac,
                                decorationThickness: 2,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _YearGrid extends StatefulWidget {
  const _YearGrid({
    required this.firstYear,
    required this.lastYear,
    required this.selectedYear,
    required this.onSelected,
  });

  final int firstYear;
  final int lastYear;
  final int selectedYear;
  final ValueChanged<int> onSelected;

  @override
  State<_YearGrid> createState() => _YearGridState();
}

class _YearGridState extends State<_YearGrid> {
  static const _rowExtent = 52.0;

  // Newest years first, starting scrolled to the selected one.
  late final _controller = ScrollController(
    initialScrollOffset:
        ((widget.lastYear - widget.selectedYear) ~/ 3 - 1).clamp(0, 1 << 20) *
        _rowExtent,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: _rowExtent * 5,
    child: GridView.builder(
      controller: _controller,
      itemCount: widget.lastYear - widget.firstYear + 1,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisExtent: _rowExtent,
      ),
      itemBuilder: (context, index) {
        final year = widget.lastYear - index;
        final selected = year == widget.selectedYear;
        return Padding(
          padding: const EdgeInsets.all(4),
          child: Material(
            color: selected ? CiclaColors.primary : CiclaColors.surfaceSoft,
            borderRadius: BorderRadius.circular(CiclaRadius.pill),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: Key('picker-year-$year'),
              onTap: () => widget.onSelected(year),
              child: Center(
                child: Text(
                  '$year',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: selected ? CiclaColors.surface : CiclaColors.text,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}
