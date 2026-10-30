import 'dart:async';
import 'dart:convert';

import 'package:cicla_mobile/src/analysis/biomarker_evolution_chart.dart';
import 'package:cicla_mobile/src/analysis/biomarker_evolution_screen.dart';
import 'package:cicla_mobile/src/analysis/blood_analysis_document_screen.dart';
import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/history/medical_history_screen.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/medical_history_test_data.dart';

Future<void> _show(
  WidgetTester tester,
  _Backend backend, {
  double scale = 1,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildCiclaTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: MedicalHistoryScreen(apiClient: backend.api),
    ),
  );
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    find.byKey(const Key('medical-history-biomarkers')),
    200,
  );
  await tester.pumpAndSettle();
}

Future<void> _openBiomarker(WidgetTester tester, String code) async {
  final row = find.byKey(ValueKey('history-biomarker-$code'));
  await tester.scrollUntilVisible(row, 200);
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

Future<void> _openMeasurement(WidgetTester tester, int id) async {
  final row = find.byKey(Key('evolution-measurement-$id'));
  await tester.scrollUntilVisible(
    row,
    200,
    scrollable: find.byType(Scrollable).last,
  );
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

/// Pull to refresh on the screen on top.
Future<void> _refresh(WidgetTester tester) async {
  unawaited(
    tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator).last)
        .onRefresh(),
  );
  await tester.pumpAndSettle();
}

Finder _inSheet(Finder finder) =>
    find.descendant(of: find.byType(BottomSheet), matching: finder);

