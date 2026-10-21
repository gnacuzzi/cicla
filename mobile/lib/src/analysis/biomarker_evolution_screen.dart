import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_theme.dart';
import 'biomarker_evolution_chart.dart';
import 'blood_analysis_detail_screen.dart';
import 'blood_analysis_document_screen.dart';
import 'result_classification_badge.dart';
import 'result_classification_explanation.dart';

class BiomarkerEvolutionScreen extends StatefulWidget {
  const BiomarkerEvolutionScreen({super.key, required this.apiClient});

  final CiclaApiClient apiClient;

  @override
  State<BiomarkerEvolutionScreen> createState() =>
      _BiomarkerEvolutionScreenState();
}

class _BiomarkerEvolutionScreenState extends State<BiomarkerEvolutionScreen> {
  Map<String, String> _biomarkers = {};
  List<({BloodAnalysis analysis, BloodAnalysisResult result})> _otherResults =
      [];
  bool _loading = true;
  bool _failed = false;
  int _version = 0;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final version = ++_version;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final analyses = await widget.apiClient.getBloodAnalyses();
      final biomarkers = <String, String>{};
      final others = <({BloodAnalysis analysis, BloodAnalysisResult result})>[];
      for (final analysis in analyses.where(
        (item) => item.status == 'CONFIRMED',
      )) {
        for (final result in analysis.results) {
          final association = result.association;
          final code = association?.biomarkerCode;
          if (association?.status == 'MATCHED' &&
              code != null &&
              code.isNotEmpty) {
            biomarkers.putIfAbsent(
              code,
              () => _text(result.originalName, code),
            );
          } else {
            others.add((analysis: analysis, result: result));
          }
        }
      }
      final sorted = biomarkers.entries.toList()
        ..sort((a, b) {
          final byName = a.value.toLowerCase().compareTo(b.value.toLowerCase());
          return byName == 0 ? a.key.compareTo(b.key) : byName;
        });
      if (!mounted || version != _version) return;
      setState(() {
        _biomarkers = Map.fromEntries(sorted);
        _otherResults = others;
        _loading = false;
        _revision++;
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

  Future<void> _openMeasurements(
    String code,
    BiomarkerEvolution evolution,
  ) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BiomarkerMeasurementsScreen(
          apiClient: widget.apiClient,
          biomarkerCode: code,
          initialEvolution: evolution,
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _openAnalysis(int id) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BloodAnalysisDetailScreen(
          apiClient: widget.apiClient,
          analysisId: id,
        ),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('Evolución', style: editorialStyle.copyWith(fontSize: 26)),
      actions: [
        IconButton(
          key: const Key('refresh-evolution'),
          tooltip: 'Actualizar evolución',
          onPressed: _loading ? null : _load,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              key: const PageStorageKey('biomarker-overview'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                Text(
                  'Tus biomarcadores',
                  style: editorialStyle.copyWith(fontSize: 30),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Tocá un gráfico para ver las mediciones por fecha.',
                  style: TextStyle(color: CiclaColors.muted, height: 1.5),
                ),
                const SizedBox(height: 20),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                if (_failed) ...[
                  _Retry(
                    message: 'No pudimos cargar tus biomarcadores.',
                    onRetry: _load,
                  ),
                  const SizedBox(height: 16),
                ],
                if (!_loading &&
                    !_failed &&
                    _biomarkers.isEmpty &&
                    _otherResults.isEmpty)
                  const _Panel(
                    child: Text(
                      'Todavía no tenés resultados confirmados. Cuando confirmes tus análisis, vas a poder consultar tus biomarcadores acá.',
                      style: TextStyle(height: 1.5),
                    ),
                  ),
                for (final biomarker in _biomarkers.entries) ...[
                  _BiomarkerCard(
                    key: ValueKey('biomarker-card-${biomarker.key}-$_revision'),
                    apiClient: widget.apiClient,
                    code: biomarker.key,
                    name: biomarker.value,
                    onOpen: (evolution) =>
                        _openMeasurements(biomarker.key, evolution),
                  ),
                  const SizedBox(height: 20),
                ],
                if (_otherResults.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Otros resultados',
                    style: editorialStyle.copyWith(fontSize: 24),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Estos resultados no están asociados a ningún biomarcador soportado por Cicla.',
                    style: TextStyle(color: CiclaColors.muted, height: 1.5),
                  ),
                  const SizedBox(height: 12),
                  for (final item in _otherResults) ...[
                    _Panel(
                      child: ListTile(
                        key: Key('unassociated-result-${item.result.id}'),
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          _text(
                            item.result.originalName,
                            'Resultado sin nombre',
                          ),
                        ),
                        subtitle: Text(
                          '${_value(item.result.value, item.result.unit)}\n${_date(item.analysis.date)} · ${item.result.association?.status == 'AMBIGUOUS' ? 'Asociación ambigua' : 'Sin asociación confiable'}',
                        ),
                        isThreeLine: true,
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => _openAnalysis(item.analysis.id),
                      ),
                    ),
                    const SizedBox(height: 10),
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

/// Cards load independently as they enter the list, so a failure in one
/// biomarker doesn't prevent the patient from consulting the others.
class _BiomarkerCard extends StatefulWidget {
  const _BiomarkerCard({
    super.key,
    required this.apiClient,
    required this.code,
    required this.name,
    required this.onOpen,
  });

  final CiclaApiClient apiClient;
  final String code;
  final String name;
  final ValueChanged<BiomarkerEvolution> onOpen;

  @override
  State<_BiomarkerCard> createState() => _BiomarkerCardState();
}

class _BiomarkerCardState extends State<_BiomarkerCard>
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

  Future<void> _load() async {
    final version = ++_version;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final evolution = await widget.apiClient.getBiomarkerEvolution(
        widget.code,
      );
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

class BiomarkerMeasurementsScreen extends StatefulWidget {
  const BiomarkerMeasurementsScreen({
    super.key,
    required this.apiClient,
    required this.biomarkerCode,
    this.initialEvolution,
  });

  final CiclaApiClient apiClient;
  final String biomarkerCode;
  final BiomarkerEvolution? initialEvolution;

  @override
  State<BiomarkerMeasurementsScreen> createState() =>
      _BiomarkerMeasurementsScreenState();
}

class _BiomarkerMeasurementsScreenState
    extends State<BiomarkerMeasurementsScreen> {
  BiomarkerEvolution? _evolution;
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
      final evolution = await widget.apiClient.getBiomarkerEvolution(
        widget.biomarkerCode,
      );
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
    appBar: AppBar(
      title: Text('Mediciones', style: editorialStyle.copyWith(fontSize: 26)),
      actions: [
        IconButton(
          tooltip: 'Actualizar mediciones',
          onPressed: _loading ? null : _load,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                if (_loading)
                  const Center(child: CircularProgressIndicator())
                else if (_failed)
                  _Retry(
                    message:
                        'No pudimos cargar las mediciones de este biomarcador.',
                    onRetry: _load,
                  )
                else if (_evolution case final evolution?)
                  ..._tableContent(evolution),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  List<Widget> _tableContent(BiomarkerEvolution evolution) {
    final measurements = List<BiomarkerMeasurement>.of(evolution.measurements)
      ..sort((a, b) {
        if (a.date == null && b.date == null) {
          return a.resultId.compareTo(b.resultId);
        }
        if (a.date == null) return 1;
        if (b.date == null) return -1;
        final byDate = a.date!.compareTo(b.date!);
        return byDate == 0 ? a.resultId.compareTo(b.resultId) : byDate;
      });
    return [
      Text(evolution.displayName, style: editorialStyle.copyWith(fontSize: 28)),
      const SizedBox(height: 8),
      const Text(
        'De la más antigua a la más reciente. Tocá una fila para consultar el resultado de esa fecha. Deslizá la tabla para ver todas las columnas.',
        style: TextStyle(color: CiclaColors.muted, height: 1.5),
      ),
      const SizedBox(height: 20),
      if (measurements.isEmpty)
        const _Panel(
          child: Text(
            'Este biomarcador todavía no tiene mediciones confirmadas.',
          ),
        )
      else
        _Panel(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              showCheckboxColumn: false,
              columnSpacing: 18,
              horizontalMargin: 0,
              dataRowMinHeight: 64,
              dataRowMaxHeight: double.infinity,
              columns: const [
                DataColumn(label: Text('Fecha')),
                DataColumn(label: Text('Valor')),
                DataColumn(label: Text('Unidad')),
                DataColumn(label: Text('Rango de referencia')),
                DataColumn(label: Text('Clasificación')),
              ],
              rows: [
                for (final measurement in measurements)
                  DataRow(
                    onSelectChanged: (_) => _selectMeasurement(measurement),
                    cells: [
                      DataCell(
                        TextButton(
                          key: Key(
                            'evolution-measurement-${measurement.resultId}',
                          ),
                          onPressed: () => _selectMeasurement(measurement),
                          child: Text(_tableDate(measurement.date)),
                        ),
                      ),
                      DataCell(
                        SizedBox(
                          width: 80,
                          child: Text(_text(measurement.value, 'No informado')),
                        ),
                      ),
                      DataCell(Text(_text(measurement.unit, 'No informada'))),
                      DataCell(
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: SizedBox(
                            width: 240,
                            child: Text(
                              _range(measurement.referenceRange),
                              key: ValueKey(
                                'evolution-range-${measurement.resultId}',
                              ),
                              style: const TextStyle(height: 1.4),
                            ),
                          ),
                        ),
                      ),
                      DataCell(
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: SizedBox(
                            width: 220,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ResultClassificationBadge(
                                  key: ValueKey(
                                    'evolution-classification-${measurement.resultId}',
                                  ),
                                  classification: measurement.classification,
                                ),
                                ResultClassificationExplanation(
                                  classification: measurement.classification,
                                  reason: measurement.classificationReason,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
    ];
  }
}

enum _MeasurementAction { analysis, document }

class _MeasurementDetail extends StatelessWidget {
  const _MeasurementDetail({required this.measurement});

  final BiomarkerMeasurement measurement;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Detalle de la medición',
          style: editorialStyle.copyWith(fontSize: 26),
        ),
        const SizedBox(height: 16),
        Text(
          _text(measurement.originalName, 'Resultado sin nombre'),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Text(
          _value(measurement.value, measurement.unit),
          style: editorialStyle.copyWith(fontSize: 30),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: ResultClassificationBadge(
            key: const Key('measurement-classification'),
            classification: measurement.classification,
          ),
        ),
        ResultClassificationExplanation(
          classification: measurement.classification,
          reason: measurement.classificationReason,
        ),
        const SizedBox(height: 12),
        Text(_date(measurement.date)),
        const SizedBox(height: 12),
        Text(
          'Rango de referencia: ${_range(measurement.referenceRange)}',
          style: const TextStyle(height: 1.5),
        ),
        if (measurement.plotEligibility != 'ELIGIBLE') ...[
          const SizedBox(height: 12),
          Text(
            'Fuera del gráfico: ${_exclusion(measurement.exclusionReason)}',
            style: const TextStyle(color: CiclaColors.muted, height: 1.5),
          ),
        ],
        const SizedBox(height: 20),
        Text(
          measurement.documentFileName,
          style: const TextStyle(color: CiclaColors.muted),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const Key('evolution-open-analysis'),
          onPressed: () =>
              Navigator.of(context).pop(_MeasurementAction.analysis),
          icon: const Icon(Icons.biotech_outlined),
          label: const Text('Ver análisis'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          key: const Key('evolution-open-document'),
          onPressed: () =>
              Navigator.of(context).pop(_MeasurementAction.document),
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: const Text('Ver documento original'),
        ),
      ],
    ),
  );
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

class _Retry extends StatelessWidget {
  const _Retry({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => _Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(message),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: onRetry, child: const Text('Reintentar')),
      ],
    ),
  );
}

String _text(String? value, String fallback) =>
    value == null || value.trim().isEmpty ? fallback : value.trim();

String _value(String? value, String? unit) => [
  _text(value, 'No informado'),
  if (unit != null && unit.trim().isNotEmpty) unit.trim(),
].join(' ');

String _date(DateTime? date) =>
    date == null ? 'Fecha no informada' : dateLabel(date);

String _tableDate(DateTime? date) => date == null
    ? 'Sin fecha'
    : '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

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
