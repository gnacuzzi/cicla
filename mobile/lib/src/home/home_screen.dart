import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../calendar/period_calendar_editor.dart';
import '../history/period_detail_screen.dart';
import '../history/period_history_screen.dart';
import '../history/period_row.dart';
import '../symptoms/symptom_screen.dart';
import '../theme/cicla_banner.dart';
import '../theme/cicla_theme.dart';
import 'cycle_sync.dart';

/// Inicio tab: today's cycle status, quick actions and recent cycles.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.apiClient,
    required this.firstName,
    required this.sync,
    required this.onOpenCalendar,
    this.today,
  });

  final CiclaApiClient apiClient;

  /// Updates in place when the profile name changes.
  final ValueListenable<String> firstName;
  final CycleSync sync;
  final VoidCallback onOpenCalendar;

  final DateTime? today;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final DateTime _today = DateUtils.dateOnly(
    widget.today ?? DateTime.now(),
  );
  List<PeriodRegistration> _periods = [];
  CycleSummary? _summary;
  bool _loading = true, _failed = false, _summaryFailed = false;
  int _loadVersion = 0;

  @override
  void initState() {
    super.initState();
    widget.sync.revision.addListener(_reload);
    _loadPeriods();
  }

  @override
  void dispose() {
    widget.sync.revision.removeListener(_reload);
    super.dispose();
  }

  void _reload() => _loadPeriods();

  Future<void> _loadPeriods() async {
    final version = ++_loadVersion;
    // After the first load, a reload keeps the cycle shown until it changes.
    final shown = _summary != null && !_failed;
    setState(() {
      _loading = !shown;
      _failed = false;
      _summaryFailed = false;
    });
    try {
      final periods = await widget.apiClient.getPeriods();
      if (mounted && version == _loadVersion) {
        setState(() => _periods = periods);
      }
      CycleSummary? summary;
      try {
        summary = await widget.apiClient.getCycleSummary();
      } catch (_) {
        if (mounted && version == _loadVersion) {
          setState(() => _summaryFailed = true);
        }
      }
      if (mounted && version == _loadVersion) {
        setState(() => _summary = summary);
      }
    } catch (_) {
      if (mounted && version == _loadVersion) setState(() => _failed = true);
    } finally {
      if (mounted && version == _loadVersion) setState(() => _loading = false);
    }
  }

  Future<void> _openSymptoms() =>
      Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute(
          builder: (_) =>
              SymptomScreen(apiClient: widget.apiClient, date: _today),
        ),
      );

  /// The same period editor as the calendar, on today's month.
  Future<void> _editPeriods() async {
    final saved = await openPeriodEditor(
      context,
      apiClient: widget.apiClient,
      focus: _today,
      today: _today,
    );
    if (saved && mounted) widget.sync.periodsChanged();
  }

  Future<void> _openHistory() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            PeriodHistoryScreen(apiClient: widget.apiClient, allowAdding: true),
      ),
    );
    // History can edit or delete periods; the calendar reloads too.
    if (mounted) widget.sync.periodsChanged();
  }

  Future<void> _openPeriod(PeriodRegistration period) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            PeriodDetailScreen(period: period, apiClient: widget.apiClient),
      ),
    );
    // The detail can edit or delete the period; the calendar reloads too.
    if (mounted) widget.sync.periodsChanged();
  }

  @override
  Widget build(BuildContext context) {
    final weekday = weekdayNames[_today.weekday - 1];
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                Text(
                  '${weekday[0].toUpperCase()}${weekday.substring(1)} ${_today.day} de ${monthNames[_today.month - 1]}',
                  style: CiclaText.secondary.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: CiclaSpace.xxs),
                Semantics(
                  header: true,
                  child: ValueListenableBuilder<String>(
                    valueListenable: widget.firstName,
                    builder: (context, name, _) => Text(
                      'Hola, $name',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ),
                ),
                const SizedBox(height: CiclaSpace.lg - CiclaSpace.xxs),
                if (_loading)
                  const _CycleCardFrame(
                    child: SizedBox(
                      height: 120,
                      child: Center(
                        child: CircularProgressIndicator(
                          color: CiclaColors.surface,
                        ),
                      ),
                    ),
                  )
                else if (_failed)
                  CiclaBanner(
                    message: 'No pudimos cargar tu ciclo.',
                    tone: CiclaBannerTone.error,
                    children: [
                      TextButton(
                        onPressed: _loadPeriods,
                        child: const Text('Reintentar'),
                      ),
                    ],
                  )
                else if (_summaryFailed || _summary == null)
                  CiclaBanner(
                    message: 'No pudimos cargar el resumen de tu ciclo.',
                    tone: CiclaBannerTone.error,
                    children: [
                      TextButton(
                        onPressed: _loadPeriods,
                        child: const Text('Reintentar'),
                      ),
                    ],
                  )
                else
                  _CycleCard(
                    summary: _summary!,
                    onOpenCalendar: widget.onOpenCalendar,
                  ),
                const SizedBox(height: CiclaSpace.md),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('home-period-action'),
                        onPressed: _loading ? null : _editPeriods,
                        icon: const Icon(
                          Icons.edit_calendar_outlined,
                          size: 18,
                        ),
                        label: Text(
                          periodActionLabel(_summary),
                          textAlign: TextAlign.center,
                        ),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: CiclaSpace.sm,
                            vertical: CiclaSpace.sm,
                          ),
                          textStyle: const TextStyle(
                            fontFamily: ciclaFontFamily,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: CiclaSpace.sm),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _openSymptoms,
                        icon: const Icon(Icons.tune_rounded, size: 18),
                        label: const Text(
                          'Administrar síntomas',
                          textAlign: TextAlign.center,
                        ),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 56),
                          padding: const EdgeInsets.symmetric(
                            horizontal: CiclaSpace.sm,
                            vertical: CiclaSpace.sm,
                          ),
                          textStyle: const TextStyle(
                            fontFamily: ciclaFontFamily,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_summary?.averageCycleDays != null &&
                    _summary?.lastCycleDays != null) ...[
                  const SizedBox(height: CiclaSpace.md),
                  _CycleStats(summary: _summary!),
                ],
                const SizedBox(height: CiclaSpace.lg),
                _RecentPeriods(
                  periods: _periods,
                  today: _today,
                  loading: _loading,
                  onSeeAll: _openHistory,
                  onOpen: _openPeriod,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Gradient card with its own aura; the only coloured card in Inicio.
class _CycleCardFrame extends StatelessWidget {
  const _CycleCardFrame({required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(CiclaRadius.lg),
    child: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF7A1BF), Color(0xFFE46A97), Color(0xFFB98AF0)],
          stops: [0, 0.48, 1],
        ),
      ),
      child: Stack(
        children: [
          const Positioned(
            right: -60,
            top: -70,
            child: _Glow(color: Color(0x99FFFFFF), size: 220),
          ),
          const Positioned(
            left: -50,
            bottom: -100,
            child: _Glow(color: Color(0xE6FFC2A8), size: 240),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
            child: child,
          ),
          if (onTap != null)
            Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(onTap: onTap),
              ),
            ),
        ],
      ),
    ),
  );
}

