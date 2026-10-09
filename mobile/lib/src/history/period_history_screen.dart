import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_theme.dart';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Historial de períodos',
          style: editorialStyle.copyWith(fontSize: 24),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
                children: [
                  Text(
                    'Cada registro cuenta.',
                    style: editorialStyle.copyWith(fontSize: 32),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Consultá las fechas, duraciones y síntomas de tus períodos.',
                    style: TextStyle(height: 1.6, color: CiclaColors.muted),
                  ),
                  const SizedBox(height: 26),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_failed) ...[
                    const Text('No pudimos cargar tu historial.'),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: _load,
                      child: const Text('Reintentar'),
                    ),
                  ] else if (_periods.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: CiclaColors.softRose,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.water_drop_outlined),
                          SizedBox(height: 16),
                          Text('Todavía no registraste períodos.'),
                          SizedBox(height: 8),
                          Text(
                            'Cuando registres un inicio en el calendario, lo vas a encontrar acá.',
                            style: TextStyle(
                              height: 1.6,
                              color: CiclaColors.muted,
                            ),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    Text(
                      '${_periods.length} ${_periods.length == 1 ? 'período registrado' : 'períodos registrados'}',
                      style: const TextStyle(color: CiclaColors.muted),
                    ),
                    const SizedBox(height: 16),
                    for (final period in _periods) ...[
                      _PeriodCard(
                        period: period,
                        onTap: () async {
                          await Navigator.of(context).push<void>(
                            MaterialPageRoute(
                              builder: (_) => PeriodDetailScreen(
                                period: period,
                                apiClient: widget.apiClient,
                              ),
                            ),
                          );
                          if (mounted) await _load();
                        },
                      ),
                      const SizedBox(height: 14),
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

class _PeriodCard extends StatelessWidget {
  const _PeriodCard({required this.period, required this.onTap});

  final PeriodRegistration period;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: Key('history-period-${period.id}'),
      decoration: BoxDecoration(
        color: CiclaColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: CiclaColors.border),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.water_drop_outlined,
                      color: CiclaColors.menstruation,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${period.durationDays} ${period.durationDays == 1 ? 'día' : 'días'}',
                        style: editorialStyle.copyWith(fontSize: 25),
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, size: 20),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'Duración',
                  style: TextStyle(fontSize: 11, color: CiclaColors.muted),
                ),
                const SizedBox(height: 18),
                const Divider(height: 1, color: CiclaColors.border),
                const SizedBox(height: 16),
                _DateDetail(label: 'Inicio', date: period.start),
                const SizedBox(height: 12),
                _DateDetail(label: 'Fin', date: period.end),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DateDetail extends StatelessWidget {
  const _DateDetail({required this.label, required this.date});

  final String label;
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: CiclaColors.muted),
        ),
        const SizedBox(height: 3),
        Text(dateLabel(date), style: const TextStyle(fontSize: 14)),
      ],
    );
  }
}
