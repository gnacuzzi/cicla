import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../analysis/blood_analysis_history_screen.dart';
import '../analysis/biomarker_evolution_screen.dart';
import '../api/cicla_api_client.dart';
import '../config/app_config.dart';
import '../history/period_history_screen.dart';
import '../history/period_detail_screen.dart';
import '../symptoms/symptom_screen.dart';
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
    this.onOpenProfile,
  });

  final AppConfig config;
  final CiclaApiClient apiClient;
  final DateTime? today;
  final VoidCallback? onOpenProfile;

  @override
  State<CycleCalendarScreen> createState() => _CycleCalendarScreenState();
}

class _CycleCalendarScreenState extends State<CycleCalendarScreen> {
  late final DateTime _today;
  late DateTime _month;
  late DateTime _selected;
  bool _dayOpen = false;
  final Set<DateTime> _periodStarts = {};
  final Map<int, PeriodRegistration> _periods = {};
  final Map<DateTime, PeriodRegistration> _periodsByDay = {};
  bool _loading = true;
  bool _loadFailed = false;
  double _dragDistance = 0;

  @override
  void initState() {
    super.initState();
    _today = DateUtils.dateOnly(widget.today ?? DateTime.now());
    _selected = _today;
    _month = DateTime(_today.year, _today.month);
    _loadPeriods();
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
    if (mounted) await _loadPeriods();
  }

