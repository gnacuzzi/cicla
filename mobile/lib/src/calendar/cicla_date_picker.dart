import 'package:flutter/material.dart';

import '../theme/cicla_theme.dart';
import 'calendar_dates.dart';

class CiclaDatePicker extends StatefulWidget {
  const CiclaDatePicker({
    super.key,
    required this.initialDate,
    required this.firstDate,
    this.lastDate,
    this.periodStart,
    this.periodEnd,
    this.selectingPeriodStart = false,
    this.title = 'ÚLTIMO DÍA',
    this.showDuration = true,
    this.allowYearSelection = false,
    this.onConfirm,
    this.selectableDay,
    this.beforeConfirm,
    this.errorMessage = 'No pudimos guardar la finalización. Intentá de nuevo.',
  });

  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime? lastDate;
  final DateTime? periodStart;
  final DateTime? periodEnd;
  final bool selectingPeriodStart;
  final String title;
  final bool showDuration;
  final bool allowYearSelection;
  final Future<void> Function(DateTime)? onConfirm;
  final bool Function(DateTime)? selectableDay;
  final Future<bool> Function(DateTime)? beforeConfirm;
  final String errorMessage;

  @override
  State<CiclaDatePicker> createState() => _CiclaDatePickerState();
}

class _CiclaDatePickerState extends State<CiclaDatePicker> {
  late DateTime _selected = widget.initialDate;
  late DateTime _month = DateTime(_selected.year, _selected.month);

  bool _saving = false;
  bool _failed = false;
  DateTime get _lastDate => widget.lastDate ?? DateTime(9999, 12, 31);

