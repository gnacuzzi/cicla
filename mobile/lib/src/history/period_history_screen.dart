import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_app_bar.dart';
import '../theme/cicla_theme.dart';
import '../theme/cicla_feedback_panel.dart';
import 'period_detail_screen.dart';

class PeriodHistoryScreen extends StatefulWidget {
  const PeriodHistoryScreen({super.key, required this.apiClient});

  final CiclaApiClient apiClient;

  @override
  State<PeriodHistoryScreen> createState() => _PeriodHistoryScreenState();
}

class _PeriodHistoryScreenState extends State<PeriodHistoryScreen> {
  List<PeriodRegistration> _periods = [];
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final periods =
          List<PeriodRegistration>.of(await widget.apiClient.getPeriods())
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
      appBar: ciclaAppBar(context, 'Historial de períodos'),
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
                  else if (_periods.isEmpty)
                    const CiclaFeedbackPanel(
                      icon: Icons.water_drop_outlined,
                      title: 'Todavía no registraste períodos.',
                      description: 'Cuando registres un inicio en el calendario, lo vas a encontrar acá.',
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
                              _PeriodRow(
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

String _days(int days) => '$days ${days == 1 ? 'día' : 'días'}';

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
          child: _Stat(label: 'Duración promedio', value: _days(average)),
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

class _PeriodRow extends StatelessWidget {
  const _PeriodRow({
    required this.period,
    required this.current,
    required this.last,
    required this.onTap,
  });

  final PeriodRegistration period;
  final bool current, last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    key: Key('history-period-${period.id}'),
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: CiclaColors.border)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: CiclaColors.menstruationSoft,
              borderRadius: BorderRadius.circular(CiclaRadius.sm),
            ),
            child: const Icon(
              Icons.water_drop_outlined,
              size: 20,
              color: CiclaColors.menstruation,
            ),
          ),
          const SizedBox(width: CiclaSpace.sm + 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rangeLabel(period.start, period.end),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: CiclaSpace.xxs),
                Row(
                  children: [
                    ExcludeSemantics(
                      child: Row(
                        children: [
                          for (
                            var i = 0;
                            i < period.durationDays.clamp(0, 10);
                            i++
                          )
                            Container(
                              width: 6,
                              height: 6,
                              margin: const EdgeInsets.only(right: 3),
                              decoration: const BoxDecoration(
                                color: CiclaColors.menstruation,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: CiclaSpace.xxs),
                    Text(
                      _days(period.durationDays),
                      style: CiclaText.secondary,
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (current)
            Container(
              margin: const EdgeInsets.only(right: CiclaSpace.xxs),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: CiclaColors.softRose,
                borderRadius: BorderRadius.circular(CiclaRadius.pill),
              ),
              child: const Text(
                'En curso',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: CiclaColors.primaryStrong,
                ),
              ),
            ),
          const Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: CiclaColors.muted,
          ),
        ],
      ),
    ),
  );
}
