import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_app_bar.dart';
import '../theme/cicla_feedback_panel.dart';
import '../theme/cicla_retained_scroll_view.dart';
import '../theme/cicla_theme.dart';
import 'biomarker_evolution_chart.dart';
import 'blood_analysis_detail_screen.dart';
import 'blood_analysis_document_screen.dart';
import 'result_classification_badge.dart';
import 'result_classification_explanation.dart';
import 'study_style.dart';

typedef BiomarkerEvolutionLoader = Future<BiomarkerEvolution> Function();

/// One biomarker: its latest measurement, the evolution chart and every
/// measurement as a list, newest first.
class BiomarkerMeasurementsScreen extends StatefulWidget {
  const BiomarkerMeasurementsScreen({
    super.key,
    required this.apiClient,
    required this.biomarkerCode,
    this.name,
    this.initialEvolution,
    this.loadEvolution,
  });

  final CiclaApiClient apiClient;
  final String biomarkerCode;

  /// Shown as the title until the evolution brings the biomarker's name.
  final String? name;
  final BiomarkerEvolution? initialEvolution;
  final BiomarkerEvolutionLoader? loadEvolution;

  @override
  State<BiomarkerMeasurementsScreen> createState() =>
      _BiomarkerMeasurementsScreenState();
}

class _BiomarkerMeasurementsScreenState
    extends State<BiomarkerMeasurementsScreen> {
  BiomarkerEvolution? _evolution;
  String? _seriesKey;
  bool _loading = false;
  bool _failed = false;
  int _version = 0;

  @override
  void initState() {
    super.initState();
    _evolution = widget.initialEvolution;
    if (_evolution == null) _load();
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
              widget.apiClient.getBiomarkerEvolution(widget.biomarkerCode));
      if (!mounted || version != _version) return;
      setState(() {
        _evolution = evolution;
        _loading = false;
      });
    } catch (_) {
      if (mounted && version == _version) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  Future<void> _selectMeasurement(BiomarkerMeasurement measurement) async {
    final action = await showModalBottomSheet<_MeasurementAction>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _MeasurementDetail(measurement: measurement),
    );
    if (!mounted || action == null) return;
    if (action == _MeasurementAction.analysis) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => BloodAnalysisDetailScreen(
            apiClient: widget.apiClient,
            analysisId: measurement.analysisId,
          ),
        ),
      );
      if (mounted) await _load();
    } else {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => BloodAnalysisDocumentScreen(
            apiClient: widget.apiClient,
            analysisId: measurement.analysisId,
            fileName: measurement.documentFileName,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: ciclaAppBar(
      context,
      _evolution?.displayName ?? widget.name ?? 'Biomarcador',
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: RefreshIndicator(
            onRefresh: _load,
            child: CiclaRetainedScrollView(
              key: PageStorageKey('measurements-${widget.biomarkerCode}'),
              contentReady: !_loading && !_failed,
              resetKey: (widget.apiClient, widget.biomarkerCode),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: [
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_failed)
                  CiclaFeedbackPanel(
                    icon: Icons.cloud_off_outlined,
                    title:
                        'No pudimos cargar las mediciones de este biomarcador.',
                    description: 'Revisá tu conexión e intentá de nuevo.',
                    actionLabel: 'Reintentar',
                    onAction: _load,
                  )
                else if (_evolution case final evolution?)
                  ..._content(evolution),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  List<Widget> _content(BiomarkerEvolution evolution) {
    final measurements = List<BiomarkerMeasurement>.of(evolution.measurements)
      ..sort(_newestFirst);
    if (measurements.isEmpty) {
      return const [
        CiclaFeedbackPanel(
          icon: Icons.show_chart_rounded,
          title: 'Este biomarcador todavía no tiene mediciones confirmadas.',
        ),
      ];
    }
    final latest = measurements.first;
    final series = evolution.series;
    final selected = series.isEmpty
        ? null
        : series.firstWhere(
            (item) => item.key == _seriesKey,
            orElse: () => series.firstWhere(
              (item) => item.key == latest.seriesKey,
              orElse: () => series.first,
            ),
          );
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
        child: Text(
          '${measurements.length} ${measurements.length == 1 ? 'medición' : 'mediciones'}',
          style: CiclaText.secondary,
        ),
      ),
      _Card(
        key: const Key('evolution-latest'),
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const StudySectionTitle('Última medición'),
            const SizedBox(height: 6),
            _BigValue(measurement: latest),
            const SizedBox(height: 6),
            Text(
              [
                latest.date == null
                    ? 'Fecha sin informar'
                    : dateLabel(latest.date!),
                if (_hasRange(latest.referenceRange))
                  'Rango ${_range(latest.referenceRange)}',
              ].join(' · '),
              style: CiclaText.secondary,
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      _Card(
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Text(
                'Evolución',
                style: CiclaText.body.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: CiclaSpace.xs),
            if (selected == null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Text(
                  'No hay mediciones comparables para graficar. Podés consultarlas en la lista.',
                  style: CiclaText.secondary,
                ),
              )
            else ...[
              if (series.length > 1) ...[
                Wrap(
                  spacing: CiclaSpace.xs,
                  runSpacing: CiclaSpace.xs,
                  children: [
                    for (final item in series)
                      ChoiceChip(
                        key: ValueKey('evolution-unit-${item.key}'),
                        label: Text(item.unit),
                        selected: item.key == selected.key,
                        onSelected: (_) =>
                            setState(() => _seriesKey = item.key),
                      ),
                  ],
                ),
                const SizedBox(height: CiclaSpace.xs),
              ],
              BiomarkerEvolutionChart(
                key: ValueKey(
                  'evolution-chart-${evolution.code}-${selected.key}',
                ),
                series: selected,
                measurements: evolution.measurements,
                referenceRange: latest.seriesKey == selected.key
                    ? latest.referenceRange
                    : null,
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 18),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: [
            const Expanded(child: StudySectionTitle('Mediciones')),
            Text(
              'Más reciente primero',
              style: CiclaText.secondary.copyWith(fontSize: 12),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      _Card(
        child: Column(
          children: [
            for (final (index, measurement) in measurements.indexed) ...[
              if (index > 0)
                const Divider(
                  height: 1,
                  indent: 16,
                  endIndent: 16,
                  color: CiclaColors.border,
                ),
              _MeasurementRow(
                measurement: measurement,
                onTap: () => _selectMeasurement(measurement),
              ),
            ],
          ],
        ),
      ),
    ];
  }
}

/// Undated measurements go last; ties keep the latest result first.
int _newestFirst(BiomarkerMeasurement a, BiomarkerMeasurement b) {
  if (a.date == null && b.date == null) return b.resultId.compareTo(a.resultId);
  if (a.date == null) return 1;
  if (b.date == null) return -1;
  final byDate = b.date!.compareTo(a.date!);
  return byDate == 0 ? b.resultId.compareTo(a.resultId) : byDate;
}

class _Card extends StatelessWidget {
  const _Card({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: CiclaColors.surface,
      borderRadius: BorderRadius.circular(CiclaRadius.lg),
      boxShadow: CiclaShadows.card,
    ),
    clipBehavior: Clip.antiAlias,
    child: Material(type: MaterialType.transparency, child: child),
  );
}

/// "9 ng/mL" in large type with the classification at the end.
class _BigValue extends StatelessWidget {
  const _BigValue({required this.measurement, this.badgeKey});

  final BiomarkerMeasurement measurement;
  final Key? badgeKey;

  @override
  Widget build(BuildContext context) {
    final unit = _text(measurement.unit, '');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text.rich(
            TextSpan(
              text: _text(measurement.value, 'No informado'),
              style: const TextStyle(
                fontSize: 40,
                height: 1.1,
                fontWeight: FontWeight.w300,
                letterSpacing: -1,
                color: CiclaColors.text,
              ),
              children: [
                if (unit.isNotEmpty)
                  TextSpan(
                    text: ' $unit',
                    style: CiclaText.secondary.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0,
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: CiclaSpace.xs),
        ResultClassificationBadge(
          key: badgeKey,
          classification: measurement.classification,
        ),
      ],
    );
  }
}

class _MeasurementRow extends StatelessWidget {
  const _MeasurementRow({required this.measurement, required this.onTap});

  final BiomarkerMeasurement measurement;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final date = measurement.date;
    final unit = _text(measurement.unit, '');
    final excluded = measurement.plotEligibility != 'ELIGIBLE';
    return InkWell(
      key: Key('evolution-measurement-${measurement.resultId}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    date == null ? 'Sin fecha' : shortDateLabel(date),
                    style: CiclaText.body.copyWith(
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _hasRange(measurement.referenceRange)
                        ? 'Rango ${_range(measurement.referenceRange)}'
                        : 'Rango no informado',
                    key: ValueKey('evolution-range-${measurement.resultId}'),
                    style: CiclaText.secondary.copyWith(fontSize: 12),
                  ),
                  if (excluded)
                    Text(
                      'Fuera del gráfico: ${_exclusion(measurement.exclusionReason).toLowerCase()}',
                      style: CiclaText.secondary.copyWith(fontSize: 12),
                    ),
                ],
              ),
            ),
            const SizedBox(width: CiclaSpace.sm),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text.rich(
                  TextSpan(
                    text: _text(measurement.value, 'No informado'),
                    style: CiclaText.body.copyWith(fontWeight: FontWeight.w700),
                    children: [
                      if (unit.isNotEmpty)
                        TextSpan(
                          text: ' $unit',
                          style: CiclaText.secondary.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                ResultClassificationBadge(
                  key: ValueKey(
                    'evolution-classification-${measurement.resultId}',
                  ),
                  classification: measurement.classification,
                ),
              ],
            ),
            const SizedBox(width: CiclaSpace.xs),
            const Icon(
              Icons.chevron_right_rounded,
              color: CiclaColors.muted,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

enum _MeasurementAction { analysis, document }

class _MeasurementDetail extends StatelessWidget {
  const _MeasurementDetail({required this.measurement});

  final BiomarkerMeasurement measurement;

  @override
  Widget build(BuildContext context) {
    final date = measurement.date;
    final rows = [
      ('Rango de referencia', _range(measurement.referenceRange)),
      ('Documento', measurement.documentFileName),
      if (measurement.plotEligibility != 'ELIGIBLE')
        ('Fuera del gráfico', _exclusion(measurement.exclusionReason)),
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        date == null ? 'Fecha sin informar' : dateLabel(date),
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text(
                      _text(measurement.originalName, 'Resultado sin nombre'),
                      style: CiclaText.secondary,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Cerrar',
                onPressed: () => Navigator.of(context).pop(),
                style: IconButton.styleFrom(
                  backgroundColor: CiclaColors.surface,
                  side: const BorderSide(color: CiclaColors.border),
                  minimumSize: const Size(44, 44),
                ),
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _Card(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _BigValue(
                  measurement: measurement,
                  badgeKey: const Key('measurement-classification'),
                ),
                ResultClassificationExplanation(
                  classification: measurement.classification,
                  reason: measurement.classificationReason,
                ),
                const SizedBox(height: 14),
                const Divider(height: 1, color: CiclaColors.border),
                for (final (label, value) in rows)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    // Stacked, so long laboratory ranges keep their lines.
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: CiclaText.secondary.copyWith(fontSize: 12),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          value,
                          style: CiclaText.label.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: CiclaSpace.md),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  key: const Key('evolution-open-document'),
                  onPressed: () =>
                      Navigator.of(context).pop(_MeasurementAction.document),
                  style: TextButton.styleFrom(
                    backgroundColor: CiclaColors.surfaceSoft,
                    foregroundColor: CiclaColors.primaryStrong,
                    minimumSize: const Size(0, 56),
                  ),
                  child: const Text('Ver PDF'),
                ),
              ),
              const SizedBox(width: CiclaSpace.xs),
              Expanded(
                flex: 2,
                child: FilledButton(
                  key: const Key('evolution-open-analysis'),
                  onPressed: () =>
                      Navigator.of(context).pop(_MeasurementAction.analysis),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
                  child: const Text('Ver análisis completo'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _text(String? value, String fallback) =>
    value == null || value.trim().isEmpty ? fallback : value.trim();

bool _hasRange(BloodAnalysisReferenceRange? range) =>
    _range(range) != 'No informado';

String _range(BloodAnalysisReferenceRange? range) {
  if (range == null) return 'No informado';
  final original = _text(range.originalText, '');
  if (original.isNotEmpty) return original;
  final minimum = _text(range.minimum, '');
  final maximum = _text(range.maximum, '');
  if (minimum.isNotEmpty && maximum.isNotEmpty) return '$minimum – $maximum';
  if (minimum.isNotEmpty) return 'Desde $minimum';
  if (maximum.isNotEmpty) return 'Hasta $maximum';
  return 'No informado';
}

String _exclusion(String? reason) => switch (reason) {
  'AMBIGUOUS_ASSOCIATION' => 'Asociación ambigua',
  'UNMATCHED_BIOMARKER' => 'Sin asociación confiable',
  'MISSING_ANALYSIS_DATE' => 'Fecha no informada',
  'MISSING_UNIT' => 'Unidad no informada',
  'UNSUPPORTED_UNIT' => 'Unidad no compatible',
  'NON_NUMERIC_VALUE' => 'Resultado no numérico',
  'BOUNDED_VALUE' => 'Valor con límite, sin valor exacto',
  'INVALID_NUMERIC_VALUE' => 'Valor numérico no interpretable',
  _ => 'No comparable',
};