  Future<void> _pickYear() async {
    final year = await showDialog<int>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: CiclaColors.background,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        child: SizedBox(
          width: 320,
          height: 360,
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('Elegí el año'),
              ),
              Expanded(
                child: YearPicker(
                  firstDate: widget.firstDate,
                  lastDate: _lastDate,
                  selectedDate: _month,
                  onChanged: (date) => Navigator.of(context).pop(date.year),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancelar'),
              ),
            ],
          ),
        ),
      ),
    );
    if (year == null || !mounted) return;
    setState(() {
      _month = DateTime(year, _month.month);
      final lastMonth = DateTime(_lastDate.year, _lastDate.month);
      final firstMonth = DateTime(
        widget.firstDate.year,
        widget.firstDate.month,
      );
      if (_month.isAfter(lastMonth)) _month = lastMonth;
      if (_month.isBefore(firstMonth)) _month = firstMonth;
    });
  }

  int get _duration =>
      DateTime.utc(_selected.year, _selected.month, _selected.day)
          .difference(
            DateTime.utc(
              widget.firstDate.year,
              widget.firstDate.month,
              widget.firstDate.day,
            ),
          )
          .inDays +
      1;

  bool _isSelectable(DateTime date) =>
      !date.isBefore(widget.firstDate) &&
      !date.isAfter(_lastDate) &&
      (widget.selectableDay?.call(date) ?? true);

  Future<void> _confirm() async {
    if (_saving || !_isSelectable(_selected)) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      if (widget.beforeConfirm != null &&
          !await widget.beforeConfirm!(_selected)) {
        if (mounted) setState(() => _saving = false);
        return;
      }
      if (!mounted) return;
      await widget.onConfirm?.call(_selected);
      if (mounted) Navigator.of(context).pop(_selected);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
    }
  }

  void _moveMonth(int step) => setState(() {
    _month = DateTime(_month.year, _month.month + step);
  });

  @override
  Widget build(BuildContext context) {
    final firstMonth = DateTime(widget.firstDate.year, widget.firstDate.month);
    final lastMonth = DateTime(_lastDate.year, _lastDate.month);
    final offset = _month.weekday - 1;
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    final cells = ((offset + days) / 7).ceil() * 7;
    final today = DateUtils.dateOnly(DateTime.now());
    final name = monthNames[_month.month - 1];
    return PopScope(
      canPop: !_saving,
      child: Dialog(
        backgroundColor: CiclaColors.background,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      widget.title,
                      style: const TextStyle(
                        fontSize: 10,
                        letterSpacing: 2.2,
                        fontWeight: FontWeight.w600,
                        color: CiclaColors.muted,
                      ),
                    ),
                    Text(
                      dateLabel(_selected),
                      key: const Key('period-end-date'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w500,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.fromLTRB(8, 12, 8, 16),
                  decoration: BoxDecoration(
                    color: CiclaColors.surface,
                    border: Border.all(color: CiclaColors.border),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'Mes anterior',
                            onPressed: !_saving && _month.isAfter(firstMonth)
                                ? () => _moveMonth(-1)
                                : null,
                            icon: const Icon(Icons.chevron_left_rounded),
                          ),
                          Expanded(
                            child: Column(
                              children: [
                                Text(
                                  '${name[0].toUpperCase()}${name.substring(1)}',
                                  style: editorialStyle.copyWith(fontSize: 26),
                                ),
                                if (widget.allowYearSelection)
                                  TextButton(
                                    onPressed: _saving ? null : _pickYear,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text('${_month.year}'),
                                        const Icon(
                                          Icons.expand_more_rounded,
                                          size: 18,
                                        ),
                                      ],
                                    ),
                                  )
                                else
                                  Text(
                                    '${_month.year}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: CiclaColors.muted,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Mes siguiente',
                            onPressed: !_saving && _month.isBefore(lastMonth)
                                ? () => _moveMonth(1)
                                : null,
                            icon: const Icon(Icons.chevron_right_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          for (final label in [
                            'L',
                            'M',
                            'M',
                            'J',
                            'V',
                            'S',
                            'D',
                          ])
                            Expanded(
                              child: Center(
                                child: Text(
                                  label,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: CiclaColors.muted,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: cells,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 7,
                              mainAxisSpacing: 6,
                              crossAxisSpacing: 3,
                            ),
                        itemBuilder: (context, index) {
                          final day = index - offset + 1;
                          if (day < 1 || day > days) {
                            return const SizedBox.shrink();
                          }
                          final date = DateTime(_month.year, _month.month, day);
                          final hasPeriod =
                              widget.periodStart != null &&
                              widget.periodEnd != null;
                          final rangeStart = hasPeriod
                              ? (widget.selectingPeriodStart
                                    ? _selected
                                    : widget.periodStart!)
                              : widget.firstDate;
                          final rangeEnd = hasPeriod
                              ? (widget.selectingPeriodStart
                                    ? widget.periodEnd!
                                    : _selected)
                              : _selected;
                          final inPeriod =
                              (hasPeriod || widget.showDuration) &&
                              !date.isBefore(rangeStart) &&
                              !date.isAfter(rangeEnd);
                          final enabled = !_saving && _isSelectable(date);
                          final selected = DateUtils.isSameDay(date, _selected);
                          return Semantics(
                            label:
                                '${dateLabel(date)}${inPeriod ? ', día del período' : ''}',
                            button: true,
                            selected: selected,
                            enabled: enabled,
                            child: ExcludeSemantics(
                              child: Material(
                                color: selected
                                    ? CiclaColors.primary
                                    : inPeriod
                                    ? (hasPeriod
                                          ? CiclaColors.softRose
                                          : CiclaColors.blush)
                                    : CiclaColors.background,
                                shape: CircleBorder(
                                  side: DateUtils.isSameDay(date, today)
                                      ? const BorderSide(
                                          color: CiclaColors.primary,
                                        )
                                      : BorderSide.none,
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  key: Key('picker-day-${dateKey(date)}'),
                                  onTap: enabled
                                      ? () => setState(() {
                                          _selected = date;
                                          _failed = false;
                                        })
                                      : null,
                                  child: Center(
                                    child: Text(
                                      '$day',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: selected
                                            ? CiclaColors.surface
                                            : enabled
                                            ? CiclaColors.text
                                            : CiclaColors.border,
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
                  ),
                ),
                if (widget.showDuration) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Duración: $_duration ${DateUtils.isSameDay(_selected, widget.firstDate) ? 'día' : 'días'}',
                    style: const TextStyle(
                      fontSize: 13,
                      color: CiclaColors.muted,
                    ),
                  ),
                ],
                if (_failed) ...[
                  const SizedBox(height: 12),
                  Text(
                    widget.errorMessage,
                    style: const TextStyle(
                      color: CiclaColors.error,
                      fontSize: 13,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: _saving
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: const Text('Cancelar'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: _saving || !_isSelectable(_selected)
                            ? null
                            : _confirm,
                        child: Text(
                          _saving
                              ? 'Guardando…'
                              : widget.onConfirm == null
                              ? 'Aceptar'
                              : 'Guardar',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
