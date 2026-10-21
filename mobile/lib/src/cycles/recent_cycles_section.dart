import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_theme.dart';
import 'cycle_detail_screen.dart';

class RecentCyclesSection extends StatefulWidget {
  const RecentCyclesSection({
    super.key,
    required this.apiClient,
    this.revision = 0,
    this.currentStart,
    this.today,
  });

  final CiclaApiClient apiClient;
  final int revision;
  final DateTime? currentStart;
  final DateTime? today;

  @override
  State<RecentCyclesSection> createState() => _RecentCyclesSectionState();
}

class _RecentCyclesSectionState extends State<RecentCyclesSection> {
  List<CompletedCycle> _cycles = [];
  bool _loading = true;
  bool _failed = false;
  int _loadVersion = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(RecentCyclesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.apiClient != widget.apiClient ||
        oldWidget.revision != widget.revision) {
      _load();
    }
  }

  Future<void> _load() async {
    final version = ++_loadVersion;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final cycles = await widget.apiClient.getRecentCompletedCycles();
      if (mounted && version == _loadVersion) setState(() => _cycles = cycles);
    } catch (_) {
      if (mounted && version == _loadVersion) setState(() => _failed = true);
    } finally {
      if (mounted && version == _loadVersion) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    key: const Key('recent-cycles-section'),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Tus últimos ciclos', style: editorialStyle.copyWith(fontSize: 23)),
      const SizedBox(height: 16),
      if (widget.currentStart != null) ...[
        _card(context, start: widget.currentStart!),
        const SizedBox(height: 12),
      ],
      if (_loading)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Row(
            children: [
              SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 1.5),
              ),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Cargando tus ciclos…',
                  style: TextStyle(color: CiclaColors.muted),
                ),
              ),
            ],
          ),
        )
      else if (_failed) ...[
        const Text(
          'No pudimos cargar tus ciclos.',
          style: TextStyle(color: CiclaColors.muted, height: 1.6),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          key: const Key('retry-recent-cycles'),
          onPressed: _load,
          child: const Text('Reintentar'),
        ),
      ] else if (_cycles.isEmpty && widget.currentStart == null)
        Container(
          key: const Key('recent-cycles-empty'),
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: CiclaColors.softRose,
            borderRadius: BorderRadius.circular(24),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Todavía no tenés ciclos completos registrados.',
                style: TextStyle(color: CiclaColors.text, height: 1.6),
              ),
              SizedBox(height: 8),
              Text(
                'Un ciclo se completa cuando registrás el inicio de tu próximo período.',
                style: TextStyle(
                  color: CiclaColors.muted,
                  fontSize: 13,
                  height: 1.6,
                ),
              ),
            ],
          ),
        )
      else
        for (final cycle in _cycles.take(
          widget.currentStart == null ? 3 : 2,
        )) ...[
          _card(context, start: cycle.start, end: cycle.end),
          const SizedBox(height: 12),
        ],
    ],
  );

  Widget _card(BuildContext context, {required DateTime start, DateTime? end}) {
    final isCurrent = end == null;
    return Container(
      key: isCurrent
          ? const Key('current-cycle')
          : Key('recent-cycle-${dateKey(start)}'),
      width: double.infinity,
      decoration: BoxDecoration(
        color: CiclaColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: CiclaColors.border),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => CycleDetailScreen(
                start: start,
                end: end ?? widget.today ?? DateUtils.dateOnly(DateTime.now()),
                isCurrent: isCurrent,
                apiClient: widget.apiClient,
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _date('Inicio', start),
                const SizedBox(height: 12),
                if (end != null)
                  _date('Fin', end)
                else
                  const Text(
                    'En curso',
                    style: TextStyle(color: CiclaColors.primary, fontSize: 14),
                  ),
                const SizedBox(height: 12),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: Text(
                        'Ver detalle',
                        style: TextStyle(
                          color: CiclaColors.primary,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    SizedBox(width: 8),
                    Icon(
                      Icons.chevron_right,
                      color: CiclaColors.primary,
                      size: 20,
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

  Widget _date(String label, DateTime date) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 48,
        child: Text(
          label,
          style: const TextStyle(
            color: CiclaColors.muted,
            fontSize: 12,
            height: 1.6,
          ),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          dateLabel(date),
          style: const TextStyle(
            color: CiclaColors.text,
            fontSize: 14,
            height: 1.5,
          ),
        ),
      ),
    ],
  );
}
