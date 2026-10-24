import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../theme/cicla_theme.dart';
import 'biomarker_evolution_chart.dart';

typedef BiomarkerEvolutionLoader = Future<BiomarkerEvolution> Function();

/// Cards load independently as they enter the list, so a failure in one
/// biomarker doesn't prevent the patient from consulting the others.
class BiomarkerEvolutionCard extends StatefulWidget {
  const BiomarkerEvolutionCard({
    super.key,
    required this.apiClient,
    required this.code,
    required this.name,
    required this.onOpen,
    this.loadEvolution,
  });

  final CiclaApiClient apiClient;
  final String code;
  final String name;
  final ValueChanged<BiomarkerEvolution> onOpen;
  final BiomarkerEvolutionLoader? loadEvolution;

  @override
  State<BiomarkerEvolutionCard> createState() => _BiomarkerEvolutionCardState();
}

class _BiomarkerEvolutionCardState extends State<BiomarkerEvolutionCard>
    with AutomaticKeepAliveClientMixin {
  BiomarkerEvolution? _evolution;
  bool _loading = true;
  bool _failed = false;
  int _version = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant BiomarkerEvolutionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.apiClient != widget.apiClient ||
        oldWidget.code != widget.code ||
        oldWidget.loadEvolution != widget.loadEvolution) {
      _load();
    }
  }

  Future<void> _load() async {
    final version = ++_version;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final evolution =
          await (widget.loadEvolution?.call() ??
              widget.apiClient.getBiomarkerEvolution(widget.code));
      if (!mounted || version != _version) return;
      setState(() {
        _evolution = evolution;
        _loading = false;
      });
    } catch (_) {
      if (mounted && version == _version) {
        setState(() {
          _failed = true;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final evolution = _evolution;
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            evolution?.displayName ?? widget.name,
            style: editorialStyle.copyWith(fontSize: 25),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_failed) ...[
            const Text('No pudimos cargar la evolución de este biomarcador.'),
            const SizedBox(height: 12),
            OutlinedButton(
              key: ValueKey('retry-biomarker-${widget.code}'),
              onPressed: _load,
              child: const Text('Reintentar'),
            ),
          ] else if (evolution != null) ...[
            Text(
              '${evolution.measurements.length} ${evolution.measurements.length == 1 ? 'medición registrada' : 'mediciones registradas'}',
              style: const TextStyle(color: CiclaColors.muted),
            ),
            const SizedBox(height: 12),
            if (evolution.series.isEmpty)
              const Text(
                'No hay mediciones comparables para graficar. Podés consultar los resultados en la tabla.',
                style: TextStyle(height: 1.5),
              )
            else ...[
              if (evolution.series.length > 1) ...[
                const Text(
                  'Las distintas unidades se muestran por separado.',
                  style: TextStyle(fontSize: 12, color: CiclaColors.muted),
                ),
                const SizedBox(height: 12),
              ],
              for (final series in evolution.series) ...[
                BiomarkerEvolutionChart(
                  key: ValueKey('evolution-chart-${widget.code}-${series.key}'),
                  series: series,
                  measurements: evolution.measurements,
                  onOpen: () => widget.onOpen(evolution),
                ),
                const SizedBox(height: 12),
              ],
            ],
            TextButton.icon(
              key: ValueKey('open-measurements-${widget.code}'),
              onPressed: () => widget.onOpen(evolution),
              icon: const Icon(Icons.table_rows_outlined),
              label: const Text('Ver mediciones por fecha'),
            ),
          ],
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: CiclaColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(24),
      side: const BorderSide(color: CiclaColors.border),
    ),
    child: Padding(padding: const EdgeInsets.all(20), child: child),
  );
}
