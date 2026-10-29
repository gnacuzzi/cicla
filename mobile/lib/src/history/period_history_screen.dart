import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../calendar/period_calendar_editor.dart';
import '../theme/cicla_app_bar.dart';
import '../theme/cicla_theme.dart';
import '../theme/cicla_feedback_panel.dart';
import '../home/cycle_sync.dart';
import 'medical_history_filters.dart';
import 'medical_history_state.dart';
import 'period_detail_screen.dart';
import 'period_row.dart';

class PeriodHistoryScreen extends StatefulWidget {
  const PeriodHistoryScreen({
    super.key,
    required this.apiClient,
    this.initialDateRange,
    this.onDateRangeChanged,
    this.allowAdding = false,
  });

  final CiclaApiClient apiClient;
  final bool allowAdding;
  final MedicalHistoryDateRange? initialDateRange;
  final ValueChanged<MedicalHistoryDateRange?>? onDateRangeChanged;

  @override
  State<PeriodHistoryScreen> createState() => _PeriodHistoryScreenState();
}

class _PeriodHistoryScreenState extends State<PeriodHistoryScreen> {
  List<PeriodRegistration> _periods = [];
  bool _loading = true;
  bool _failed = false;
  CycleSync? _sync;

  /// Only the date range applies to periods.
  MedicalHistoryFilters _filters = const MedicalHistoryFilters.none();

  @override
  void initState() {
    super.initState();
    _filters = MedicalHistoryFilters(dateRange: widget.initialDateRange);
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final sync = CycleSyncScope.maybeOf(context);
    if (sync == _sync) return;
    _sync?.revision.removeListener(_load);
    _sync = sync?..revision.addListener(_load);
  }

  @override
  void dispose() {
    _sync?.revision.removeListener(_load);
    super.dispose();
  }

  /// Reloads in place: once the list is shown, it stays until the new one
  /// arrives, so an edit elsewhere shows up without a spinner.
  Future<void> _load() async {
    final shown = !_loading && !_failed;
    setState(() {
      _loading = !shown;
      _failed = false;
    });
    try {
      final range = _filters.dateRange;
      final loaded = range == null
          ? await widget.apiClient.getPeriods()
          : await widget.apiClient.getPeriodsBetween(range.from, range.to);
      final periods = List<PeriodRegistration>.of(loaded)
        ..sort((a, b) {
          final byDate = b.start.compareTo(a.start);
          return byDate == 0 ? b.id.compareTo(a.id) : byDate;
        });
      if (mounted) setState(() => _periods = periods);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _filter(MedicalHistoryFilters filters) {
    setState(() {
      _filters = filters;
      // A different interval is a different list, not a refresh of this one.
      _loading = true;
    });
    widget.onDateRangeChanged?.call(filters.dateRange);
    _load();
  }

  Future<void> _addPeriod() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final saved = await openPeriodEditor(
      context,
      apiClient: widget.apiClient,
      focus: today,
      today: today,
    );
    if (!mounted || !saved) return;
    if (_sync != null) {
      _sync!.periodsChanged();
    } else {
      await _load();
    }
  }

  Future<void> _open(PeriodRegistration period) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            PeriodDetailScreen(period: period, apiClient: widget.apiClient),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    final years = <int, List<PeriodRegistration>>{};
    for (final period in _periods) {
      (years[period.start.year] ??= []).add(period);
    }
    return Scaffold(
      appBar: ciclaAppBar(
        context,
        'Historial de períodos',
        actions: [
          MedicalHistoryFilterButton(
            filters: _filters,
            onApply: _filter,
            title: 'Filtrar períodos',
          ),
          const SizedBox(width: CiclaSpace.md),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                children: [
                  if (widget.allowAdding) ...[
                    FilledButton.icon(
                      key: const Key('history-add-period'),
                      onPressed: _loading ? null : _addPeriod,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Agregar período'),
                    ),
                    const SizedBox(height: CiclaSpace.md),
                  ],
                  if (_filters.isActive) ...[
                    MedicalHistoryActiveFilters(
                      filters: _filters,
                      onApply: _filter,
                    ),
                    const SizedBox(height: CiclaSpace.md),
                  ],
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_failed)
                    CiclaFeedbackPanel(
                      icon: Icons.cloud_off_outlined,
                      title: 'No pudimos cargar tu historial.',
                      description: 'Revisá tu conexión e intentá de nuevo.',
                      actionLabel: 'Reintentar',
                      onAction: _load,
                    )
                  else if (_periods.isEmpty && _filters.isActive)
                    const CiclaFeedbackPanel(
                      icon: Icons.event_busy_outlined,
                      title: 'No hay períodos en el intervalo elegido.',
                      description: 'Probá con otras fechas o quitá el filtro.',
                    )
                  else if (_periods.isEmpty)
                    const CiclaFeedbackPanel(
                      icon: Icons.water_drop_outlined,
                      title: 'Todavía no registraste períodos.',
                      description:
                          'Agregá un período para empezar tu historial.',
                    )
                  else ...[
                    Text(
                      '${_periods.length} ${_periods.length == 1 ? 'período registrado' : 'períodos registrados'}',
                      style: CiclaText.secondary,
                    ),
                    const SizedBox(height: CiclaSpace.md),
                    _HistoryStats(periods: _periods),
                    for (final entry in years.entries) ...[
                      const SizedBox(height: CiclaSpace.lg - CiclaSpace.xxs),
                      Padding(
                        padding: const EdgeInsets.only(
                          left: CiclaSpace.xxs,
                          bottom: CiclaSpace.xs + 2,
                        ),
                        child: Semantics(
                          header: true,
                          child: Text(
                            '${entry.key}',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: CiclaColors.muted),
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: CiclaColors.surface,
                          borderRadius: BorderRadius.circular(CiclaRadius.lg),
                          boxShadow: CiclaShadows.card,
                        ),
                        child: Column(
                          children: [
                            for (var i = 0; i < entry.value.length; i++)
                              PeriodRow(
                                key: Key('history-period-${entry.value[i].id}'),
                                period: entry.value[i],
                                current:
                                    !entry.value[i].start.isAfter(today) &&
                                    !today.isAfter(entry.value[i].end),
                                last: i == entry.value.length - 1,
                                onTap: () => _open(entry.value[i]),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HistoryStats extends StatelessWidget {
  const _HistoryStats({required this.periods});
  final List<PeriodRegistration> periods;

  @override
  Widget build(BuildContext context) {
    final average =
        (periods.fold<int>(0, (sum, period) => sum + period.durationDays) /
                periods.length)
            .round();
    final last = periods.first.start;
    return Row(
      children: [
        Expanded(
          child: _Stat(
            label: 'Duración promedio',
            value: durationLabel(average),
          ),
        ),
        const SizedBox(width: CiclaSpace.sm),
        Expanded(
          child: _Stat(
            label: 'Último inicio',
            value: '${last.day} ${monthNames[last.month - 1].substring(0, 3)}',
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label, value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(CiclaSpace.md),
    decoration: BoxDecoration(
      color: CiclaColors.surface,
      borderRadius: BorderRadius.circular(CiclaRadius.md),
      boxShadow: CiclaShadows.card,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: CiclaText.secondary),
        const SizedBox(height: CiclaSpace.xxs),
        Text(
          value,
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w300,
            letterSpacing: -0.6,
            color: CiclaColors.primaryStrong,
          ),
        ),
      ],
    ),
  );
}
