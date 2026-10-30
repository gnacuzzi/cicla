import 'dart:async';
import 'dart:convert';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/analysis/blood_analysis_history_screen.dart';
import 'package:cicla_mobile/src/calendar/calendar_dates.dart';
import 'package:cicla_mobile/src/home/cicla_shell.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/history/medical_history_biomarker_row.dart';
import 'package:cicla_mobile/src/history/medical_history_screen.dart';
import 'package:cicla_mobile/src/history/medical_history_filters.dart';
import 'package:cicla_mobile/src/history/medical_history_state.dart';
import 'package:cicla_mobile/src/history/medical_history_summary.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/medical_history_test_data.dart';

final _month = DateTime(DateTime.now().year, DateTime.now().month - 1);
String _date(int day) => dateKey(DateTime(_month.year, _month.month, day));

Future<void> _show(
  WidgetTester tester,
  _Backend backend, {
  Widget? page,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildCiclaTheme(),
      home: page ?? MedicalHistoryScreen(apiClient: backend.api),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  registerMedicalHistoryRecordActionsTests();
  registerMedicalHistoryDeletionTests();
}

// Shared with the native integration runner; no saved clinical data is used.
void registerMedicalHistoryRecordActionsTests() {
  testWidgets(
    'history reuses symptom and period actions with cancel, errors and retry',
    (tester) async {
      final backend = _Backend();
      await _show(tester, backend);
      await _tap(
        tester,
        find.byKey(const Key('medical-history-menstruation-7')),
      );

      // Manage the day's symptoms: untick one, cancel leaving, fail, retry.
      await _tap(tester, find.byKey(Key('add-period-symptom-${_date(10)}')));
      await _tap(
        tester,
        find.byKey(const Key('symptom-option-Molestia de prueba')),
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Tenés cambios sin guardar'), findsOneWidget);
      await _tap(tester, find.text('Cancelar'));
      expect(backend.writes, isEmpty);
      backend.failOnce.add('DELETE /api/symptoms/71');
      await _tap(tester, find.byKey(const Key('save-symptoms')));
      expect(
        find.text('No pudimos guardar todos los cambios. Intentá de nuevo.'),
        findsOneWidget,
      );
      await _tap(tester, find.byKey(const Key('save-symptoms')));
      expect(backend.symptoms.map((symptom) => symptom['id']), [72, 73, 81]);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('period-detail-symptom-71')), findsNothing);
      expect(find.byKey(const Key('period-detail-symptom-72')), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      final summary = tester.widget<MedicalHistoryMenstruationSummary>(
        find.byKey(const Key('medical-history-menstruation-7')),
      );
      expect(summary.menstruation.symptoms.map((symptom) => symptom.id), [
        72,
        73,
      ]);
      await _tap(
        tester,
        find.byKey(const Key('medical-history-menstruation-7')),
      );

      // Shortening a period keeps its symptoms, so it saves without a warning.
      await _tap(tester, find.byTooltip('Editar período'));
      // Unmarking the first day moves the start one day later.
      await _tap(tester, find.byKey(Key('edit-day-${_date(10)}')));
      final writesBeforeCorrection = backend.writes.length;
      backend.failOnce.add('PUT /api/periods');
      await _tap(tester, find.byKey(const Key('save-periods')));
      expect(find.textContaining('Se eliminarán los síntomas'), findsNothing);
      expect(backend.writes, hasLength(writesBeforeCorrection + 1));
      expect(
        find.text('No pudimos guardar los cambios. Intentá de nuevo.'),
        findsOneWidget,
      );
      await _tap(tester, find.byKey(const Key('save-periods')));
      expect(backend.periods.first['startDate'], _date(11));
      expect(backend.periods.first['durationDays'], 4);
      expect(find.byKey(Key('period-detail-day-${_date(10)}')), findsNothing);
      expect(find.byKey(const Key('period-detail-symptom-73')), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _tap(
        tester,
        find.byKey(const Key('medical-history-menstruation-7')),
      );
      expect(find.text('Duración: 4 días'), findsOneWidget);

      await _tap(tester, find.byTooltip('Eliminar período'));
      await _tap(tester, find.text('Cancelar'));
      expect(backend.periods.map((period) => period['id']), [7, 8]);
      await _tap(tester, find.byTooltip('Eliminar período'));
      backend.failOnce.add('DELETE /api/periods/7');
      await _tap(tester, find.text('Eliminar'));
      expect(
        find.text('No pudimos eliminar el período. Intentá de nuevo.'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Eliminar'));
      expect(
        find.byKey(const Key('medical-history-menstruation-7')),
        findsNothing,
      );
      await _tap(
        tester,
        find.byKey(const Key('medical-history-menstruation-8')),
      );
      expect(find.text('Duración: 3 días'), findsOneWidget);
      expect(backend.periods.single['id'], 8);
      expect(backend.symptoms.single['id'], 81);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'history reuses confirmed analysis editing and deletion with cancel, errors and retry',
    (tester) async {
      final backend = _Backend();
      await _show(tester, backend);
      await _tap(
        tester,
        find.byKey(const Key('history-document-bloodAnalysis-7')),
      );
      await _tap(tester, find.byKey(const Key('edit-confirmed-analysis')));
      final value = find.byKey(const Key('result-value-701'));
      await tester.scrollUntilVisible(
        value,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(value, '105');
      await _tap(tester, find.byKey(const Key('cancel-analysis-edit')));
      expect(backend.writes, isEmpty);
      expect(find.text('92 mg/dL'), findsOneWidget);

      await _tap(tester, find.byKey(const Key('edit-confirmed-analysis')));
      await tester.scrollUntilVisible(
        value,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(value, '105');
      backend.failOnce.add('PATCH /api/analyses/7');
      await _tap(tester, find.byKey(const Key('save-analysis-corrections')));
      expect(
        find.text('No pudimos guardar los cambios. Intentá de nuevo.'),
        findsOneWidget,
      );
      expect((backend.analyses.first['results'] as List).single['value'], '92');
      await _tap(tester, find.byKey(const Key('save-analysis-corrections')));
      expect(find.text('105 mg/dL'), findsOneWidget);
      expect(backend.analyses.first['document'], _analysis(7)['document']);

      await _tap(tester, find.byKey(const Key('delete-analysis')));
      expect(
        find.textContaining('documento PDF y todos sus resultados'),
        findsOneWidget,
      );
      await _tap(tester, find.byKey(const Key('cancel-delete-analysis')));
      expect(backend.analyses, hasLength(2));
      await _tap(tester, find.byKey(const Key('delete-analysis')));
      backend.failOnce.add('DELETE /api/analyses/7');
      await _tap(tester, find.byKey(const Key('confirm-delete-analysis')));
      expect(
        find.text('No pudimos eliminar el estudio. Intentá de nuevo.'),
        findsOneWidget,
      );
      await _tap(tester, find.byKey(const Key('delete-analysis')));
      await _tap(tester, find.byKey(const Key('confirm-delete-analysis')));
      expect(find.byType(MedicalHistoryScreen), findsOneWidget);
      expect(find.text('Eliminamos el estudio.'), findsOneWidget);
      expect(backend.analyses.single['id'], 8);
      expect(backend.periods.map((period) => period['id']), [7, 8]);
      expect(tester.takeException(), isNull);
    },
  );
}

void registerMedicalHistoryDeletionTests() {
  for (final lastMeasurement in [false, true]) {
    testWidgets(
      'deleted analysis disappears from measurements, charts, PDFs and the existing studies screen (last: $lastMeasurement)',
      (tester) async {
        final backend = _Backend()..includeEvolution = true;
        if (lastMeasurement) backend.analyses.removeLast();
        backend.otherStudies.add({
          'id': 7,
          'name': 'Ecografía conservada',
          'studyDate': _date(12),
          'category': 'ULTRASOUND',
          'createdAt': '${_date(12)}T10:00:00Z',
          'document': {
            'id': 77,
            'fileName': 'ecografia.pdf',
            'contentType': 'application/pdf',
            'sizeBytes': 1024,
          },
        });
        final refresh = ValueNotifier(0);
        addTearDown(refresh.dispose);
        await _show(
          tester,
          backend,
          page: BloodAnalysisHistoryScreen(
            apiClient: backend.api,
            refresh: refresh,
          ),
        );
        // Like the shell, coming back from Historia refreshes Estudios.
        unawaited(
          Navigator.of(tester.element(find.byType(BloodAnalysisHistoryScreen)))
              .push(
                MaterialPageRoute<void>(
                  builder: (_) => MedicalHistoryScreen(apiClient: backend.api),
                ),
              )
              .then((_) => refresh.value++),
        );
        await tester.pumpAndSettle();
        tester
            .widget<MedicalHistoryFilterButton>(
              find.byType(MedicalHistoryFilterButton),
            )
            .onApply(
              MedicalHistoryFilters(
                dateRange: MedicalHistoryDateRange(
                  from: DateTime(_month.year, _month.month, 1),
                  to: DateTime(_month.year, _month.month, 20),
                ),
                studyCategories: {
                  MedicalHistoryStudyCategory.bloodAnalysis,
                  MedicalHistoryStudyCategory.ultrasound,
                },
              ),
            );
        await tester.pumpAndSettle();
        await _tap(tester, find.byKey(const Key('history-biomarker-glucose')));
        expect(find.byKey(const Key('edit-confirmed-analysis')), findsNothing);
        expect(find.byKey(const Key('delete-analysis')), findsNothing);
        await _tap(
          tester,
          find.byKey(
            const Key('evolution-measurement-701'),
            skipOffstage: false,
          ),
        );
        expect(
          find.byKey(const Key('evolution-open-analysis')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('evolution-open-document')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('edit-confirmed-analysis')), findsNothing);
        expect(find.byKey(const Key('delete-analysis')), findsNothing);
        await _tap(tester, find.byKey(const Key('evolution-open-analysis')));
        expect(
          find.byKey(const Key('edit-confirmed-analysis')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('delete-analysis')), findsOneWidget);
        await _tap(tester, find.byKey(const Key('delete-analysis')));
        await _tap(tester, find.byKey(const Key('confirm-delete-analysis')));
        expect(
          find.byKey(
            const Key('evolution-measurement-701'),
            skipOffstage: false,
          ),
          findsNothing,
        );
        if (lastMeasurement) {
          expect(
            find.text(
              'Este biomarcador todavía no tiene mediciones confirmadas.',
            ),
            findsOneWidget,
          );
        } else {
          expect(
            find.byKey(
              const Key('evolution-measurement-801'),
              skipOffstage: false,
            ),
            findsOneWidget,
          );
        }
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const Key('medical-history-biomarkers')),
          200,
        );
        await tester.pumpAndSettle();
        if (lastMeasurement) {
          expect(
            find.byKey(const Key('history-biomarker-glucose')),
            findsNothing,
          );
          expect(
            find.text(
              'No hay biomarcadores en los análisis de los filtros elegidos.',
            ),
            findsOneWidget,
          );
        } else {
          final row = tester.widget<MedicalHistoryBiomarkerRow>(
            find.byKey(const Key('history-biomarker-glucose')),
          );
          expect(row.biomarker.count, 1);
          expect(row.biomarker.latest.id, 801);
        }
        await tester.scrollUntilVisible(
          find.byKey(const Key('medical-history-documents')),
          200,
        );
        expect(
          find.byKey(const Key('history-document-bloodAnalysis-7')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('history-document-otherStudy-7')),
          findsOneWidget,
        );
        // Historia is a tab without a back button; this is the system back.
        Navigator.of(tester.element(find.byType(MedicalHistoryScreen))).pop();
        await tester.pumpAndSettle();
        expect(find.text('Estudios'), findsOneWidget);
        expect(find.byKey(const Key('blood-analysis-7')), findsNothing);
        final other = find.byKey(const Key('other-study-7'));
        if (other.evaluate().isEmpty) {
          await tester.scrollUntilVisible(other, 200);
        }
        expect(other, findsOneWidget);
        expect(backend.writes, ['DELETE /api/analyses/7']);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final viaStudies in [false, true]) {
    testWidgets(
      'deleted period disappears from the calendar and period list after ${viaStudies ? 'Estudios and' : 'direct'} history navigation',
      (tester) async {
        final backend = _Backend();
        await _show(
          tester,
          backend,
          page: CiclaShell(
            config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
            apiClient: backend.api,
            firstName: 'Ana',
            profile: const SizedBox(),
            today: DateTime(_month.year, _month.month, 20),
          ),
        );
        if (viaStudies) {
          await _tap(tester, find.byKey(const Key('tab-estudios')));
        }
        await _tap(tester, find.byKey(const Key('tab-historia')));
        await _tap(
          tester,
          find.byKey(const Key('medical-history-menstruation-7')),
        );
        await _tap(tester, find.byTooltip('Eliminar período'));
        await _tap(tester, find.text('Eliminar'));
        expect(
          find.byKey(const Key('medical-history-menstruation-7')),
          findsNothing,
        );
        if (viaStudies) {
          await _tap(tester, find.byKey(const Key('tab-estudios')));
        }
        await _tap(tester, find.byKey(const Key('tab-calendario')));
        await _tap(tester, find.byKey(Key('day-${_date(10)}')));
        expect(find.text('Cansancio'), findsNothing);
        await _tap(tester, find.byKey(const Key('day-period-action')));
        expect(find.text('Editar períodos'), findsOneWidget);
        await _tap(tester, find.byTooltip('Cerrar'));
        await tester.scrollUntilVisible(
          find.byTooltip('Historial de períodos'),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await _tap(tester, find.byTooltip('Historial de períodos'));
        expect(find.byKey(const Key('history-period-7')), findsNothing);
        expect(find.byKey(const Key('history-period-8')), findsOneWidget);
        expect(backend.symptoms.single['id'], 81);
        expect(backend.writes, ['DELETE /api/periods/7']);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

Map<String, dynamic> _analysis(int id) => {
  'id': id,
  'version': 0,
  'status': 'CONFIRMED',
  'extractionStatus': 'COMPLETED',
  'analysisDate': _date(id == 7 ? 14 : 1),
  'document': {
    'id': id,
    'fileName': 'sangre-$id.pdf',
    'contentType': 'application/pdf',
    'sizeBytes': 1024,
  },
  'results': [
    {
      'id': id * 100 + 1,
      'originalName': 'Glucosa',
      'value': '92',
      'valueType': 'NUMERIC',
      'unit': 'mg/dL',
      'referenceRange': {
        'minimum': '70',
        'maximum': '110',
        'originalText': '70 - 110',
      },
      'classification': 'WITHIN_RANGE',
      'classificationReason': 'VALUE_WITHIN_RANGE',
    },
  ],
};

class _Backend {
  late final api = CiclaApiClient(
    config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
    httpClient: MockClient(_respond),
  )..setAccessToken('record-actions-session');
  final periods = <Map<String, dynamic>>[
    {'id': 7, 'patientId': 1, 'startDate': _date(10), 'durationDays': 5},
    {'id': 8, 'patientId': 1, 'startDate': _date(1), 'durationDays': 3},
  ];
  final symptoms = <Map<String, dynamic>>[
    {
      'id': 71,
      'patientId': 1,
      'date': _date(10),
      'symptom': 'Molestia de prueba',
    },
    {'id': 72, 'patientId': 1, 'date': _date(10), 'symptom': 'Cansancio'},
    {'id': 73, 'patientId': 1, 'date': _date(14), 'symptom': 'Dolor de cabeza'},
    {'id': 81, 'patientId': 1, 'date': _date(1), 'symptom': 'Náuseas'},
  ];
  final analyses = [_analysis(7), _analysis(8)];
  final otherStudies = <Map<String, dynamic>>[];
  bool includeEvolution = false;
  final writes = <String>[];
  final failOnce = <String>{};

  List<Map<String, dynamic>> get historyAnalyses => [
    for (final analysis in analyses)
      {
        ...analysis,
        'results': [
          for (final result in analysis['results'] as List)
            {
              ...result as Map<String, dynamic>,
              if (includeEvolution)
                'association': {
                  'status': 'MATCHED',
                  'reason': 'EXACT_MATCH',
                  'biomarkerCode': 'glucose',
                },
            },
        ],
      },
  ];

  Map<String, dynamic> get evolution => {
    'biomarker': {'code': 'glucose', 'displayName': 'Glucosa'},
    'measurements': [
      for (final analysis in historyAnalyses)
        for (final result in analysis['results'] as List)
          {
            ...result as Map<String, dynamic>,
            'resultId': result['id'],
            'analysisId': analysis['id'],
            'analysisDate': analysis['analysisDate'],
            'document': analysis['document'],
            'plot': {
              'eligibility': 'ELIGIBLE',
              'seriesKey': 'glucose|mg/dL',
              'exclusionReason': null,
            },
          },
    ],
    'series': [
      if (analyses.isNotEmpty)
        {
          'key': 'glucose|mg/dL',
          'unit': 'mg/dL',
          'points': [
            for (final analysis in analyses)
              for (final result in analysis['results'] as List)
                {
                  'resultId': result['id'],
                  'analysisDate': analysis['analysisDate'],
                  'numericValue': double.parse(result['value'] as String),
                },
          ],
        },
    ],
  };

  http.Response _json(Object body) => http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  Future<http.Response> _respond(http.Request request) async {
    expectSync(
      request.headers['Authorization'],
      'Bearer record-actions-session',
    );
    final path = request.url.path;
    if (request.method == 'GET') {
      return switch (path) {
        '/api/medical-history' ||
        '/api/medical-history/summary' ||
        '/api/medical-history/studies' => _json(
          medicalHistoryJson(
            currentContraceptive: null,
            periods: periods,
            symptoms: symptoms,
            analyses: historyAnalyses,
            otherStudies: otherStudies,
            requestUri: request.url,
          ),
        ),
        '/api/contraception/current' => http.Response('', 204),
        '/api/periods' => _json(periods),
        '/api/cycles/summary' => _json({'phase': 'NO_DATA'}),
        '/api/symptoms' => _json(
          symptoms
              .where(
                (symptom) =>
                    !request.url.queryParameters.containsKey('date') ||
                    symptom['date'] == request.url.queryParameters['date'],
              )
              .toList(),
        ),
        '/api/analyses' => _json(
          request.url.queryParameters['status'] == 'PENDING_REVIEW'
              ? []
              : historyAnalyses,
        ),
        '/api/analyses/7' => _json(
          analyses.firstWhere((analysis) => analysis['id'] == 7),
        ),
        '/api/other-studies' => _json(otherStudies),
        '/api/biomarkers/glucose/evolution' => _json(
          filterTestEvolutionJson(evolution, request.url),
        ),
        _ => throw StateError('Unexpected GET: $path'),
      };
    }
    expectSync(request.method, anyOf('PUT', 'PATCH', 'DELETE'));
    final operation = '${request.method} $path';
    writes.add(operation);
    if (failOnce.remove(operation)) return http.Response('', 500);
    if (request.method == 'PUT' && path == '/api/periods') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final desired = body['periods'] as List<dynamic>;
      final oldPeriods = [
        for (final period in periods) Map<String, dynamic>.of(period),
      ];
      final unused = [...oldPeriods];
      final replacements = <Map<String, dynamic>>[];
      var nextId = 100;
      for (final value in desired) {
        final range = value as Map<String, dynamic>;
        final start = DateTime.parse(range['startDate'] as String);
        final end = DateTime.parse(range['endDate'] as String);
        final match = unused.cast<Map<String, dynamic>?>().firstWhere((period) {
          if (period == null) return false;
          final saved = PeriodRegistration.fromJson(period);
          return !saved.end.isBefore(start) && !saved.start.isAfter(end);
        }, orElse: () => null);
        if (match != null) unused.remove(match);
        replacements.add({
          'id': match?['id'] ?? nextId++,
          'patientId': 1,
          'startDate': range['startDate'],
          'durationDays': end.difference(start).inDays + 1,
        });
      }
      periods
        ..clear()
        ..addAll(
          replacements..sort(
            (a, b) =>
                (b['startDate'] as String).compareTo(a['startDate'] as String),
          ),
        );
      for (final old in oldPeriods) {
        _removeUncoveredSymptoms(old);
      }
      return _json(periods);
    }
    final id = int.parse(path.split('/').last);
    final records = switch (path.split('/')[2]) {
      'periods' => periods,
      'symptoms' => symptoms,
      'analyses' => analyses,
      _ => throw StateError('Unexpected mutation: $operation'),
    };
    final original = records.singleWhere((record) => record['id'] == id);
    if (request.method == 'DELETE') {
      records.remove(original);
      if (identical(records, periods)) _removeUncoveredSymptoms(original);
      return http.Response('', 204);
    }
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    if (identical(records, symptoms)) {
      expectSync(body.keys, ['symptom']);
      original['symptom'] = body['symptom'];
    } else if (identical(records, periods)) {
      expectSync(body.keys, unorderedEquals(['startDate', 'endDate']));
      final old = Map<String, dynamic>.of(original);
      original['startDate'] = body['startDate'];
      original['durationDays'] =
          DateTime.parse(body['endDate'] as String)
              .difference(DateTime.parse(body['startDate'] as String))
              .inDays +
          1;
      _removeUncoveredSymptoms(old);
    } else {
      expectSync(
        body.keys,
        unorderedEquals(['version', 'analysisDate', 'results']),
      );
      expectSync(body['version'], original['version']);
      original.addAll(body);
      original['version'] = (original['version'] as int) + 1;
    }
    return _json(original);
  }

  void _removeUncoveredSymptoms(Map<String, dynamic> oldPeriod) {
    final oldDates = PeriodRegistration.fromJson(oldPeriod).menstruationDates
        .map(dateKey)
        .toSet();
    final remainingDates = periods
        .expand(
          (period) =>
              PeriodRegistration.fromJson(period).menstruationDates
                  .map(dateKey),
        )
        .toSet();
    symptoms.removeWhere(
      (symptom) =>
          oldDates.contains(symptom['date']) &&
          !remainingDates.contains(symptom['date']),
    );
  }
}
