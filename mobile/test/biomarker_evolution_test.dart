import 'dart:async';
import 'dart:convert';

import 'package:cicla_mobile/src/analysis/biomarker_evolution_chart.dart';
import 'package:cicla_mobile/src/analysis/biomarker_evolution_screen.dart';
import 'package:cicla_mobile/src/analysis/blood_analysis_detail_screen.dart';
import 'package:cicla_mobile/src/analysis/blood_analysis_document_screen.dart';
import 'package:cicla_mobile/src/analysis/result_classification_badge.dart';
import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/calendar/cycle_calendar_screen.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pdfrx/pdfrx.dart';

const _config = AppConfig(apiBaseUrl: 'http://localhost:8080');

Future<void> _show(
  WidgetTester tester,
  CiclaApiClient api, {
  bool calendar = false,
  double width = 390,
}) async {
  await tester.binding.setSurfaceSize(Size(width, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildCiclaTheme(),
      home: calendar
          ? CycleCalendarScreen(config: _config, apiClient: api)
          : BiomarkerEvolutionScreen(apiClient: api),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  registerCombinedEvolutionFlowTest();

  for (final scenario in [
    (
      reason: 'AMBIGUOUS_REFERENCE_RANGE',
      value: '120',
      type: 'NUMERIC',
      message: 'El rango informado es ambiguo o depende de condiciones.',
    ),
    (
      reason: 'MISSING_REFERENCE_RANGE',
      value: '120',
      type: 'NUMERIC',
      message: 'El estudio no informa un rango de referencia.',
    ),
    (
      reason: 'NON_NUMERIC_VALUE',
      value: 'Negativo',
      type: 'QUALITATIVE',
      message: 'El resultado no es numérico.',
    ),
    (
      reason: 'BOUNDED_VALUE',
      value: '< 5',
      type: 'NUMERIC_BOUND',
      message: 'El resultado expresa un límite.',
    ),
    (
      reason: 'UNPARSABLE_VALUE',
      value: '12?',
      type: 'NUMERIC',
      message: 'No se pudo interpretar el valor del resultado.',
    ),
    (
      reason: 'UNPARSABLE_REFERENCE_RANGE',
      value: '120',
      type: 'NUMERIC',
      message: 'No se pudieron interpretar los límites del rango de referencia para comparar este resultado.',
    ),
    (
      reason: 'FUTURE_REASON',
      value: '120',
      type: 'NUMERIC',
      message:
          'No se pudo clasificar este resultado con la información disponible.',
    ),
    (
      reason: '',
      value: '120',
      type: 'NUMERIC',
      message:
          'No se pudo clasificar este resultado con la información disponible.',
    ),
  ]) {
    testWidgets(
      'explains unclassified ${scenario.reason.isEmpty ? 'missing reason' : scenario.reason} across evolution and analysis',
      (tester) async {
        final backend = _Backend();
        const ambiguousRange = 'Condición A: 70 a 100\nCondición B: 100 a 140';
        final numericValue = num.tryParse(scenario.value);
        final measurement =
            _measurement(
                501,
                '2026-08-01',
                numericValue,
                value: scenario.value,
                exclusion: numericValue == null
                    ? switch (scenario.reason) {
                        'NON_NUMERIC_VALUE' => 'NON_NUMERIC_VALUE',
                        'BOUNDED_VALUE' => 'BOUNDED_VALUE',
                        _ => 'INVALID_NUMERIC_VALUE',
                      }
                    : null,
              )
              ..['valueType'] = scenario.type
              ..['classificationReason'] = scenario.reason;
        if (scenario.reason == 'MISSING_REFERENCE_RANGE') {
          measurement['referenceRange'] = null;
        } else if (scenario.reason == 'AMBIGUOUS_REFERENCE_RANGE') {
          measurement['referenceRange'] = {
            'minimum': '70',
            'maximum': '100',
            'originalText': ambiguousRange,
          };
        } else if (scenario.reason == 'UNPARSABLE_REFERENCE_RANGE') {
          measurement['referenceRange'] = {
            'minimum': '?',
            'maximum': null,
            'originalText': 'Intervalo no interpretable',
          };
        }
        backend.evolutions['glucose'] = _evolution(
          'glucose',
          'Glucosa plasmática',
          [measurement],
        );
        backend.analyses = [
          _analysis(
            results: [
              _result(501, 'Glucosa', 'glucose')
                ..['value'] = scenario.value
                ..['valueType'] = scenario.type
                ..['referenceRange'] = measurement['referenceRange']
                ..['classificationReason'] = scenario.reason.isEmpty
                    ? null
                    : scenario.reason,
            ],
          ),
        ];
        await _show(tester, backend.client, width: 320);
        final point = find.byKey(
          const ValueKey('chart-point-glucose|mg/dL-501'),
        );
        if (numericValue != null) {
          expect(
            tester.widget<Semantics>(point).properties.label,
            contains(scenario.message),
          );
        } else {
          expect(point, findsNothing);
        }
        final openTable = find.byKey(
          const ValueKey('open-measurements-glucose'),
        );
        await tester.scrollUntilVisible(
          openTable,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(openTable);
        await tester.pumpAndSettle();
        await tester.tap(openTable);
        await tester.pumpAndSettle();
        final tableReason = find.descendant(
          of: find.byType(DataTable),
          matching: find.text(scenario.message),
        );
        await tester.ensureVisible(tableReason);
        await tester.pumpAndSettle();
        await tester.tap(tableReason);
        await tester.pumpAndSettle();
        final sheet = find.byType(BottomSheet);
        final sheetReason = find.descendant(
          of: sheet,
          matching: find.text(scenario.message),
        );
        expect(sheetReason, findsOneWidget);
        expect(tester.widget<Text>(sheetReason).maxLines, isNull);
        expect(
          find.descendant(of: sheet, matching: find.text('Sin clasificar')),
          findsOneWidget,
        );
        if (scenario.reason == 'AMBIGUOUS_REFERENCE_RANGE') {
          expect(
            find.descendant(
              of: sheet,
              matching: find.text('Rango de referencia: $ambiguousRange'),
            ),
            findsOneWidget,
          );
        }
        final openAnalysis = find.byKey(const Key('evolution-open-analysis'));
        await tester.ensureVisible(openAnalysis);
        await tester.tap(openAnalysis);
        await tester.pumpAndSettle();
        final result = find.byKey(const Key('analysis-result-501'));
        await tester.scrollUntilVisible(result, 200);
        expect(
          find.descendant(of: result, matching: find.text(scenario.message)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: result, matching: find.text('Sin clasificar')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'chart joins classifications by result ID and exposes its legend and point descriptions',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final backend = _Backend();
      final evolution = _evolution('glucose', 'Glucosa plasmática', [
        _measurement(504, '2026-10-02', 120)
          ..['classification'] = 'UNCLASSIFIED'
          ..['classificationReason'] = 'AMBIGUOUS_REFERENCE_RANGE',
        _measurement(502, '2026-10-01', 60)..['classification'] = 'BELOW_RANGE',
        _measurement(505, '2026-10-05', 120)
          ..['classification'] = 'FUTURE_STATUS',
        _measurement(501, '2026-10-04', 120)
          ..['classification'] = 'ABOVE_RANGE',
        _measurement(503, '2026-10-03', 92)
          ..['classification'] = 'WITHIN_RANGE',
        _measurement(
          506,
          '2026-10-06',
          null,
          value: '< 5',
          exclusion: 'BOUNDED_VALUE',
        ),
      ]);
      // A series point without matching context must not acquire another result's status.
      ((evolution['series'] as List).single['points'] as List).add({
        'resultId': 507,
        'analysisId': 47,
        'analysisDate': '2026-10-06',
        'numericValue': 88,
      });
      backend.evolutions['glucose'] = evolution;
      await _show(tester, backend.client, width: 320);
      const descriptions = {
        501: '04/10/2026: 120 mg/dL. Alto.',
        502: '01/10/2026: 60 mg/dL. Bajo.',
        503: '03/10/2026: 92 mg/dL. Dentro del rango.',
        504: '02/10/2026: 120 mg/dL. Sin clasificar. El rango informado es ambiguo o depende de condiciones.',
        505: '05/10/2026: 120 mg/dL. Sin clasificar. El estudio no informa un rango de referencia.',
        507: '06/10/2026: 88 mg/dL. Sin clasificar. No se pudo clasificar este resultado con la información disponible.',
      };
      for (final entry in descriptions.entries) {
        final point = find.byKey(
          ValueKey('chart-point-glucose|mg/dL-${entry.key}'),
        );
        expect(tester.getSemantics(point).label, entry.value);
        expect(
          find.descendant(of: point, matching: find.byTooltip(entry.value)),
          findsOneWidget,
        );
      }
      expect(
        find.byKey(const ValueKey('chart-point-glucose|mg/dL-506')),
        findsNothing,
      );
      final legend = find.byKey(const ValueKey('chart-legend-glucose|mg/dL'));
      for (final label in [
        'Alto',
        'Bajo',
        'Dentro del rango',
        'Sin clasificar',
      ]) {
        expect(
          find.descendant(of: legend, matching: find.text(label)),
          findsOneWidget,
        );
      }
      // A tap on a symbol retains the existing chart-to-table navigation.
      await tester.tap(
        find.byKey(const ValueKey('chart-point-glucose|mg/dL-503')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BiomarkerMeasurementsScreen), findsOneWidget);
      expect(tester.widget<DataTable>(find.byType(DataTable)).rows.length, 6);
      semantics.dispose();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'refresh updates chart classification for the same value and result',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final backend = _Backend();
      backend.evolutions['glucose'] = _evolution(
        'glucose',
        'Glucosa plasmática',
        [
          _measurement(501, '2026-08-01', 120)
            ..['classification'] = 'ABOVE_RANGE',
        ],
      );
      await _show(tester, backend.client);
      final point = find.byKey(const ValueKey('chart-point-glucose|mg/dL-501'));
      expect(tester.getSemantics(point).label, '01/08/2026: 120 mg/dL. Alto.');
      backend.evolutions['glucose'] = _evolution(
        'glucose',
        'Glucosa plasmática',
        [
          _measurement(501, '2026-08-01', 120)
            ..['classification'] = 'UNCLASSIFIED'
            ..['classificationReason'] = 'AMBIGUOUS_REFERENCE_RANGE',
        ],
      );
      await tester.tap(find.byKey(const Key('refresh-evolution')));
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(point).label,
        '01/08/2026: 120 mg/dL. Sin clasificar. El rango informado es ambiguo o depende de condiciones.',
      );
      expect(find.text('Hay una sola medición en esta unidad'), findsOneWidget);
      semantics.dispose();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'single-point chart legend wraps at narrow widths with enlarged text',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final evolution = BiomarkerEvolution.fromJson(
        _evolution('glucose', 'Glucosa', [
          _measurement(501, '2026-08-01', 120)
            ..['classification'] = 'ABOVE_RANGE',
        ]),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: buildCiclaTheme(),
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(40),
                  child: BiomarkerEvolutionChart(
                    series: evolution.series.single,
                    measurements: evolution.measurements,
                    onOpen: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final label in [
        'Alto',
        'Bajo',
        'Dentro del rango',
        'Sin clasificar',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      final point = find.byKey(const ValueKey('chart-point-glucose|mg/dL-501'));
      await tester.longPress(point);
      await tester.pumpAndSettle();
      expect(find.text('01/08/2026: 120 mg/dL. Alto.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final scenario in [
    (
      classification: 'ABOVE_RANGE',
      value: 120,
      label: 'Alto',
      color: CiclaColors.error,
    ),
    (
      classification: 'BELOW_RANGE',
      value: 60,
      label: 'Bajo',
      color: CiclaColors.primary,
    ),
    (
      classification: 'WITHIN_RANGE',
      value: 92,
      label: 'Dentro del rango',
      color: CiclaColors.success,
    ),
    (
      classification: 'UNCLASSIFIED',
      value: 120,
      label: 'Sin clasificar',
      color: CiclaColors.muted,
    ),
    (
      classification: 'FUTURE_STATUS',
      value: 120,
      label: 'Sin clasificar',
      color: CiclaColors.muted,
    ),
  ]) {
    testWidgets(
      'keeps ${scenario.classification} consistent across table, measurement and analysis',
      (tester) async {
        final backend = _Backend();
        final measurement = _measurement(501, '2026-08-01', scenario.value)
          ..['classification'] = scenario.classification
          ..['classificationReason'] = switch (scenario.classification) {
            'ABOVE_RANGE' => 'VALUE_ABOVE_MAXIMUM',
            'BELOW_RANGE' => 'VALUE_BELOW_MINIMUM',
            'WITHIN_RANGE' => 'VALUE_WITHIN_RANGE',
            _ => 'AMBIGUOUS_REFERENCE_RANGE',
          };
        if (scenario.classification == 'UNCLASSIFIED') {
          // Even with parsed bounds and a value above them, the backend's
          // ambiguous decision must be preserved rather than recalculated.
          measurement['referenceRange'] = {
            'minimum': '70',
            'maximum': '100',
            'originalText': 'Condición A: 70 a 100\nCondición B: 100 a 140',
          };
        }
        backend.evolutions['glucose'] = _evolution(
          'glucose',
          'Glucosa plasmática',
          [measurement],
        );
        backend.analyses = [
          _analysis(
            results: [
              _result(501, 'Glucosa', 'glucose')
                ..['value'] = measurement['value']
                ..['referenceRange'] = measurement['referenceRange']
                ..['classification'] = measurement['classification']
                ..['classificationReason'] =
                    measurement['classificationReason'],
            ],
          ),
        ];
        await _show(tester, backend.client, width: 320);
        final chart = find.byKey(const ValueKey('open-chart-glucose|mg/dL'));
        await tester.ensureVisible(chart);
        await tester.pumpAndSettle();
        await tester.tap(chart);
        await tester.pumpAndSettle();

        void checkBadge(Finder badge) {
          final label = find.descendant(of: badge, matching: find.byType(Text));
          expect(tester.widget<Text>(label).data, scenario.label);
          expect(tester.widget<Text>(label).style?.color, scenario.color);
        }

        expect(find.text('Clasificación'), findsOneWidget);
        final tableBadge = find.byKey(
          const ValueKey('evolution-classification-501'),
        );
        checkBadge(tableBadge);
        // The new classification cell also opens the selected measurement.
        await tester.ensureVisible(tableBadge);
        await tester.pumpAndSettle();
        await tester.tap(tableBadge);
        await tester.pumpAndSettle();
        checkBadge(find.byKey(const Key('measurement-classification')));
        expect(find.text('${scenario.value} mg/dL'), findsOneWidget);
        final openAnalysis = find.byKey(const Key('evolution-open-analysis'));
        await tester.ensureVisible(openAnalysis);
        await tester.tap(openAnalysis);
        await tester.pumpAndSettle();
        final analysisBadge = find.descendant(
          of: find.byKey(const Key('analysis-result-501')),
          matching: find.byType(ResultClassificationBadge),
        );
        await tester.scrollUntilVisible(analysisBadge, 200);
        checkBadge(analysisBadge);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'overview lists all stored biomarkers with their own graphs and no single selector',
    (tester) async {
      final backend = _Backend();
      backend.analyses = [
        _analysis(
          results: [
            _result(501, 'Glucosa', 'glucose'),
            _result(601, 'TSH', 'tsh'),
          ],
        ),
      ];
      await _show(tester, backend.client, calendar: true);
      await tester.tap(find.byKey(const Key('open-biomarker-evolution')));
      await tester.pumpAndSettle();
      expect(find.text('Tus biomarcadores'), findsOneWidget);
      expect(find.text('Glucosa plasmática'), findsOneWidget);
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      expect(find.byType(DataTable), findsNothing);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('open-measurements-tsh')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Tirotrofina'), findsOneWidget);
      expect(
        backend.requests,
        containsAll([
          '/api/biomarkers/glucose/evolution',
          '/api/biomarkers/tsh/evolution',
        ]),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'graph opens the chronological table and a row opens the result for that date',
    (tester) async {
      final backend = _Backend();
      backend.evolutions['glucose'] = _evolution(
        'glucose',
        'Glucosa plasmática',
        [
          _measurement(502, '2026-10-01', 105),
          _measurement(501, '2026-08-01', 92),
        ],
      );
      await _show(tester, backend.client);
      await tester.ensureVisible(
        find.byKey(const ValueKey('open-chart-glucose|mg/dL')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('open-chart-glucose|mg/dL')));
      await tester.pumpAndSettle();
      expect(find.byType(BiomarkerMeasurementsScreen), findsOneWidget);
      expect(find.byType(BiomarkerEvolutionChart), findsNothing);
      final table = tester.widget<DataTable>(find.byType(DataTable));
      expect(
        table.rows.map((row) => (row.cells.first.child as TextButton).key),
        [
          const Key('evolution-measurement-501'),
          const Key('evolution-measurement-502'),
        ],
      );
      // Clicking the value, rather than only the date button, selects the row.
      await tester.tap(find.text('105'));
      await tester.pumpAndSettle();
      expect(find.text('Detalle de la medición'), findsOneWidget);
      expect(find.text('105 mg/dL'), findsOneWidget);
      expect(find.text('1 de octubre de 2026'), findsOneWidget);
      expect(find.text('Rango de referencia: 70 - 110'), findsOneWidget);
      expect(find.text('octubre.pdf'), findsOneWidget);
      backend.failDocument = true;
      await tester.tap(find.byKey(const Key('evolution-open-document')));
      await tester.pumpAndSettle();
      final viewer = tester.widget<BloodAnalysisDocumentScreen>(
        find.byType(BloodAnalysisDocumentScreen),
      );
      expect(viewer.analysisId, 58);
      expect(viewer.fileName, 'octubre.pdf');
      expect(backend.requests.last, '/api/analyses/58/document');
    },
  );

  testWidgets(
    'opens each selected study and PDF while preserving complete conditional and ambiguous ranges',
    (tester) async {
      const ranges = [
        'Rangos según la condición informada:\n'
            'Condición A: 70 a 100 mg/dL\n'
            'Condición B: 75 a 110 mg/dL\n'
            'Condición C: 80 a 115 mg/dL\n'
            'Condición D: 85 a 120 mg/dL\n'
            'Consultar la condición registrada en el estudio.',
        'Rango ambiguo informado por el laboratorio:\n'
            'Intervalo A: 60 a 90 mg/dL\n'
            'Intervalo B: 80 a 110 mg/dL\n'
            'Intervalo C: 90 a 130 mg/dL\n'
            'No se identifica cuál corresponde al resultado.\n'
            'Se conserva el texto completo sin elegir un intervalo.',
      ];
      final backend = _Backend();
      final measurements = [
        _measurement(501, '2026-08-01', 92),
        _measurement(502, '2026-10-01', 105),
      ];
      for (var index = 0; index < measurements.length; index++) {
        measurements[index]['referenceRange'] = {
          'minimum': null,
          'maximum': null,
          'originalText': ranges[index],
        };
        measurements[index]['classificationReason'] =
            'AMBIGUOUS_REFERENCE_RANGE';
      }
      backend.analyses = [
        for (final measurement in measurements)
          _analysis(
              id: measurement['analysisId'] as int,
              results: [
                _result(measurement['resultId'] as int, 'Glucosa', 'glucose')
                  ..['value'] = measurement['value']
                  ..['referenceRange'] = measurement['referenceRange']
                  ..['classificationReason'] =
                      measurement['classificationReason'],
              ],
            )
            ..['analysisDate'] = measurement['analysisDate']
            ..['document'] = {
              ...measurement['document'] as Map<String, dynamic>,
              'contentType': 'application/pdf',
              'sizeBytes': 300,
            },
      ];
      backend.evolutions['glucose'] = _evolution(
        'glucose',
        'Glucosa plasmática',
        measurements.reversed.toList(),
      );
      await _show(tester, backend.client, width: 320);
      final chart = find.byKey(const ValueKey('open-chart-glucose|mg/dL'));
      await tester.ensureVisible(chart);
      await tester.pumpAndSettle();
      await tester.tap(chart);
      await tester.pumpAndSettle();

      // Select the newer study first so the test cannot rely on list order.
      for (final index in [1, 0]) {
        final measurement = measurements[index];
        final analysisId = measurement['analysisId'] as int;
        final fileName = (measurement['document'] as Map)['fileName'] as String;
        final row = find.byKey(
          Key('evolution-measurement-${measurement['resultId']}'),
        );

        Future<void> openMeasurement() async {
          await tester.ensureVisible(row);
          await tester.pumpAndSettle();
          await tester.tap(row);
          await tester.pumpAndSettle();
          expect(
            find.text('Rango de referencia: ${ranges[index]}'),
            findsOneWidget,
          );
        }

        void checkDocument() {
          final viewer = tester.widget<BloodAnalysisDocumentScreen>(
            find.byType(BloodAnalysisDocumentScreen),
          );
          expect(viewer.analysisId, analysisId);
          expect(viewer.fileName, fileName);
          expect(backend.requests.last, '/api/analyses/$analysisId/document');
        }

        await openMeasurement();
        await tester.ensureVisible(
          find.byKey(const Key('evolution-open-document')),
        );
        await tester.tap(find.byKey(const Key('evolution-open-document')));
        await tester.pumpAndSettle();
        checkDocument();
        await tester.pageBack();
        await tester.pumpAndSettle();

        await openMeasurement();
        await tester.ensureVisible(
          find.byKey(const Key('evolution-open-analysis')),
        );
        await tester.tap(find.byKey(const Key('evolution-open-analysis')));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<BloodAnalysisDetailScreen>(
                find.byType(BloodAnalysisDetailScreen),
              )
              .analysisId,
          analysisId,
        );
        expect(backend.requests.last, '/api/analyses/$analysisId');
        final range = find.text('Rango de referencia: ${ranges[index]}');
        await tester.scrollUntilVisible(range, 200);
        expect(range, findsOneWidget);
        final text = tester.widget<Text>(range);
        expect(text.maxLines, isNull);
        expect(text.overflow, isNot(TextOverflow.ellipsis));
        expect(
          find.text('Rango de referencia: ${ranges[1 - index]}'),
          findsNothing,
        );
        expect(find.text('Sin clasificar'), findsOneWidget);
        final pdf = find.byKey(const Key('open-analysis-document'));
        await tester.ensureVisible(pdf);
        await tester.pumpAndSettle();
        await tester.tap(pdf);
        await tester.pumpAndSettle();
        checkDocument();
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'downloads the selected study bytes and passes them to its viewer',
    (tester) async {
      final backend = _Backend();
      backend.documents[47] = utf8.encode('%PDF-1.7\nDocumento de agosto');
      backend.documents[58] = utf8.encode('%PDF-1.7\nDocumento de octubre');
      for (final study in [
        (id: 58, file: 'octubre.pdf'),
        (id: 47, file: 'agosto.pdf'),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildCiclaTheme(),
            home: BloodAnalysisDocumentScreen(
              key: ValueKey(study.id),
              apiClient: backend.client,
              analysisId: study.id,
              fileName: study.file,
              viewerBuilder: (bytes, fileName) {
                expect(bytes, orderedEquals(backend.documents[study.id]!));
                expect(fileName, study.file);
                return const Text('Documento recibido');
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Documento recibido'), findsOneWidget);
        expect(backend.requests.last, '/api/analyses/${study.id}/document');
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'shows each laboratory range beside its measurement and uses the same range in the selected result',
    (tester) async {
      final ranges = <Map<String, dynamic>?>[
        {
          'minimum': '70',
          'maximum': '100',
          'originalText': '70,0 – 100,0 mg/dL',
        },
        {'minimum': '70', 'maximum': '110', 'originalText': null},
        {'minimum': '90', 'maximum': null, 'originalText': null},
        {'minimum': null, 'maximum': '200', 'originalText': null},
        null,
        {'minimum': ' ', 'maximum': '', 'originalText': '\n '},
        {'minimum': '0', 'maximum': '5', 'originalText': ' '},
      ];
      const expectedRanges = [
        '70,0 – 100,0 mg/dL',
        '70 – 110',
        'Desde 90',
        'Hasta 200',
        'No informado',
        'No informado',
        '0 – 5',
      ];
      final backend = _Backend();
      backend.evolutions['glucose'] = _evolution(
        'glucose',
        'Glucosa plasmática',
        [
          for (var index = 0; index < ranges.length; index++)
            _measurement(
              501 + index,
              '2026-10-${(index + 1).toString().padLeft(2, '0')}',
              90 + index,
            )..['referenceRange'] = ranges[index],
        ],
      );
      await _show(tester, backend.client);
      await tester.ensureVisible(
        find.byKey(const ValueKey('open-chart-glucose|mg/dL')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('open-chart-glucose|mg/dL')));
      await tester.pumpAndSettle();

      expect(find.text('Rango de referencia'), findsOneWidget);
      for (var index = 0; index < expectedRanges.length; index++) {
        final range = tester.widget<Text>(
          find.byKey(ValueKey('evolution-range-${501 + index}')),
        );
        expect(range.data, expectedRanges[index]);
      }
      // A tap on the range cell selects that date's result, just like the other cells.
      final rangeCell = find.byKey(const ValueKey('evolution-range-502'));
      await tester.ensureVisible(rangeCell);
      await tester.pumpAndSettle();
      await tester.tap(rangeCell);
      await tester.pumpAndSettle();
      expect(find.text('2 de octubre de 2026'), findsOneWidget);
      expect(find.text('91 mg/dL'), findsOneWidget);
      expect(find.text('Rango de referencia: 70 – 110'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'preserves each study range through both measurement details and reloads',
    (tester) async {
      final backend = _Backend();
      backend.analyses = [
        _analysis(),
        _analysis(id: 58, results: [_result(502, 'Glucosa', 'glucose')]),
      ];
      await _show(tester, backend.client);
      final chart = find.byKey(const ValueKey('open-chart-glucose|mg/dL'));
      await tester.ensureVisible(chart);
      await tester.pumpAndSettle();
      await tester.tap(chart);
      await tester.pumpAndSettle();

      Future<void> checkRanges(String octoberRange) async {
        for (final study in [
          (
            id: 501,
            range: '70 - 100',
            value: '92 mg/dL',
            file: 'agosto.pdf',
            date: '1 de agosto de 2026',
          ),
          (
            id: 502,
            range: octoberRange,
            value: '105 mg/dL',
            file: 'octubre.pdf',
            date: '1 de octubre de 2026',
          ),
        ]) {
          expect(
            tester
                .widget<Text>(
                  find.byKey(ValueKey('evolution-range-${study.id}')),
                )
                .data,
            study.range,
          );
          final row = find.byKey(Key('evolution-measurement-${study.id}'));
          await tester.ensureVisible(row);
          await tester.pumpAndSettle();
          await tester.tap(row);
          await tester.pumpAndSettle();
          expect(find.text(study.value), findsOneWidget);
          expect(find.text(study.date), findsOneWidget);
          expect(find.text(study.file), findsOneWidget);
          expect(
            find.text('Rango de referencia: ${study.range}'),
            findsOneWidget,
          );
          expect(
            find.text(
              'Rango de referencia: ${study.id == 501 ? octoberRange : '70 - 100'}',
            ),
            findsNothing,
          );
          // Dismiss only the measurement sheet, keeping the table open.
          Navigator.of(tester.element(find.text('Detalle de la medición')))
              .pop();
          await tester.pumpAndSettle();
        }
      }

      await checkRanges('70 - 110');
      await tester.tap(find.byTooltip('Actualizar mediciones'));
      await tester.pumpAndSettle();
      await checkRanges('70 - 110');

      // Only October changes on the server; August must retain its own range.
      backend.evolutions['glucose'] = _evolution(
        'glucose',
        'Glucosa plasmática',
        [
          _measurement(502, '2026-10-01', 105)
            ..['referenceRange'] = {
              'minimum': '75',
              'maximum': '115',
              'originalText': '75 - 115',
            },
          _measurement(501, '2026-08-01', 92),
        ],
      );
      await tester.tap(find.byTooltip('Actualizar mediciones'));
      await tester.pumpAndSettle();
      await checkRanges('75 - 115');
      expect(
        backend.requests
            .where((path) => path == '/api/biomarkers/glucose/evolution')
            .length,
        3,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'keeps the complete multiline laboratory range readable in a narrow table and its measurement detail',
    (tester) async {
      const original =
          'Rangos informados por el laboratorio:\n'
          'Primera condición: 10 a 20\n'
          'Segunda condición: 30 a 40\n'
          'Tercera condición: 50 a 60\n'
          'Cuarta condición: 70 a 80\n'
          'Quinta condición: 90 a 100\n'
          'Sexta condición: 110 a 120\n'
          'Séptima condición: 130 a 140';
      final backend = _Backend();
      backend.evolutions['glucose'] = _evolution(
        'glucose',
        'Glucosa plasmática',
        [
          _measurement(501, '2026-10-01', 92)
            ..['referenceRange'] = {
              'minimum': null,
              'maximum': null,
              'originalText': original,
            },
        ],
      );
      await _show(tester, backend.client, width: 320);
      await tester.ensureVisible(
        find.byKey(const ValueKey('open-chart-glucose|mg/dL')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('open-chart-glucose|mg/dL')));
      await tester.pumpAndSettle();
      final rangeCell = find.byKey(const ValueKey('evolution-range-501'));
      await tester.ensureVisible(rangeCell);
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(rangeCell).data, original);
      // The original eight-line range must expand the row beyond the old height limit.
      final textHeight = tester.getSize(rangeCell).height;
      expect(textHeight, greaterThan(88));
      final cell = find
          .ancestor(of: rangeCell, matching: find.byType(TableRowInkWell))
          .first;
      expect(tester.getSize(cell).height, greaterThanOrEqualTo(textHeight));
      await tester.tap(rangeCell);
      await tester.pumpAndSettle();
      expect(find.text('Rango de referencia: $original'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'keeps different units in separate graphs within the same biomarker and retains bounded results in its table',
    (tester) async {
      final backend = _Backend();
      backend.evolutions['glucose'] = _evolution(
        'glucose',
        'Glucosa plasmática',
        [
          _measurement(501, '2026-08-01', 92)
            ..['classification'] = 'WITHIN_RANGE',
          _measurement(502, '2026-10-01', 5.2, unit: 'mmol/L')
            ..['classification'] = 'BELOW_RANGE',
          _measurement(
            503,
            '2026-09-01',
            null,
            value: '< 5',
            exclusion: 'BOUNDED_VALUE',
          ),
        ],
      );
      await _show(tester, backend.client);
      final charts = tester
          .widgetList<BiomarkerEvolutionChart>(
            find.byType(BiomarkerEvolutionChart),
          )
          .toList();
      expect(charts.map((chart) => chart.series.unit), ['mg/dL', 'mmol/L']);
      expect(charts.first.series.points.map((point) => point.resultId), [501]);
      expect(charts.last.series.points.map((point) => point.resultId), [502]);
      expect(
        tester
            .widget<Semantics>(
              find.byKey(const ValueKey('chart-point-glucose|mg/dL-501')),
            )
            .properties
            .label,
        '01/08/2026: 92 mg/dL. Dentro del rango.',
      );
      expect(
        tester
            .widget<Semantics>(
              find.byKey(const ValueKey('chart-point-glucose|mmol/L-502')),
            )
            .properties
            .label,
        '01/10/2026: 5.2 mmol/L. Bajo.',
      );
      expect(
        find.byKey(const ValueKey('chart-point-glucose|mg/dL-503')),
        findsNothing,
      );
      expect(find.byType(ChoiceChip), findsNothing);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('open-measurements-glucose')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('open-measurements-glucose')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('open-measurements-glucose')));
      await tester.pumpAndSettle();
      expect(tester.widget<DataTable>(find.byType(DataTable)).rows.length, 3);
      await tester.ensureVisible(
        find.byKey(const Key('evolution-measurement-503')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('evolution-measurement-503')));
      await tester.pumpAndSettle();
      expect(find.text('< 5 mg/dL'), findsOneWidget);
      expect(find.textContaining('Fuera del gráfico:'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'one biomarker can fail and retry without preventing the others from loading',
    (tester) async {
      final backend = _Backend();
      backend.analyses = [
        _analysis(
          results: [
            _result(501, 'Glucosa', 'glucose'),
            _result(601, 'TSH', 'tsh'),
          ],
        ),
      ];
      backend.failedCodes.add('glucose');
      await _show(tester, backend.client);
      expect(
        find.byKey(const ValueKey('retry-biomarker-glucose')),
        findsOneWidget,
      );
      expect(find.text('Tirotrofina'), findsOneWidget);
      backend.failedCodes.clear();
      await tester.tap(find.byKey(const ValueKey('retry-biomarker-glucose')));
      await tester.pumpAndSettle();
      expect(find.text('Glucosa plasmática'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('retry-biomarker-glucose')),
        findsNothing,
      );
    },
  );

  testWidgets('a late card response cannot overwrite the refreshed overview', (
    tester,
  ) async {
    final backend = _Backend();
    final delayed = Completer<http.Response>();
    backend.delayedGlucose = delayed;
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCiclaTheme(),
        home: BiomarkerEvolutionScreen(apiClient: backend.client),
      ),
    );
    await tester.pump();
    await tester.pump();
    backend.delayedGlucose = null;
    backend.evolutions['glucose'] = _evolution(
      'glucose',
      'Glucosa actualizada',
      [_measurement(505, '2026-10-10', 99)],
    );
    await tester.tap(find.byKey(const Key('refresh-evolution')));
    await tester.pumpAndSettle();
    expect(find.text('Glucosa actualizada'), findsOneWidget);
    delayed.complete(
      http.Response(
        jsonEncode(
          _evolution('glucose', 'Respuesta anterior', [
            _measurement(501, '2026-08-01', 92),
          ]),
        ),
        200,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Glucosa actualizada'), findsOneWidget);
    expect(find.text('Respuesta anterior'), findsNothing);
    expect(
      tester
          .widget<BiomarkerEvolutionChart>(find.byType(BiomarkerEvolutionChart))
          .series
          .points
          .single
          .resultId,
      505,
    );
  });

  testWidgets(
    'shows ambiguous and unmatched results separately and excludes drafts',
    (tester) async {
      final backend = _Backend();
      backend.analyses = [
        _analysis(
          results: [
            _result(501, 'Glucosa', 'glucose'),
            _result(701, 'Resultado ambiguo', null, status: 'AMBIGUOUS'),
            _result(702, 'Resultado sin asociación', null, status: 'UNMATCHED'),
          ],
        ),
        _analysis(
          id: 99,
          status: 'PENDING_REVIEW',
          results: [_result(999, 'Borrador', 'draft')],
        ),
      ];
      await _show(tester, backend.client);
      expect(find.text('Borrador'), findsNothing);
      await tester.scrollUntilVisible(
        find.byKey(const Key('unassociated-result-701')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Resultado ambiguo'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('unassociated-result-702')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Resultado sin asociación'), findsOneWidget);
      expect(backend.requests.any((path) => path.contains('/draft/')), isFalse);
    },
  );

  testWidgets(
    'refreshes the table after leaving an analysis and the overview after leaving the table',
    (tester) async {
      final backend = _Backend();
      await _show(tester, backend.client);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('open-measurements-glucose')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('open-measurements-glucose')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('open-measurements-glucose')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('evolution-measurement-501')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('evolution-open-analysis')));
      await tester.pumpAndSettle();
      expect(find.text('Detalle del estudio'), findsOneWidget);
      backend.analyses = [];
      backend.evolutions['glucose'] = _evolution(
        'glucose',
        'Glucosa plasmática',
        [],
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        find.text('Este biomarcador todavía no tiene mediciones confirmadas.'),
        findsOneWidget,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Todavía no tenés resultados confirmados'),
        findsOneWidget,
      );
      expect(find.byType(BiomarkerEvolutionChart), findsNothing);
    },
  );

  testWidgets(
    'handles an empty account without requesting an arbitrary biomarker',
    (tester) async {
      final backend = _Backend()..analyses = [];
      await _show(tester, backend.client, width: 320);
      expect(
        find.textContaining('Todavía no tenés resultados confirmados'),
        findsOneWidget,
      );
      expect(backend.requests, ['/api/analyses']);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'biomarkers without comparable points still open their ordered table with missing dates last',
    (tester) async {
      final backend = _Backend();
      backend.evolutions['glucose'] = _evolution(
        'glucose',
        'Glucosa plasmática',
        [
          _measurement(503, null, 90, exclusion: 'MISSING_ANALYSIS_DATE'),
          _measurement(
            502,
            '2026-10-01',
            null,
            value: '< 5',
            exclusion: 'BOUNDED_VALUE',
          ),
          _measurement(
            501,
            '2026-08-01',
            null,
            value: 'Negativo',
            exclusion: 'NON_NUMERIC_VALUE',
          ),
        ],
      );
      await _show(tester, backend.client, width: 320);
      expect(
        find.textContaining('No hay mediciones comparables'),
        findsOneWidget,
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('open-measurements-glucose')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('open-measurements-glucose')));
      await tester.pumpAndSettle();
      final table = tester.widget<DataTable>(find.byType(DataTable));
      expect(
        table.rows.map((row) => (row.cells.first.child as TextButton).key),
        [
          const Key('evolution-measurement-501'),
          const Key('evolution-measurement-502'),
          const Key('evolution-measurement-503'),
        ],
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('can retry the source list and a table load independently', (
    tester,
  ) async {
    final backend = _Backend()..failSources = true;
    await _show(tester, backend.client);
    expect(find.text('No pudimos cargar tus biomarcadores.'), findsOneWidget);
    backend.failSources = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('open-measurements-glucose')),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const ValueKey('open-measurements-glucose')));
    await tester.pumpAndSettle();
    backend.failEvolution = true;
    await tester.tap(find.byTooltip('Actualizar mediciones'));
    await tester.pumpAndSettle();
    expect(
      find.text('No pudimos cargar las mediciones de este biomarcador.'),
      findsOneWidget,
    );
    backend.failEvolution = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.byType(DataTable), findsOneWidget);
  });

  test('evolution requests reuse session expiry and reject previous-session responses', () async {
    final response = Completer<http.Response>();
    final api = CiclaApiClient(
      config: _config,
      httpClient: MockClient((_) => response.future),
    )..setAccessToken('first-session');
    final request = api.getBiomarkerEvolution('glucose');
    final assertion = expectLater(
      request,
      throwsA(isA<SessionExpiredException>()),
    );
    api.setAccessToken('second-session');
    response.complete(
      http.Response(jsonEncode(_evolution('glucose', 'Glucosa', [])), 200),
    );
    await assertion;
    var expired = false;
    final unauthorized =
        CiclaApiClient(
            config: _config,
            httpClient: MockClient((_) async => http.Response('', 401)),
          )
          ..setAccessToken('expired')
          ..onSessionExpired = () => expired = true;
    await expectLater(
      unauthorized.getBiomarkerEvolution('glucose'),
      throwsA(isA<SessionExpiredException>()),
    );
    expect(expired, isTrue);
  });
}

// Reused by the widget suite and the iOS integration test; all records are synthetic.
void registerCombinedEvolutionFlowTest({bool nativePdf = false}) {
  testWidgets(
    'combined evolution flow preserves classifications, study ranges and original documents',
    (tester) async {
      const cases = [
        (
          value: 105,
          classification: 'ABOVE_RANGE',
          reason: 'VALUE_ABOVE_MAXIMUM',
          minimum: '70',
          maximum: '100',
          original: '70 - 100 mg/dL',
          label: 'Alto',
          range: '70 - 100 mg/dL',
        ),
        (
          value: 105,
          classification: 'WITHIN_RANGE',
          reason: 'VALUE_WITHIN_RANGE',
          minimum: '70',
          maximum: '110',
          original: '70 - 110 mg/dL',
          label: 'Dentro del rango',
          range: '70 - 110 mg/dL',
        ),
        (
          value: 65,
          classification: 'BELOW_RANGE',
          reason: 'VALUE_BELOW_MINIMUM',
          minimum: '70',
          maximum: '100',
          original: '70 - 100 mg/dL',
          label: 'Bajo',
          range: '70 - 100 mg/dL',
        ),
        (
          value: 85,
          classification: 'BELOW_RANGE',
          reason: 'VALUE_BELOW_MINIMUM',
          minimum: '90',
          maximum: null,
          original: null,
          label: 'Bajo',
          range: 'Desde 90',
        ),
        (
          value: 105,
          classification: 'ABOVE_RANGE',
          reason: 'VALUE_ABOVE_MAXIMUM',
          minimum: null,
          maximum: '100',
          original: null,
          label: 'Alto',
          range: 'Hasta 100',
        ),
        (
          value: 92,
          classification: 'UNCLASSIFIED',
          reason: 'MISSING_REFERENCE_RANGE',
          minimum: null,
          maximum: null,
          original: null,
          label: 'Sin clasificar',
          range: 'No informado',
        ),
        (
          value: 120,
          classification: 'UNCLASSIFIED',
          reason: 'AMBIGUOUS_REFERENCE_RANGE',
          minimum: null,
          maximum: null,
          original: 'Condicion A: 70 a 100\nCondicion B: 100 a 140',
          label: 'Sin clasificar',
          range: 'Condicion A: 70 a 100\nCondicion B: 100 a 140',
        ),
      ];
      final backend = _Backend()..analyses = [];
      final measurements = <Map<String, dynamic>>[];
      for (var index = 0; index < cases.length; index++) {
        final item = cases[index];
        final id = 501 + index;
        final analysisId = 101 + index;
        final date = '2026-10-0${index + 1}';
        final range = item.range == 'No informado'
            ? null
            : {
                'minimum': item.minimum,
                'maximum': item.maximum,
                'originalText': item.original,
              };
        final measurement = _measurement(id, date, item.value)
          ..['analysisId'] = analysisId
          ..['classification'] = item.classification
          ..['classificationReason'] = item.reason
          ..['referenceRange'] = range
          ..['document'] = {
            'id': analysisId,
            'fileName': 'estudio-$analysisId.pdf',
          };
        measurements.add(measurement);
        backend.analyses.add(
          _analysis(
              id: analysisId,
              results: [
                _result(id, 'Glucosa en sangre', 'glucose')
                  ..['value'] = item.value.toString()
                  ..['classification'] = item.classification
                  ..['classificationReason'] = item.reason
                  ..['referenceRange'] = range,
              ],
            )
            ..['analysisDate'] = date
            ..['document'] = {
              'id': analysisId,
              'fileName': 'estudio-$analysisId.pdf',
              'contentType': 'application/pdf',
              'sizeBytes': 1000,
            },
        );
        if (nativePdf) {
          backend.documents[analysisId] = _syntheticEvolutionPdf([
            'Estudio sintetico $analysisId',
            'Fecha: $date',
            'Glucosa: ${item.value} mg/dL',
            'Rango original:',
            ...item.range.split('\n'),
          ]);
        }
      }
      // A pending draft must not leak into the confirmed evolution flow.
      backend.analyses.add(
        _analysis(
          id: 999,
          status: 'PENDING_REVIEW',
          results: [_result(999, 'Borrador', 'draft')],
        ),
      );
      backend.evolutions['glucose'] = _evolution(
        'glucose',
        'Glucosa plasmática',
        measurements.reversed.toList(),
      );
      expect(
        (await backend.client.getBiomarkerEvolution('glucose'))
            .measurements
            .length,
        cases.length,
      );
      await _show(tester, backend.client);
      expect(find.text('Borrador'), findsNothing);
      final chart = find.byKey(const ValueKey('open-chart-glucose|mg/dL'));
      await _waitForEvolutionFlowWidget(tester, chart);
      await tester.ensureVisible(chart);
      await tester.pumpAndSettle();
      for (var index = 0; index < cases.length; index++) {
        final point = find.byKey(
          ValueKey('chart-point-glucose|mg/dL-${501 + index}'),
        );
        expect(
          tester.widget<Semantics>(point).properties.label,
          contains(cases[index].label),
        );
      }
      await tester.tap(chart);
      await _waitForEvolutionFlowWidget(tester, find.byType(DataTable));
      final table = tester.widget<DataTable>(find.byType(DataTable));
      expect(table.rows.length, cases.length);
      expect(
        table.rows.map((row) => (row.cells.first.child as TextButton).key),
        [
          for (var index = 0; index < cases.length; index++)
            Key('evolution-measurement-${501 + index}'),
        ],
      );
      for (var index = 0; index < cases.length; index++) {
        final item = cases[index];
        final id = 501 + index;
        final analysisId = 101 + index;
        expect(
          tester.widget<Text>(find.byKey(ValueKey('evolution-range-$id'))).data,
          item.range,
        );
        final badge = find.byKey(ValueKey('evolution-classification-$id'));
        expect(
          find.descendant(of: badge, matching: find.text(item.label)),
          findsOneWidget,
        );
        final row = find.byKey(Key('evolution-measurement-$id'));
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        await tester.tap(row);
        await tester.pumpAndSettle();
        final sheet = find.byType(BottomSheet);
        expect(
          find.descendant(
            of: sheet,
            matching: find.text('${item.value} mg/dL'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sheet, matching: find.text(item.label)),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: sheet,
            matching: find.text('Rango de referencia: ${item.range}'),
          ),
          findsOneWidget,
        );
        final openAnalysis = find.byKey(const Key('evolution-open-analysis'));
        await tester.ensureVisible(openAnalysis);
        await tester.tap(openAnalysis);
        final result = find.byKey(Key('analysis-result-$id'));
        await _waitForEvolutionFlowWidget(tester, result);
        expect(backend.requests.last, '/api/analyses/$analysisId');
        await tester.scrollUntilVisible(result, 200);
        expect(
          find.descendant(
            of: result,
            matching: find.text('${item.value} mg/dL'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: result, matching: find.text(item.label)),
          findsOneWidget,
        );
        if (item.range != 'No informado') {
          expect(
            find.descendant(
              of: result,
              matching: find.text('Rango de referencia: ${item.range}'),
            ),
            findsOneWidget,
          );
        }
        final pdfButton = find.byKey(const Key('open-analysis-document'));
        await tester.ensureVisible(pdfButton);
        await tester.pumpAndSettle();
        await tester.tap(pdfButton);
        if (nativePdf) {
          // Wait for the real viewer's native document rather than replacing it.
          PdfDocument? document;
          final deadline = DateTime.now().add(const Duration(seconds: 30));
          while (document == null && DateTime.now().isBefore(deadline)) {
            await tester.pump(const Duration(milliseconds: 200));
            final viewers = find.byType(PdfViewer);
            if (viewers.evaluate().isNotEmpty) {
              document = tester
                  .widget<PdfViewer>(viewers)
                  .documentRef
                  .resolveListenable()
                  .document;
            }
          }
          expect(document, isNotNull);
          final page = document!.pages.single;
          final text = await page.loadText();
          expect(text?.fullText, contains('Estudio sintetico $analysisId'));
          expect(text?.fullText, contains('Glucosa: ${item.value} mg/dL'));
          for (final line in item.range.split('\n')) {
            expect(text?.fullText, contains(line));
          }
          final renderedPage = await page.render(
            fullWidth: 300,
            fullHeight: 400,
          );
          expect(renderedPage, isNotNull);
          expect(renderedPage!.width, greaterThan(0));
          renderedPage.dispose();
        }
        await tester.pumpAndSettle();
        expect(find.byType(BloodAnalysisDocumentScreen), findsOneWidget);
        expect(find.text('estudio-$analysisId.pdf'), findsOneWidget);
        expect(backend.requests.last, '/api/analyses/$analysisId/document');
        await tester.pageBack();
        await _waitForEvolutionFlowWidget(tester, result);
        await tester.pageBack();
        await _waitForEvolutionFlowWidget(tester, find.byType(DataTable));
      }
      await tester.tap(find.byTooltip('Actualizar mediciones'));
      await _waitForEvolutionFlowWidget(tester, find.byType(DataTable));
      for (var index = 0; index < cases.length; index++) {
        expect(
          tester
              .widget<Text>(
                find.byKey(ValueKey('evolution-range-${501 + index}')),
              )
              .data,
          cases[index].range,
        );
      }
      expect(tester.takeException(), isNull);
    },
  );
}

Future<void> _waitForEvolutionFlowWidget(
  WidgetTester tester,
  Finder finder,
) async {
  final deadline = DateTime.now().add(const Duration(seconds: 30));
  while (finder.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(finder, findsWidgets);
  await tester.pumpAndSettle();
}

// Minimal valid, one-page PDF with ASCII-only synthetic data and a correct xref.
List<int> _syntheticEvolutionPdf(List<String> lines) {
  final stream = StringBuffer('BT /F1 14 Tf 40 740 Td 22 TL\n');
  for (final line in lines) {
    stream.writeln(
      '(${line.replaceAll('\\', '\\\\').replaceAll('(', '\\(').replaceAll(')', '\\)')}) Tj T*',
    );
  }
  stream.write('ET');
  final objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 600 800] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
    '<< /Length ${ascii.encode(stream.toString()).length} >>\nstream\n$stream\nendstream',
  ];
  final pdf = StringBuffer('%PDF-1.4\n');
  final offsets = <int>[0];
  for (var index = 0; index < objects.length; index++) {
    offsets.add(ascii.encode(pdf.toString()).length);
    pdf.writeln('${index + 1} 0 obj\n${objects[index]}\nendobj');
  }
  final xref = ascii.encode(pdf.toString()).length;
  pdf.writeln('xref\n0 ${objects.length + 1}\n0000000000 65535 f ');
  for (final offset in offsets.skip(1)) {
    pdf.writeln('${offset.toString().padLeft(10, '0')} 00000 n ');
  }
  pdf.write(
    'trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n',
  );
  return ascii.encode(pdf.toString());
}

class _Backend {
  late final client = CiclaApiClient(
    config: _config,
    httpClient: MockClient(_respond),
  )..setAccessToken('test-token');
  final requests = <String>[];
  var failSources = false;
  var failEvolution = false;
  final failedCodes = <String>{};
  var failDocument = false;
  final documents = <int, List<int>>{};
  Completer<http.Response>? delayedGlucose;
  List<Map<String, dynamic>> analyses = [_analysis()];
  final evolutions = {
    'glucose': _evolution('glucose', 'Glucosa plasmática', [
      _measurement(501, '2026-08-01', 92),
      _measurement(502, '2026-10-01', 105),
    ]),
    'tsh': _evolution('tsh', 'Tirotrofina', [
      _measurement(601, '2026-08-01', 2.5, unit: 'mUI/L', code: 'tsh'),
    ]),
  };

  Future<http.Response> _respond(http.Request request) async {
    expectSync(request.headers['Authorization'], 'Bearer test-token');
    requests.add(request.url.path);
    if (request.url.path == '/api/periods') return http.Response('[]', 200);
    if (request.url.path == '/api/cycles/recent') {
      return http.Response('[]', 200);
    }
    if (request.url.path == '/api/analyses') {
      return http.Response(jsonEncode(analyses), failSources ? 500 : 200);
    }
    if (request.url.pathSegments.length == 3 &&
        request.url.pathSegments[1] == 'analyses') {
      final analysisId = int.tryParse(request.url.pathSegments.last);
      final analysis = analyses
          .where((item) => item['id'] == analysisId)
          .firstOrNull;
      return http.Response(
        jsonEncode(analysis),
        analysis == null ? 404 : 200,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      );
    }
    if (request.url.path.endsWith('/document')) {
      final bytes = documents[int.tryParse(request.url.pathSegments[2])];
      if (failDocument || bytes == null) {
        return http.Response('', failDocument ? 500 : 404);
      }
      return http.Response.bytes(
        bytes,
        200,
        headers: const {'content-type': 'application/pdf'},
      );
    }
    if (request.url.path == '/api/biomarkers/glucose/evolution' &&
        delayedGlucose != null) {
      return delayedGlucose!.future;
    }
    final code = request.url.pathSegments[2];
    return http.Response(
      jsonEncode(evolutions[code]),
      failEvolution || failedCodes.contains(code) ? 500 : 200,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );
  }
}

Map<String, dynamic> _analysis({
  int id = 47,
  String status = 'CONFIRMED',
  List<Map<String, dynamic>>? results,
}) => {
  'id': id,
  'status': status,
  'extractionStatus': 'COMPLETED',
  'analysisDate': '2026-08-01',
  'document': {
    'id': 81,
    'fileName': 'agosto.pdf',
    'contentType': 'application/pdf',
    'sizeBytes': 300,
  },
  'results': results ?? [_result(501, 'Glucosa', 'glucose')],
};

Map<String, dynamic> _result(
  int id,
  String name,
  String? code, {
  String status = 'MATCHED',
}) => {
  'id': id,
  'originalName': name,
  'value': '92',
  'valueType': 'NUMERIC',
  'unit': 'mg/dL',
  'referenceRange': null,
  'classification': 'UNCLASSIFIED',
  'classificationReason': 'MISSING_REFERENCE_RANGE',
  'association': {
    'status': status,
    'reason': status == 'MATCHED' ? 'CATALOG_ALIAS' : 'NO_MATCH',
    'biomarkerCode': code,
    'candidateCodes': [],
  },
};

Map<String, dynamic> _measurement(
  int id,
  String? date,
  num? numericValue, {
  String? value,
  String unit = 'mg/dL',
  String code = 'glucose',
  String? exclusion,
}) => {
  'resultId': id,
  'analysisId': id == 502 ? 58 : 47,
  'analysisDate': date,
  'originalName': code == 'tsh' ? 'TSH' : 'Glucosa en sangre',
  'value': value ?? numericValue.toString(),
  'numericValue': numericValue,
  'valueType': exclusion == 'BOUNDED_VALUE' ? 'NUMERIC_BOUND' : 'NUMERIC',
  'unit': unit,
  'normalizedUnit': unit,
  'referenceRange': {
    'minimum': '70',
    'maximum': id == 502 ? '110' : '100',
    'originalText': id == 502 ? '70 - 110' : '70 - 100',
  },
  'classification': 'UNCLASSIFIED',
  'classificationReason': 'MISSING_REFERENCE_RANGE',
  'document': {'id': id, 'fileName': id == 502 ? 'octubre.pdf' : 'agosto.pdf'},
  'plot': {
    'eligibility': exclusion == null ? 'ELIGIBLE' : 'INELIGIBLE',
    'seriesKey': exclusion == null ? '$code|$unit' : null,
    'exclusionReason': exclusion,
  },
};

Map<String, dynamic> _evolution(
  String code,
  String name,
  List<Map<String, dynamic>> measurements,
) {
  final bySeries = <String, List<Map<String, dynamic>>>{};
  for (final measurement in measurements) {
    final plot = measurement['plot'] as Map<String, dynamic>;
    if (plot['eligibility'] == 'ELIGIBLE') {
      bySeries
          .putIfAbsent(plot['seriesKey'] as String, () => [])
          .add(measurement);
    }
  }
  return {
    'biomarker': {'code': code, 'displayName': name},
    'order': 'ASC',
    'measurements': measurements,
    'series': [
      for (final entry in bySeries.entries)
        {
          'key': entry.key,
          'unit': entry.value.first['unit'],
          'points': [
            for (final measurement in entry.value)
              {
                'resultId': measurement['resultId'],
                'analysisId': measurement['analysisId'],
                'analysisDate': measurement['analysisDate'],
                'numericValue': measurement['numericValue'],
              },
          ],
        },
    ],
  };
}
