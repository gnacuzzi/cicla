import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../cycles/recent_cycles_section.dart';
import '../history/period_history_screen.dart';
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
    required this.onOpenToday,
    this.today,
  });

  final CiclaApiClient apiClient;

  /// Updates in place when the profile name changes.
  final ValueListenable<String> firstName;
  final CycleSync sync;
  final VoidCallback onOpenCalendar;

  /// Opens today's period sheet in the calendar, as its day card does.
  final VoidCallback onOpenToday;
  final DateTime? today;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final DateTime _today = DateUtils.dateOnly(
    widget.today ?? DateTime.now(),
  );
  List<PeriodRegistration> _periods = [];
  List<CompletedCycle> _cycles = [];
  bool _loading = true, _failed = false;
  int _cyclesRevision = 0, _loadVersion = 0;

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

  void _reload() {
    setState(() => _cyclesRevision++);
    _loadPeriods();
  }

  Future<void> _loadPeriods() async {
    final version = ++_loadVersion;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final periods = await widget.apiClient.getPeriods();
      if (mounted && version == _loadVersion) {
        setState(() => _periods = periods);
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

  Future<void> _openHistory() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PeriodHistoryScreen(apiClient: widget.apiClient),
      ),
    );
    // History can edit or delete periods; the calendar reloads too.
    if (mounted) widget.sync.periodsChanged();
  }

  /// Latest period that started on or before today.
  PeriodRegistration? get _latest {
    PeriodRegistration? latest;
    for (final period in _periods) {
      if (!period.start.isAfter(_today) &&
          (latest == null || period.start.isAfter(latest.start))) {
        latest = period;
      }
    }
    return latest;
  }

  @override
  Widget build(BuildContext context) {
    final latest = _loading || _failed ? null : _latest;
    final inPeriod = latest != null && !_today.isAfter(latest.end);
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
                else
                  _CycleCard(
                    today: _today,
                    latest: latest,
                    onOpenCalendar: widget.onOpenCalendar,
                  ),
                const SizedBox(height: CiclaSpace.md),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('home-period-action'),
                        onPressed: widget.onOpenToday,
                        icon: const Icon(Icons.water_drop_outlined, size: 18),
                        label: Text(
                          inPeriod ? 'Ver período' : 'Registrar período',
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
                if (_cycles.isNotEmpty) ...[
                  const SizedBox(height: CiclaSpace.md),
                  _CycleStats(cycles: _cycles),
                ],
                const SizedBox(height: CiclaSpace.lg),
                RecentCyclesSection(
                  apiClient: widget.apiClient,
                  revision: _cyclesRevision,
                  currentStart: latest?.start,
                  today: _today,
                  onCyclesLoaded: (cycles) => setState(() => _cycles = cycles),
                  action: TextButton(
                    onPressed: _openHistory,
                    child: const Text('Ver todos'),
                  ),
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
  const _CycleCard({
    required this.today,
    required this.latest,
    required this.onOpenCalendar,
  });
  final DateTime today;
  final PeriodRegistration? latest;
  final VoidCallback onOpenCalendar;

  static String _dayMonth(DateTime date) =>
      '${date.day} de ${monthNames[date.month - 1]}';

  @override
  Widget build(BuildContext context) {
    final latest = this.latest;
    const white = CiclaColors.surface;
    final String label, detail;
    String? big;
    if (latest == null) {
      label = 'Tu ciclo';
      detail = 'Registrá tu período para empezar a ver tu ciclo.';
    } else {
      final start = latest.start;
      final day =
          DateTime.utc(today.year, today.month, today.day)
              .difference(DateTime.utc(start.year, start.month, start.day))
              .inDays +
          1;
      final inPeriod = !today.isAfter(latest.end);
      label = inPeriod ? 'Período' : 'Ciclo';
      big = 'día $day';
      detail = inPeriod
          ? 'Empezó el ${_dayMonth(start)}.\nRegistrado hasta el ${_dayMonth(latest.end)}.'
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
  const _CycleStats({required this.cycles});
  final List<CompletedCycle> cycles;

  static int _length(CompletedCycle cycle) =>
      DateTime.utc(cycle.end.year, cycle.end.month, cycle.end.day)
          .difference(
            DateTime.utc(cycle.start.year, cycle.start.month, cycle.start.day),
          )
          .inDays +
      1;

  static String _days(int days) => '$days ${days == 1 ? 'día' : 'días'}';

  @override
  Widget build(BuildContext context) {
    final lengths = cycles.map(_length).toList();
    final average = (lengths.reduce((a, b) => a + b) / lengths.length).round();
    return Row(
      children: [
        Expanded(
          child: _Stat(label: 'Ciclo promedio', value: _days(average)),
        ),
        const SizedBox(width: CiclaSpace.sm),
        Expanded(
          child: _Stat(label: 'Último ciclo', value: _days(lengths.first)),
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