  void _openBloodAnalysisHistory() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BloodAnalysisHistoryScreen(apiClient: widget.apiClient),
      ),
    );
  }

  void _openBiomarkerEvolution() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BiomarkerEvolutionScreen(apiClient: widget.apiClient),
      ),
    );
  }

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
      _dayOpen = true;
      _month = DateTime(day.year, day.month);
    });
    bool deleted = false;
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
        onUpdated: (updated) => setState(() {
          _periods[updated.id] = updated;
          final periods = _periods.values.toList();
          _periodStarts.clear();
          _periodsByDay.clear();
          for (final period in periods) {
            _addPeriod(period);
          }
        }),
        onSave: () async {
          final registration = await widget.apiClient.createPeriod(day);
          if (mounted) {
            setState(() => _addPeriod(registration));
          }
        },
      ),
    );
    if (!mounted) return;
    setState(() => _dayOpen = false);
    if (deleted) await _loadPeriods();
    if (!mounted) return;
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Inicio de período guardado · ${dateLabel(day)}',
            style: const TextStyle(color: CiclaColors.text),
          ),
          backgroundColor: CiclaColors.blush,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final history = _periods.values.toList()
      ..sort((a, b) {
        final byDate = b.start.compareTo(a.start);
        return byDate == 0 ? b.id.compareTo(a.id) : byDate;
      });
    final monthName = monthNames[_month.month - 1];
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox.square(
                          dimension: 29,
                          child: CustomPaint(painter: _CycleMark()),
                        ),
                        const SizedBox(width: 9),
                        Text(
                          'cicla',
                          style: editorialStyle.copyWith(
                            fontSize: 33,
                            letterSpacing: -1.8,
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        IconButton(
                          tooltip: 'Estudios médicos',
                          onPressed: _openBloodAnalysisHistory,
                          icon: const Icon(Icons.biotech_outlined),
                        ),
                        IconButton(
                          key: const Key('open-biomarker-evolution'),
                          tooltip: 'Evolución de biomarcadores',
                          onPressed: _openBiomarkerEvolution,
                          icon: const Icon(Icons.show_chart_rounded),
                        ),
                        IconButton(
                          tooltip: 'Historial de períodos',
                          onPressed: _openHistory,
                          icon: const Icon(Icons.history_rounded),
                        ),
                        if (widget.onOpenProfile != null)
                          IconButton(
                            tooltip: 'Perfil',
                            onPressed: widget.onOpenProfile,
                            icon: const Icon(Icons.person_outline_rounded),
                          ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 30),
                const Text(
                  'MI CALENDARIO',
                  style: TextStyle(
                    fontSize: 10,
                    letterSpacing: 2.2,
                    fontWeight: FontWeight.w600,
                    color: CiclaColors.muted,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Conocé tu ciclo.',
                  style: editorialStyle.copyWith(
                    fontSize: 37,
                    letterSpacing: -1.3,
                  ),
                ),
                const SizedBox(height: 8),
                const SizedBox(height: 26),
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 18),
                  decoration: BoxDecoration(
                    color: CiclaColors.surface,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: CiclaColors.border),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          IconButton(
                            key: const Key('previous-month'),
                            tooltip: 'Mes anterior',
                            onPressed: () => _moveMonth(-1),
                            icon: const Icon(Icons.chevron_left_rounded),
                          ),
                          Expanded(
                            child: Column(
                              children: [
                                Text(
                                  '${monthName[0].toUpperCase()}${monthName.substring(1)}',
                                  key: const Key('month-label'),
                                  style: editorialStyle.copyWith(fontSize: 27),
                                ),
                                const SizedBox(height: 2),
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
                            key: const Key('next-month'),
                            tooltip: 'Mes siguiente',
                            onPressed: () => _moveMonth(1),
                            icon: const Icon(Icons.chevron_right_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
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
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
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
                            selected: _dayOpen ? _selected : null,
                            periodStarts: _periodStarts,
                            menstruationDays: _periodsByDay.keys.toSet(),
                            onDayTap: _loading || _loadFailed ? null : _openDay,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Divider(height: 1, color: CiclaColors.border),
                      const SizedBox(height: 15),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          const _Legend(
                            color: CiclaColors.menstruation,
                            label: 'Período registrado',
                          ),
                          const _Legend(
                            color: CiclaColors.primary,
                            label: 'Hoy',
                            outlined: true,
                          ),
                          TextButton(
                            onPressed: _goToToday,
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                            ),
                            child: const Text(
                              'Ir a hoy',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (_loading) ...[
                  const SizedBox(height: 12),
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox.square(
                        dimension: 12,
                        child: CircularProgressIndicator(strokeWidth: 1.5),
                      ),
                      SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Cargando tus registros…',
                          style: TextStyle(
                            fontSize: 12,
                            color: CiclaColors.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ] else if (_loadFailed) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'No pudimos cargar tus registros.',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                      TextButton(
                        onPressed: _loadPeriods,
                        child: const Text('Reintentar'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _loading || _loadFailed
                            ? null
                            : _registerPeriod,
                        icon: const Icon(Icons.water_drop_rounded, size: 20),
                        label: const Text(
                          'Registrar período',
                          textAlign: TextAlign.center,
                        ),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 64),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          textStyle: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => SymptomScreen(
                              apiClient: widget.apiClient,
                              date: _selected,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.spa_outlined, size: 20),
                        label: const Text(
                          'Registrar síntoma',
                          textAlign: TextAlign.center,
                        ),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 64),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          textStyle: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (history.isNotEmpty) ...[
                  const SizedBox(height: 26),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Tus últimos períodos',
                          style: editorialStyle.copyWith(fontSize: 23),
                        ),
                      ),
                      const SizedBox(width: 12),
                      TextButton(
                        onPressed: _openHistory,
                        child: const Text('Ver todos'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  for (final period in history.take(3))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const CircleAvatar(
                        backgroundColor: CiclaColors.softRose,
                        child: Icon(
                          Icons.water_drop_outlined,
                          color: CiclaColors.menstruation,
                          size: 19,
                        ),
                      ),
                      title: Text(
                        dateLabel(period.start),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      subtitle: Text(
                        '${period.durationDays} ${period.durationDays == 1 ? 'día' : 'días'} · hasta el ${dateLabel(period.end)}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: CiclaColors.muted,
                        ),
                      ),
                      trailing: const Icon(Icons.north_east_rounded, size: 17),
                      onTap: () async {
                        await Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => PeriodDetailScreen(
                              period: period,
                              apiClient: widget.apiClient,
                            ),
                          ),
                        );
                        if (mounted) await _loadPeriods();
                      },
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
        mainAxisSpacing: 8,
        crossAxisSpacing: 5,
      ),
      itemBuilder: (context, index) {
        final date = DateTime(month.year, month.month, 1 - offset + index);
        final inMonth = date.month == month.month;
        final registered = menstruationDays.contains(date);
        final isStart = periodStarts.contains(date);
        final isToday = date == today;
        final isSelected = date == selected;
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
            color: registered
                ? (inMonth
                      ? CiclaColors.menstruation
                      : CiclaColors.menstruation.withValues(alpha: 0.45))
                : inMonth
                ? (isSelected
                      ? CiclaColors.rose
                      : CiclaColors.softRose.withValues(alpha: 0.6))
                : Colors.transparent,
            shape: CircleBorder(
              side: isToday || isSelected
                  ? const BorderSide(color: CiclaColors.primary, width: 1.5)
                  : BorderSide.none,
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: Key('day-${dateKey(date)}'),
              onTap: onDayTap == null ? null : () => onDayTap!(date),
              child: Center(
                child: Text(
                  '${date.day}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isToday || registered
                        ? FontWeight.w600
                        : FontWeight.w400,
                    color: registered
                        ? CiclaColors.surface
                        : inMonth
                        ? CiclaColors.text
                        : CiclaColors.muted.withValues(alpha: 0.55),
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
  const _Legend({
    required this.color,
    required this.label,
    this.outlined = false,
  });
  final Color color;
  final String label;
  final bool outlined;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: outlined ? null : color,
          shape: BoxShape.circle,
          border: outlined ? Border.all(color: color) : null,
        ),
      ),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          label,
          style: const TextStyle(fontSize: 10, color: CiclaColors.muted),
        ),
      ),
    ],
  );
}

class _CycleMark extends CustomPainter {
  const _CycleMark();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round;
    final bounds = Rect.fromLTWH(2, 2, size.width - 4, size.height - 4);
    for (var i = 0; i < 3; i++) {
      paint.color = i == 2 ? CiclaColors.rose : CiclaColors.primary;
      canvas.drawArc(
        bounds,
        -math.pi / 2 + i * 2 * math.pi / 3,
        1.65,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
