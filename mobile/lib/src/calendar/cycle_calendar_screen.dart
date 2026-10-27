import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../config/app_config.dart';
import '../history/period_history_screen.dart';
import '../home/cycle_sync.dart';
import '../symptoms/day_symptoms.dart';
import '../symptoms/symptom_screen.dart';
import '../theme/cicla_banner.dart';
import '../theme/cicla_theme.dart';
import 'calendar_dates.dart';
import 'cicla_date_picker.dart';
import 'period_start_sheet.dart';

class CycleCalendarScreen extends StatefulWidget {
  const CycleCalendarScreen({
    super.key,
    required this.config,
    required this.apiClient,
    this.today,
    this.sync,
  });

  final AppConfig config;
  final CiclaApiClient apiClient;
  final DateTime? today;

  /// Shared with Inicio when the calendar lives inside the tab bar.
  final CycleSync? sync;

  @override
  State<CycleCalendarScreen> createState() => _CycleCalendarScreenState();
}

class _CycleCalendarScreenState extends State<CycleCalendarScreen> {
  late final DateTime _today;
  late DateTime _month;
  late DateTime _selected;
  final Set<DateTime> _periodStarts = {};
  final Map<int, PeriodRegistration> _periods = {};
  final Map<DateTime, PeriodRegistration> _periodsByDay = {};
  bool _loading = true;
  bool _loadFailed = false;
  bool _pendingRegister = false;
  int _symptomsRevision = 0;
  int _seenRevision = 0;
  double _dragDistance = 0;

  @override
  void initState() {
    super.initState();
    _today = DateUtils.dateOnly(widget.today ?? DateTime.now());
    _selected = _today;
    _month = DateTime(_today.year, _today.month);
    _seenRevision = widget.sync?.revision.value ?? 0;
    widget.sync?.revision.addListener(_onSyncRevision);
    widget.sync?.registerPeriodRequests.addListener(_onRegisterRequest);
    _loadPeriods();
  }

  @override
  void dispose() {
    widget.sync?.revision.removeListener(_onSyncRevision);
    widget.sync?.registerPeriodRequests.removeListener(_onRegisterRequest);
    super.dispose();
  }

  void _onSyncRevision() {
    final revision = widget.sync!.revision.value;
    if (revision == _seenRevision) return;
    _seenRevision = revision;
    _loadPeriods();
  }

  void _onRegisterRequest() {
    if (_loading) {
      _pendingRegister = true;
    } else {
      _registerPeriod();
    }
  }

  /// Tells Inicio that periods changed, without reloading this tab again.
  void _notifyPeriodsChanged() {
    final sync = widget.sync;
    if (sync == null) return;
    _seenRevision = sync.revision.value + 1;
    sync.periodsChanged();
  }

