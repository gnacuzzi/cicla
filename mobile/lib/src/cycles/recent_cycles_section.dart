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
    this.action,
    this.onCyclesLoaded,
  });

  final CiclaApiClient apiClient;
  final int revision;
  final DateTime? currentStart;
  final DateTime? today;

  /// Optional link next to the title, such as "Ver todos".
  final Widget? action;
  final ValueChanged<List<CompletedCycle>>? onCyclesLoaded;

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
      if (mounted && version == _loadVersion) {
        setState(() => _cycles = cycles);
        widget.onCyclesLoaded?.call(cycles);
      }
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
      Row(
        children: [
          Expanded(
            child: Text(
              'Tus últimos ciclos',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          ?widget.action,
        ],
      ),
      const SizedBox(height: CiclaSpace.sm),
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
            color: CiclaColors.surfaceSoft,
            borderRadius: BorderRadius.circular(CiclaRadius.lg),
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
    final radius = BorderRadius.circular(CiclaRadius.md);
    return Container(
      key: isCurrent
          ? const Key('current-cycle')
          : Key('recent-cycle-${dateKey(start)}'),
      width: double.infinity,
      decoration: BoxDecoration(
        color: CiclaColors.surface,
        borderRadius: radius,
        boxShadow: CiclaShadows.card,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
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
            padding: const EdgeInsets.fromLTRB(16, 16, 12, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: isCurrent
                        ? CiclaColors.softRose
                        : CiclaColors.surfaceSoft,
                    borderRadius: BorderRadius.circular(CiclaRadius.sm),
                  ),
                  child: Icon(
                    Icons.water_drop_outlined,
                    size: 20,
                    color: isCurrent
                        ? CiclaColors.primaryStrong
                        : CiclaColors.muted,
                  ),
                ),
                const SizedBox(width: CiclaSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _date('Inicio', start),
                      const SizedBox(height: CiclaSpace.xxs),
                      if (end != null)
                        _date('Fin', end)
                      else
                        Container(
                          margin: const EdgeInsets.only(top: CiclaSpace.xxs),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: CiclaColors.softRose,
                            borderRadius: BorderRadius.circular(
                              CiclaRadius.pill,
                            ),
                          ),
                          child: const Text(
                            'En curso',
                            style: TextStyle(
                              color: CiclaColors.primaryStrong,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      const SizedBox(height: CiclaSpace.xs),
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Flexible(
                            child: Text(
                              'Ver detalle',
                              style: TextStyle(
                                color: CiclaColors.primaryStrong,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          SizedBox(width: CiclaSpace.xxs),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: CiclaColors.primaryStrong,
                            size: 20,
                          ),
                        ],
                      ),
                    ],
                  ),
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
        width: 44,
        child: Text(label, style: CiclaText.secondary.copyWith(height: 1.6)),
      ),
      const SizedBox(width: CiclaSpace.xs),
      Expanded(
        child: Text(
          dateLabel(date),
          style: const TextStyle(
            color: CiclaColors.text,
            fontSize: 15,
            fontWeight: FontWeight.w600,
            height: 1.45,
          ),
        ),
      ),
    ],
  );
}
