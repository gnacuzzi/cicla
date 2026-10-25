import 'dart:convert';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/calendar/calendar_dates.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/history/medical_history_screen.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final _month = DateTime(DateTime.now().year, DateTime.now().month - 1);
String _date(int day) => dateKey(DateTime(_month.year, _month.month, day));

Future<void> _show(WidgetTester tester, _Backend backend) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildCiclaTheme(),
      home: MedicalHistoryScreen(apiClient: backend.api),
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

void main() => registerMedicalHistoryRecordActionsTests();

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

      // Edit from the daily summary, keeping the symptom's original date.
      await _tap(tester, find.byKey(const Key('edit-summary-symptom-71')));
      await tester.enterText(
        find.byKey(const Key('edit-symptom-input')),
        'Sin guardar',
      );
      await _tap(tester, find.text('Cancelar'));
      expect(backend.writes, isEmpty);
      await _tap(tester, find.byKey(const Key('edit-summary-symptom-71')));
      await tester.enterText(
        find.byKey(const Key('edit-symptom-input')),
        'Molestia corregida',
      );
      backend.failOnce.add('PATCH /api/symptoms/71');
      await _tap(tester, find.text('Guardar'));
      expect(
        find.text('No pudimos guardar el síntoma. Intentá de nuevo.'),
        findsOneWidget,
      );
      expect(find.text('Molestia corregida'), findsOneWidget);
      await _tap(tester, find.text('Guardar'));
      expect(backend.symptoms.first['date'], _date(10));
      expect(
        find.descendant(
          of: find.byKey(const Key('period-detail-symptom-71')),
          matching: find.text('Molestia corregida'),
        ),
        findsOneWidget,
      );

      // Delete through the existing registration screen for that same day.
      await _tap(tester, find.byKey(Key('add-period-symptom-${_date(10)}')));
      await _tap(tester, find.byKey(const Key('delete-symptom-71')));
      expect(find.textContaining('«Molestia corregida»'), findsOneWidget);
      await _tap(tester, find.text('Cancelar'));
      expect(
        backend.writes.where((write) => write.startsWith('DELETE')),
        isEmpty,
      );
      await _tap(tester, find.byKey(const Key('delete-symptom-71')));
      backend.failOnce.add('DELETE /api/symptoms/71');
      await _tap(tester, find.text('Eliminar'));
      expect(
        find.text('No pudimos eliminar el síntoma. Intentá de nuevo.'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Eliminar'));
      expect(find.byKey(const Key('symptom-71')), findsNothing);
      expect(find.byKey(const Key('symptom-72')), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('period-detail-symptom-71')), findsNothing);
      expect(find.byKey(const Key('period-detail-symptom-72')), findsOneWidget);

      // Shortening a period preserves the shared warning about removed symptoms.
      await _tap(tester, find.byTooltip('Editar período'));
      await _tap(tester, find.byKey(const Key('period-edit-start')));
      await _tap(tester, find.byKey(Key('picker-day-${_date(11)}')));
      await _tap(tester, find.text('Aceptar'));
      final writesBeforeCorrection = backend.writes.length;
      await _tap(tester, find.text('Guardar'));
      expect(find.textContaining('Se eliminarán los síntomas'), findsOneWidget);
      await _tap(tester, find.text('Cancelar').last);
      expect(backend.writes, hasLength(writesBeforeCorrection));
      backend.failOnce.add('PATCH /api/periods/7');
      await _tap(tester, find.text('Guardar'));
      await _tap(tester, find.text('Confirmar'));
      expect(
        find.text('No pudimos guardar el período. Intentá de nuevo.'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Guardar'));
      await _tap(tester, find.text('Confirmar'));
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

      await _tap(tester, find.text('Eliminar período'));
      await _tap(tester, find.text('Cancelar'));
      expect(backend.periods.map((period) => period['id']), [7, 8]);
      await _tap(tester, find.text('Eliminar período'));
      backend.failOnce.add('DELETE /api/periods/7');
      await _tap(tester, find.text('Eliminar'));
      expect(
        find.text('No pudimos eliminar el período. Intentá de nuevo.'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Eliminar'));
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
      expect(find.text('Historia médica'), findsOneWidget);
      expect(backend.analyses.single['id'], 8);
      expect(backend.periods.map((period) => period['id']), [7, 8]);
      expect(tester.takeException(), isNull);
    },
  );
}

Map<String, dynamic> _analysis(int id) => {
  'id': id,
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
  final writes = <String>[];
  final failOnce = <String>{};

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
        '/api/contraception/current' => http.Response('', 204),
        '/api/periods' => _json(periods),
        '/api/symptoms' => _json(symptoms),
        '/api/analyses' => _json(analyses),
        '/api/analyses/7' => _json(
          analyses.firstWhere((analysis) => analysis['id'] == 7),
        ),
        '/api/other-studies' => _json([]),
        _ => throw StateError('Unexpected GET: $path'),
      };
    }
    expectSync(request.method, anyOf('PATCH', 'DELETE'));
    final operation = '${request.method} $path';
    writes.add(operation);
    if (failOnce.remove(operation)) return http.Response('', 500);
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
      expectSync(body.keys, unorderedEquals(['analysisDate', 'results']));
      original.addAll(body);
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