  Future<void> _loadPeriods() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final periods = await widget.apiClient.getPeriods();
      if (!mounted) return;
      setState(() {
        _periodStarts.clear();
        _periods.clear();
        _periodsByDay.clear();
        for (final period in periods) {
          _addPeriod(period);
        }
      });
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
    if (mounted && _pendingRegister && !_loadFailed) {
      _pendingRegister = false;
      await _registerPeriod();
    }
  }

  void _addPeriod(PeriodRegistration period) {
    _periods[period.id] = period;
    _periodStarts.add(DateUtils.dateOnly(period.start));
    for (final date in period.menstruationDates) {
      final previous = _periodsByDay[date];
      if (previous == null || !period.start.isBefore(previous.start)) {
        _periodsByDay[date] = period;
      }
    }
  }

  void _moveMonth(int step) {
    setState(() => _month = DateTime(_month.year, _month.month + step));
  }

  void _goToToday() {
    setState(() {
      _month = DateTime(_today.year, _today.month);
      _selected = _today;
    });
  }

  Future<void> _openHistory() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PeriodHistoryScreen(apiClient: widget.apiClient),
      ),
    );
    if (!mounted) return;
    await _loadPeriods();
    _notifyPeriodsChanged();
  }

  Future<void> _openSymptoms() async {
    // Registering is a task of its own: it covers the tab bar until done.
    await Navigator.of(context, rootNavigator: widget.sync != null).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            SymptomScreen(apiClient: widget.apiClient, date: _selected),
      ),
    );
    if (mounted) setState(() => _symptomsRevision++);
  }

  /// Tapping a day only selects it; its card shows symptoms and actions.
  void _selectDay(DateTime day) => setState(() {
    _selected = day;
    _month = DateTime(day.year, day.month);
  });

  Future<void> _registerPeriod() async {
    if (_loading || _loadFailed) return;
    final day = await showDialog<DateTime>(
      context: context,
      builder: (_) => CiclaDatePicker(
        initialDate: _today,
        firstDate: DateTime(1),
        title: 'INICIO DE PERÍODO',
        showDuration: false,
        selectableDay: (date) => !_periodsByDay.containsKey(date),
      ),
    );
    if (day != null && mounted) await _openDay(day, offerExtension: false);
  }

  PeriodRegistration? _previousPeriod(DateTime day) {
    final candidates =
        _periods.values.where((period) {
          final end = period.end;
          final gap = DateTime.utc(
            day.year,
            day.month,
            day.day,
          ).difference(DateTime.utc(end.year, end.month, end.day)).inDays;
          return gap == 1 || gap == 2;
        }).toList()..sort((a, b) {
          final byEnd = b.end.compareTo(a.end);
          return byEnd == 0 ? b.id.compareTo(a.id) : byEnd;
        });
    return candidates.isEmpty ? null : candidates.first;
  }

  Future<void> _openDay(DateTime day, {bool offerExtension = true}) async {
    if (_loading || _loadFailed) return;
    setState(() {
      _selected = day;
      _month = DateTime(day.year, day.month);
    });
    bool deleted = false;
    bool changed = false;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => PeriodStartSheet(
        date: day,
        apiClient: widget.apiClient,
        registration: _periodsByDay[day],
        previousPeriod: offerExtension && !_periodsByDay.containsKey(day)
            ? _previousPeriod(day)
            : null,
        onDeleted: () => deleted = true,
        onUpdated: (updated) {
          changed = true;
          setState(() {
            _periods[updated.id] = updated;
            final periods = _periods.values.toList();
            _periodStarts.clear();
            _periodsByDay.clear();
            for (final period in periods) {
              _addPeriod(period);
            }
          });
        },
        onSave: () async {
          final registration = await widget.apiClient.createPeriod(day);
          changed = true;
          if (mounted) {
            setState(() => _addPeriod(registration));
          }
        },
      ),
    );
    if (!mounted) return;
    if (deleted) await _loadPeriods();
    if (deleted || changed) _notifyPeriodsChanged();
    if (!mounted) return;
    if (saved == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Inicio de período guardado · ${dateLabel(day)}'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final monthName = monthNames[_month.month - 1];
    final ready = !_loading && !_loadFailed;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                CiclaSpace.md + CiclaSpace.xxs,
                CiclaSpace.md,
                CiclaSpace.md + CiclaSpace.xxs,
                CiclaSpace.xl,
              ),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          'Calendario',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Historial de períodos',
                      onPressed: _openHistory,
                      style: IconButton.styleFrom(
                        backgroundColor: CiclaColors.surface,
                        side: const BorderSide(
                          color: CiclaColors.border,
                          width: 1.5,
                        ),
                      ),
                      icon: const Icon(Icons.history_rounded, size: 20),
                    ),
                    const SizedBox(width: CiclaSpace.xs),
                    OutlinedButton(
                      key: const Key('go-to-today'),
                      onPressed: _goToToday,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        textStyle: const TextStyle(
                          fontFamily: ciclaFontFamily,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: const Text('Hoy'),
                    ),
                  ],
                ),
                const SizedBox(height: CiclaSpace.md),
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
                  decoration: BoxDecoration(
                    color: CiclaColors.surface,
                    borderRadius: BorderRadius.circular(CiclaRadius.lg),
                    boxShadow: CiclaShadows.card,
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          _MonthButton(
                            buttonKey: const Key('previous-month'),
                            tooltip: 'Mes anterior',
                            icon: Icons.chevron_left_rounded,
                            onPressed: () => _moveMonth(-1),
                          ),
                          Expanded(
                            child: Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 6,
                              children: [
                                Text(
                                  '${monthName[0].toUpperCase()}${monthName.substring(1)}',
                                  key: const Key('month-label'),
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '${_month.year}',
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w500,
                                    color: CiclaColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _MonthButton(
                            buttonKey: const Key('next-month'),
                            tooltip: 'Mes siguiente',
                            icon: Icons.chevron_right_rounded,
                            onPressed: () => _moveMonth(1),
                          ),
                        ],
                      ),
                      const SizedBox(height: CiclaSpace.sm),
                      Row(
                        children: [
                          for (final day in ['L', 'M', 'M', 'J', 'V', 'S', 'D'])
                            Expanded(
                              child: Center(
                                child: Text(
                                  day,
                                  style: const TextStyle(
                                    color: CiclaColors.muted,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: CiclaSpace.xs),
                      GestureDetector(
                        key: const Key('calendar-grid'),
                        behavior: HitTestBehavior.opaque,
                        onHorizontalDragStart: (_) => _dragDistance = 0,
                        onHorizontalDragUpdate: (details) =>
                            _dragDistance += details.delta.dx,
                        onHorizontalDragEnd: (details) {
                          final velocity = details.primaryVelocity ?? 0;
                          if (_dragDistance.abs() > 35 ||
                              velocity.abs() > 200) {
                            _moveMonth(
                              (_dragDistance == 0 ? velocity : _dragDistance) <
                                      0
                                  ? 1
                                  : -1,
                            );
                          }
                        },
                        child: AnimatedSize(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOut,
                          child: _CalendarGrid(
                            month: _month,
                            today: _today,
                            selected: _selected,
                            periodStarts: _periodStarts,
                            menstruationDays: _periodsByDay.keys.toSet(),
                            onDayTap: ready ? _selectDay : null,
                          ),
                        ),
                      ),
                      const SizedBox(height: CiclaSpace.sm),
                      const Divider(height: 1, color: CiclaColors.border),
                      const SizedBox(height: CiclaSpace.sm),
                      const Wrap(
                        spacing: CiclaSpace.md,
                        runSpacing: CiclaSpace.xs,
                        children: [
                          _Legend(
                            label: 'Período registrado',
                            fill: CiclaColors.menstruationSoft,
                          ),
                          _Legend(label: 'Hoy', fill: CiclaColors.primary),
                          _Legend(
                            label: 'Día elegido',
                            ring: CiclaColors.primary,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (_loading) ...[
                  const SizedBox(height: CiclaSpace.sm),
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox.square(
                        dimension: 12,
                        child: CircularProgressIndicator(strokeWidth: 1.5),
                      ),
                      SizedBox(width: CiclaSpace.xs),
                      Flexible(
                        child: Text(
                          'Cargando tus registros…',
                          style: CiclaText.secondary,
                        ),
                      ),
                    ],
                  ),
                ] else if (_loadFailed) ...[
                  const SizedBox(height: CiclaSpace.sm),
                  CiclaBanner(
                    message: 'No pudimos cargar tus registros.',
                    tone: CiclaBannerTone.error,
                    children: [
                      TextButton(
                        onPressed: _loadPeriods,
                        child: const Text('Reintentar'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: CiclaSpace.md),
                _SelectedDayCard(
                  day: _selected,
                  period: ready ? _periodsByDay[_selected] : null,
                  apiClient: widget.apiClient,
                  symptomsRevision: _symptomsRevision,
                  onPeriodAction: ready ? () => _openDay(_selected) : null,
                  onRegisterSymptom: _openSymptoms,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MonthButton extends StatelessWidget {
  const _MonthButton({
    required this.buttonKey,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });
  final Key buttonKey;
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    key: buttonKey,
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: CiclaColors.surfaceSoft,
      minimumSize: const Size(44, 44),
    ),
    icon: Icon(icon),
  );
}

class _SelectedDayCard extends StatelessWidget {
  const _SelectedDayCard({
    required this.day,
    required this.period,
    required this.apiClient,
    required this.symptomsRevision,
    required this.onPeriodAction,
    required this.onRegisterSymptom,
  });
  final DateTime day;
  final PeriodRegistration? period;
  final CiclaApiClient apiClient;
  final int symptomsRevision;

  /// Opens the period sheet for [day]: to register it, or to see, edit or
  /// delete the period it belongs to.
  final VoidCallback? onPeriodAction;
  final VoidCallback onRegisterSymptom;

  @override
  Widget build(BuildContext context) {
    final period = this.period;
    final periodDay = period == null
        ? null
        : DateTime.utc(day.year, day.month, day.day)
                  .difference(
                    DateTime.utc(
                      period.start.year,
                      period.start.month,
                      period.start.day,
                    ),
                  )
                  .inDays +
              1;
    final weekday = weekdayNames[day.weekday - 1];
    return Container(
      key: const Key('selected-day'),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        color: CiclaColors.surface,
        borderRadius: BorderRadius.circular(CiclaRadius.lg),
        boxShadow: CiclaShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${weekday[0].toUpperCase()}${weekday.substring(1)} ${day.day} de ${monthNames[day.month - 1]}',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontSize: 17),
          ),
          const SizedBox(height: CiclaSpace.xxs),
          Text(
            periodDay == null
                ? 'Sin período registrado'
                : 'Período · día $periodDay',
            style: CiclaText.secondary.copyWith(
              fontWeight: FontWeight.w600,
              color: periodDay == null
                  ? CiclaColors.muted
                  : CiclaColors.menstruation,
            ),
          ),
          const SizedBox(height: CiclaSpace.md),
          const Divider(height: 1, color: CiclaColors.border),
          const SizedBox(height: CiclaSpace.sm),
          Text(
            'SÍNTOMAS',
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: CiclaColors.muted),
          ),
          const SizedBox(height: CiclaSpace.xs),
          DaySymptoms(
            date: day,
            apiClient: apiClient,
            revision: symptomsRevision,
            emptyMessage: 'Todavía no registraste síntomas este día.',
          ),
          const SizedBox(height: CiclaSpace.md),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('day-period-action'),
                  onPressed: onPeriodAction,
                  icon: const Icon(Icons.water_drop_outlined, size: 18),
                  label: Text(
                    period == null ? 'Registrar período' : 'Ver período',
                    textAlign: TextAlign.center,
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: CiclaSpace.sm,
                      vertical: CiclaSpace.sm,
                    ),
                    textStyle: const TextStyle(
                      fontFamily: ciclaFontFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: CiclaSpace.sm),
              Expanded(
                child: FilledButton.icon(
                  onPressed: onRegisterSymptom,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text(
                    'Registrar síntoma',
                    textAlign: TextAlign.center,
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 52),
                    padding: const EdgeInsets.symmetric(
                      horizontal: CiclaSpace.sm,
                      vertical: CiclaSpace.sm,
                    ),
                    textStyle: const TextStyle(
                      fontFamily: ciclaFontFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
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

class _CalendarGrid extends StatelessWidget {
  const _CalendarGrid({
    required this.month,
    required this.today,
    required this.selected,
    required this.periodStarts,
    required this.menstruationDays,
    required this.onDayTap,
  });

  final DateTime month;
  final DateTime today;
  final DateTime? selected;
  final Set<DateTime> periodStarts;
  final Set<DateTime> menstruationDays;
  final ValueChanged<DateTime>? onDayTap;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month);
    final offset = first.weekday - 1;
    final days = DateTime(month.year, month.month + 1, 0).day;
    final cells = ((offset + days + 6) ~/ 7) * 7;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: cells,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        mainAxisSpacing: 6,
        crossAxisSpacing: 4,
      ),
      itemBuilder: (context, index) {
        final date = DateTime(month.year, month.month, 1 - offset + index);
        final inMonth = date.month == month.month;
        final registered = menstruationDays.contains(date);
        final isStart = periodStarts.contains(date);
        final isToday = date == today;
        final isSelected = date == selected;
        final fade = inMonth ? 1.0 : 0.45;
        final background = isToday
            ? CiclaColors.primary
            : registered
            ? CiclaColors.menstruationSoft.withValues(alpha: fade)
            : Colors.transparent;
        final foreground = isToday
            ? CiclaColors.surface
            : registered
            ? CiclaColors.menstruation.withValues(alpha: inMonth ? 1 : 0.6)
            : inMonth
            ? CiclaColors.text
            : CiclaColors.muted.withValues(alpha: 0.55);
        // Today is filled; the chosen day gets a ring (also around today).
        final ring = isSelected
            ? BorderSide(
                color: isToday
                    ? CiclaColors.primaryStrong
                    : CiclaColors.primary,
                width: 2,
              )
            : BorderSide.none;
        return Semantics(
          label:
              '${dateLabel(date)}${isToday ? ', hoy' : ''}${isStart
                  ? ', inicio de período registrado'
                  : registered
                  ? ', día de período registrado'
                  : ''}',
          button: true,
          selected: isSelected,
          enabled: onDayTap != null,
          excludeSemantics: true,
          child: Material(
            color: background,
            shape: CircleBorder(side: ring),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: Key('day-${dateKey(date)}'),
              onTap: onDayTap == null ? null : () => onDayTap!(date),
              child: Center(
                child: Text(
                  '${date.day}',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: isToday || registered || isSelected
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: foreground,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.label, this.fill, this.ring});
  final String label;
  final Color? fill;
  final Color? ring;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: fill,
          shape: BoxShape.circle,
          border: ring == null ? null : Border.all(color: ring!, width: 1.5),
        ),
      ),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: CiclaColors.muted,
          ),
        ),
      ),
    ],
  );
}