void main() {
  testWidgets('measurement refresh keeps the list position', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final measurements = [
      for (var id = 1000; id < 1020; id++) _measurement(id, 47),
    ];
    final pending = Completer<BiomarkerEvolution>();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCiclaTheme(),
        home: BiomarkerMeasurementsScreen(
          apiClient: _Backend().api,
          biomarkerCode: 'glucose',
          initialEvolution: BiomarkerEvolution.fromJson(
            _evolution('glucose', measurements),
          ),
          loadEvolution: () => pending.future,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final row = find.byKey(const Key('evolution-measurement-1004'));
    await tester.scrollUntilVisible(row, 200);
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    final vertical = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    final before = vertical.pixels;
    expect(before, greaterThan(0));
    unawaited(
      tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh(),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('evolution-measurement-1004')), findsNothing);
    measurements[4] = {...measurements[4], 'value': '99'};
    pending.complete(
      BiomarkerEvolution.fromJson(_evolution('glucose', measurements)),
    );
    await tester.pumpAndSettle();
    expect(vertical.pixels, closeTo(before, 0.1));
    expect(find.text('99 mg/dL'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'rows summarize each biomarker from the history alone at scale $scale',
      (tester) async {
        final backend = _Backend();
        await _show(tester, backend, scale: scale);

        expect(find.text('Otros resultados'), findsNothing);
        expect(find.text('Resultado sin asociación'), findsNothing);
        expect(find.text('Resultado ambiguo'), findsNothing);
        final glucose = find.byKey(const ValueKey('history-biomarker-glucose'));
        // The draft result of a pending review is not counted.
        for (final text in ['Glucosa', '2 mediciones · 1 oct', '105 mg/dL']) {
          expect(
            find.descendant(of: glucose, matching: find.text(text)),
            findsOneWidget,
          );
        }
        expect(
          find.descendant(of: glucose, matching: find.text('En rango')),
          findsOneWidget,
        );
        final tsh = find.byKey(const ValueKey('history-biomarker-tsh'));
        await tester.scrollUntilVisible(tsh, 200);
        expect(
          find.descendant(of: tsh, matching: find.text('1 medición · 1 ago')),
          findsOneWidget,
        );
        final sparkline = find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint && widget.size == const Size(64, 28),
        );
        final singleMeasurement = find.descendant(of: tsh, matching: sparkline);
        expect(singleMeasurement, findsOneWidget);
        expect(singleMeasurement, paints..circle(x: 32, y: 14, radius: 3.5));
        expect(singleMeasurement, paintsExactlyCountTimes(#drawCircle, 1));
        expect(singleMeasurement, paintsExactlyCountTimes(#drawPath, 0));
        final multipleMeasurements = find.descendant(
          of: glucose,
          matching: sparkline,
        );
        expect(multipleMeasurements, paintsExactlyCountTimes(#drawPath, 1));
        expect(multipleMeasurements, paintsExactlyCountTimes(#drawCircle, 1));
        expect(
          tester.getTopLeft(glucose).dy,
          lessThan(tester.getTopLeft(tsh).dy),
        );
        expect(find.byType(BiomarkerEvolutionChart), findsNothing);
        expect(
          backend.requests.where((path) => path.startsWith('/api/biomarkers')),
          isEmpty,
        );
        expect(find.byType(Scrollable), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'a row opens the chart, measurement, original study and matching PDF',
    (tester) async {
      final backend = _Backend();
      await _show(tester, backend);
      await _openBiomarker(tester, 'glucose');
      expect(find.byType(BiomarkerMeasurementsScreen), findsOneWidget);
      expect(find.text('Glucosa plasmática'), findsOneWidget);
      final chart = tester.widget<BiomarkerEvolutionChart>(
        find.byKey(const ValueKey('evolution-chart-glucose-glucose|mg/dL')),
      );
      expect(chart.measurements.map((item) => item.resultId), [501, 502]);
      expect(chart.series.points.map((point) => point.resultId), [501, 502]);
      expect(
        find.byKey(const Key('evolution-measurement-999'), skipOffstage: false),
        findsNothing,
      );
      await _openMeasurement(tester, 502);
      expect(_inSheet(find.text('105 mg/dL')), findsOneWidget);
      expect(_inSheet(find.text('70 - 110')), findsOneWidget);

      final analysis = find.byKey(const Key('evolution-open-analysis'));
      await tester.ensureVisible(analysis);
      await tester.tap(analysis);
      await tester.pumpAndSettle();
      expect(backend.requests, contains('/api/analyses/58'));
      expect(find.text('octubre.pdf'), findsOneWidget);
      final pdf = find.byKey(const Key('open-analysis-document'));
      await tester.ensureVisible(pdf);
      await tester.tap(pdf);
      await tester.pumpAndSettle();
      final document = tester.widget<BloodAnalysisDocumentScreen>(
        find.byType(BloodAnalysisDocumentScreen),
      );
      expect(document.analysisId, 58);
      expect(document.fileName, 'octubre.pdf');
      expect(backend.requests.last, '/api/analyses/58/document');

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _openMeasurement(tester, 501);
      final firstAnalysis = find.byKey(const Key('evolution-open-analysis'));
      await tester.ensureVisible(firstAnalysis);
      await tester.tap(firstAnalysis);
      await tester.pumpAndSettle();
      // Results outside the catalog stay in their study.
      await tester.scrollUntilVisible(
        find.text('Resultado sin asociación'),
        200,
      );
      expect(find.text('Resultado sin asociación'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Resultado ambiguo'), 200);
      expect(find.text('Resultado ambiguo'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('PDF can also open directly from the selected measurement', (
    tester,
  ) async {
    final backend = _Backend();
    await _show(tester, backend);
    await _openBiomarker(tester, 'glucose');
    await _openMeasurement(tester, 501);
    final button = find.byKey(const Key('evolution-open-document'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    final document = tester.widget<BloodAnalysisDocumentScreen>(
      find.byType(BloodAnalysisDocumentScreen),
    );
    expect(document.analysisId, 47);
    expect(document.fileName, 'agosto.pdf');
    expect(backend.requests.last, '/api/analyses/47/document');
  });

  testWidgets('a failed evolution can be retried from its screen', (
    tester,
  ) async {
    final backend = _Backend()..failGlucose = true;
    await _show(tester, backend);
    await _openBiomarker(tester, 'glucose');
    expect(
      find.text('No pudimos cargar las mediciones de este biomarcador.'),
      findsOneWidget,
    );
    backend.failGlucose = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('evolution-chart-glucose-glucose|mg/dL')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'refresh uses current study associations and preserves source restrictions',
    (tester) async {
      final backend = _Backend();
      await _show(tester, backend);
      await _openBiomarker(tester, 'glucose');
      expect(
        find.byKey(const Key('evolution-measurement-502'), skipOffstage: false),
        findsOneWidget,
      );
      backend.removeOctoberResult = true;
      await _refresh(tester);
      expect(
        find.byKey(const Key('evolution-measurement-501'), skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('evolution-measurement-502'), skipOffstage: false),
        findsNothing,
      );
      expect(
        find.byKey(const Key('evolution-measurement-999'), skipOffstage: false),
        findsNothing,
      );
      final chart = tester.widget<BiomarkerEvolutionChart>(
        find.byKey(const ValueKey('evolution-chart-glucose-glucose|mg/dL')),
      );
      expect(chart.series.points.map((point) => point.resultId), [501]);

      await tester.pageBack();
      await tester.pumpAndSettle();
      final glucose = find.byKey(const ValueKey('history-biomarker-glucose'));
      await tester.scrollUntilVisible(glucose, 200);
      expect(
        find.descendant(of: glucose, matching: find.text('1 medición · 1 ago')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('non-comparable measurements remain listed without a chart', (
    tester,
  ) async {
    final backend = _Backend()..ineligibleGlucose = true;
    await _show(tester, backend);
    await _openBiomarker(tester, 'glucose');
    expect(
      find.text(
        'No hay mediciones comparables para graficar. Podés consultarlas en la lista.',
      ),
      findsOneWidget,
    );
    expect(find.byType(BiomarkerEvolutionChart), findsNothing);
    await _openMeasurement(tester, 501);
    expect(_inSheet(find.text('Fuera del gráfico')), findsOneWidget);
    expect(_inSheet(find.text('Unidad no compatible')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _Backend {
  late final api = CiclaApiClient(
    config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
    httpClient: MockClient(_respond),
  )..setAccessToken('history-token');
  final requests = <String>[];
  bool failGlucose = false;
  bool removeOctoberResult = false;
  bool ineligibleGlucose = false;

  Future<http.Response> _respond(http.Request request) async {
    expectSync(request.headers['Authorization'], 'Bearer history-token');
    final path = request.url.path;
    requests.add(path);
    final analyses = [
      _analysis(47, [
        _result(501, 'Glucosa', 'glucose'),
        _result(601, 'TSH', 'tsh'),
        _result(700, 'Resultado sin asociación', null),
        _result(701, 'Resultado ambiguo', null, ambiguous: true),
      ]),
      _analysis(
        58,
        removeOctoberResult ? [] : [_result(502, 'Glucosa', 'glucose')],
      ),
      _analysis(99, [_result(999, 'Borrador', 'glucose')], confirmed: false),
    ];
    if ({
      '/api/medical-history',
      '/api/medical-history/summary',
      '/api/medical-history/studies',
    }.contains(path)) {
      return _json(
        medicalHistoryJson(
          currentContraceptive: null,
          periods: const [],
          symptoms: const [],
          analyses: analyses,
          otherStudies: const [],
          requestUri: request.url,
        ),
      );
    }
    if (path == '/api/contraception/current') return http.Response('', 204);
    if ([
      '/api/periods',
      '/api/symptoms',
      '/api/other-studies',
    ].contains(path)) {
      return _json([]);
    }
    if (path == '/api/analyses') return _json(analyses);
    if (path.endsWith('/document')) return http.Response('', 500);
    if (path.startsWith('/api/analyses/')) {
      return _json(
        analyses.firstWhere(
          (analysis) => analysis['id'].toString() == path.split('/').last,
        ),
      );
    }
    if (path == '/api/biomarkers/glucose/evolution') {
      return _json(
        filterTestEvolutionJson(
          _evolution('glucose', [
            _measurement(501, 47, ineligible: ineligibleGlucose),
            if (!removeOctoberResult)
              _measurement(502, 58, ineligible: ineligibleGlucose),
          ]),
          request.url,
        ),
        status: failGlucose ? 500 : 200,
      );
    }
    if (path == '/api/biomarkers/tsh/evolution') {
      return _json(
        filterTestEvolutionJson(
          _evolution('tsh', [_measurement(601, 47, tsh: true)]),
          request.url,
        ),
      );
    }
    throw StateError('Unexpected request: $path');
  }
}

http.Response _json(Object body, {int status = 200}) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, dynamic> _analysis(
  int id,
  List<Map<String, dynamic>> results, {
  bool confirmed = true,
}) => {
  'id': id,
  'status': confirmed ? 'CONFIRMED' : 'PENDING_REVIEW',
  'extractionStatus': 'COMPLETED',
  'analysisDate': id == 47 ? '2026-08-01' : '2026-10-01',
  'document': {
    'id': id,
    'fileName': id == 47 ? 'agosto.pdf' : 'octubre.pdf',
    'contentType': 'application/pdf',
    'sizeBytes': 100,
  },
  'results': results,
};

Map<String, dynamic> _result(
  int id,
  String name,
  String? code, {
  bool ambiguous = false,
}) => {
  'id': id,
  'originalName': name,
  'value': id == 502 ? '105' : '92',
  'valueType': 'NUMERIC',
  'unit': code == 'tsh' ? 'mUI/L' : 'mg/dL',
  'referenceRange': {
    'minimum': '70',
    'maximum': id == 502 ? '110' : '100',
    'originalText': id == 502 ? '70 - 110' : '70 - 100',
  },
  'classification': 'WITHIN_RANGE',
  'classificationReason': 'WITHIN_RANGE',
  'association': {
    'status': code == null
        ? (ambiguous ? 'AMBIGUOUS' : 'UNMATCHED')
        : 'MATCHED',
    'reason': 'CATALOG_ALIAS',
    'biomarkerCode': code,
  },
};

Map<String, dynamic> _measurement(
  int resultId,
  int analysisId, {
  bool tsh = false,
  bool ineligible = false,
}) => {
  'resultId': resultId,
  'analysisId': analysisId,
  'analysisDate': analysisId == 47 ? '2026-08-01' : '2026-10-01',
  'originalName': tsh ? 'TSH' : 'Glucosa',
  'value': resultId == 502 ? '105' : '92',
  'valueType': 'NUMERIC',
  'unit': tsh ? 'mUI/L' : 'mg/dL',
  'referenceRange': {
    'minimum': '70',
    'maximum': resultId == 502 ? '110' : '100',
    'originalText': resultId == 502 ? '70 - 110' : '70 - 100',
  },
  'classification': 'WITHIN_RANGE',
  'classificationReason': 'WITHIN_RANGE',
  'document': {'fileName': analysisId == 47 ? 'agosto.pdf' : 'octubre.pdf'},
  'plot': {
    'eligibility': ineligible ? 'INELIGIBLE' : 'ELIGIBLE',
    'seriesKey': ineligible ? null : (tsh ? 'tsh|mUI/L' : 'glucose|mg/dL'),
    'exclusionReason': ineligible ? 'UNSUPPORTED_UNIT' : null,
  },
};

Map<String, dynamic> _evolution(
  String code,
  List<Map<String, dynamic>> measurements,
) => {
  'biomarker': {
    'code': code,
    'displayName': code == 'glucose' ? 'Glucosa plasmática' : 'Tirotrofina',
  },
  'measurements': measurements,
  'series': [
    if ((measurements.first['plot'] as Map)['eligibility'] == 'ELIGIBLE')
      {
        'key': code == 'glucose' ? 'glucose|mg/dL' : 'tsh|mUI/L',
        'unit': code == 'glucose' ? 'mg/dL' : 'mUI/L',
        'points': [
          for (final measurement in measurements)
            {
              'resultId': measurement['resultId'],
              'analysisDate': measurement['analysisDate'],
              'numericValue': 92,
            },
        ],
      },
  ],
};