class _Glow extends StatelessWidget {
  const _Glow({required this.color, required this.size});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
      ),
    ),
  );
}

class _CycleCard extends StatelessWidget {
  const _CycleCard({required this.summary, required this.onOpenCalendar});
  final CycleSummary summary;
  final VoidCallback onOpenCalendar;

  static String _dayMonth(DateTime date) =>
      '${date.day} de ${monthNames[date.month - 1]}';

  @override
  Widget build(BuildContext context) {
    const white = CiclaColors.surface;
    final String label, detail;
    String? big;
    if (summary.phase == 'NO_DATA') {
      label = 'Tu ciclo';
      detail = 'Registrá tu período para empezar a ver tu ciclo.';
    } else {
      final start = summary.currentCycleStart!;
      final end = summary.currentPeriodEnd!;
      final day = summary.currentCycleDay!;
      final inPeriod = summary.phase == 'MENSTRUATION';
      label = inPeriod ? 'Período' : 'Ciclo';
      big = 'día $day';
      detail = inPeriod
          ? 'Empezó el ${_dayMonth(start)}.\nRegistrado hasta el ${_dayMonth(end)}.'
          : 'Tu último período empezó el ${_dayMonth(start)}.';
    }
    return Semantics(
      key: const Key('home-cycle-card'),
      container: true,
      button: true,
      label: 'Tu ciclo hoy',
      hint: 'Abre el calendario',
      child: _CycleCardFrame(
        onTap: onOpenCalendar,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          color: white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: CiclaSpace.xxs),
                      if (big != null)
                        Text(
                          big,
                          style: Theme.of(context).textTheme.displayLarge
                              ?.copyWith(color: white, fontSize: 60),
                        )
                      else
                        Text(
                          'Todavía no hay registros',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(color: white),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: CiclaSpace.md),
            Text(
              detail,
              style: const TextStyle(
                color: white,
                fontSize: 13,
                height: 1.45,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CycleStats extends StatelessWidget {
  const _CycleStats({required this.summary});
  final CycleSummary summary;

  static String _days(int days) => '$days ${days == 1 ? 'día' : 'días'}';

  @override
  Widget build(BuildContext context) {
    // Both cards share a height, so the values line up when a label wraps.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _Stat(
              // The backend averages the last three completed cycles.
              label: 'Promedio de tus últimos 3 ciclos',
              value: _days(summary.averageCycleDays!),
            ),
          ),
          const SizedBox(width: CiclaSpace.sm),
          Expanded(
            child: _Stat(
              label: 'Último ciclo',
              value: _days(summary.lastCycleDays!),
            ),
          ),
        ],
      ),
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
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: CiclaText.secondary),
        const SizedBox(height: CiclaSpace.xxs),
        Text(
          value,
          style: const TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w300,
            letterSpacing: -0.6,
            color: CiclaColors.primaryStrong,
          ),
        ),
      ],
    ),
  );
}

/// The last three periods with their real dates; each opens its detail and
/// "Ver todos" opens the full history.
class _RecentPeriods extends StatelessWidget {
  const _RecentPeriods({
    required this.periods,
    required this.today,
    required this.loading,
    required this.onSeeAll,
    required this.onOpen,
  });
  final List<PeriodRegistration> periods;
  final DateTime today;
  final bool loading;
  final VoidCallback onSeeAll;
  final ValueChanged<PeriodRegistration> onOpen;

  @override
  Widget build(BuildContext context) {
    final recent =
        periods.where((period) => !period.start.isAfter(today)).toList()
          ..sort((a, b) => b.start.compareTo(a.start));
    final shown = recent.take(3).toList();
    return Column(
      key: const Key('recent-periods'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  'Tus últimos períodos',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ),
            TextButton(onPressed: onSeeAll, child: const Text('Ver todos')),
          ],
        ),
        const SizedBox(height: CiclaSpace.xs),
        if (!loading && shown.isEmpty)
          Container(
            padding: const EdgeInsets.all(CiclaSpace.md + CiclaSpace.xxs),
            decoration: BoxDecoration(
              color: CiclaColors.surfaceSoft,
              borderRadius: BorderRadius.circular(CiclaRadius.lg),
            ),
            child: const Text(
              'Todavía no registraste períodos.',
              style: CiclaText.secondary,
            ),
          )
        else if (shown.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: CiclaColors.surface,
              borderRadius: BorderRadius.circular(CiclaRadius.lg),
              boxShadow: CiclaShadows.card,
            ),
            // The rows' ripple is drawn on the card rather than under it.
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  for (var i = 0; i < shown.length; i++)
                    PeriodRow(
                      key: Key('home-period-${shown[i].id}'),
                      period: shown[i],
                      current: !today.isAfter(shown[i].end),
                      last: i == shown.length - 1,
                      onTap: () => onOpen(shown[i]),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
