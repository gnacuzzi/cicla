import 'dart:async';
import 'dart:convert';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/calendar/calendar_dates.dart';
import 'package:cicla_mobile/src/calendar/cycle_calendar_screen.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/history/period_detail_screen.dart';
import 'package:cicla_mobile/src/symptoms/symptom_screen.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const config = AppConfig(apiBaseUrl: 'http://localhost:8080');
const period = PeriodRegistration(id: 3, patientId: 1, startDate: '2026-10-08');

class _Api extends CiclaApiClient {
  _Api() : super(config: config);
  List<SymptomRegistration> records = [
    const SymptomRegistration(
      id: 7,
      patientId: 1,
      date: '2026-10-08',
      symptom: 'Cansancio',
    ),
    const SymptomRegistration(
      id: 8,
      patientId: 1,
      date: '2026-10-08',
      symptom: 'Cansancio',
    ),
    const SymptomRegistration(
      id: 9,
      patientId: 1,
      date: '2026-09-01',
      symptom: 'Migraña',
    ),
  ];
  bool fail = false;
  bool failHistory = false;
  int writes = 0;
  Completer<void>? pending;

  @override
  Future<CycleSummary> getCycleSummary() async =>
      const CycleSummary(phase: 'NO_DATA');

  @override
  Future<List<PeriodRegistration>> getPeriods() async => [period];
  @override
  Future<List<SymptomRegistration>> getSymptoms([DateTime? date]) async {
    if (date == null && failHistory) {
      throw const CiclaApiException('Unavailable');
    }
    return records
        .where((r) => date == null || DateTime.parse(r.date) == date)
        .toList();
  }

  @override
  Future<SymptomRegistration> updateSymptom(int id, String symptom) async {
    writes++;
    if (pending != null) await pending!.future;
    if (fail) throw const CiclaApiException('Unavailable');
    final original = records.firstWhere((record) => record.id == id);
    final updated = SymptomRegistration(
      id: id,
      patientId: original.patientId,
      date: original.date,
      symptom: symptom.trim(),
    );
    records = [
      for (final record in records)
        if (record.id == id) updated else record,
    ];
    return updated;
  }

  @override
  Future<SymptomRegistration> createSymptom(
    DateTime date,
    String symptom,
  ) async {
    writes++;
    if (fail) throw const CiclaApiException('Unavailable');
    final saved = SymptomRegistration(
      id: 100 + writes,
      patientId: 1,
      date: dateKey(date),
      symptom: symptom,
    );
    records = [...records, saved];
    return saved;
  }

  @override
  Future<void> deleteSymptom(int id) async {
    writes++;
    if (pending != null) await pending!.future;
    if (fail) throw const CiclaApiException('Unavailable');
    records.removeWhere((record) => record.id == id);
  }
}

Future<void> _show(WidgetTester tester, Widget page) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(theme: buildCiclaTheme(), home: page));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  test(
    'duplicate responses from create and edit preserve the session',
    () async {
      final api = CiclaApiClient(
        config: config,
        httpClient: MockClient((request) async {
          expect(request.headers['Authorization'], 'Bearer same-token');
          return request.method == 'GET'
              ? http.Response('[]', 200)
              : http.Response('{"code":"DUPLICATE_SYMPTOM"}', 409);
        }),
      )..setAccessToken('same-token');
      var expirations = 0;
      api.onSessionExpired = () => expirations++;
      await expectLater(
        api.createSymptom(DateTime(2026, 10, 8), 'Dolor'),
        throwsA(isA<DuplicateSymptomException>()),
      );
      await expectLater(
        api.updateSymptom(7, 'Dolor'),
        throwsA(isA<DuplicateSymptomException>()),
      );
      expect(await api.getSymptoms(), isEmpty);
      expect(expirations, 0);
    },
  );

  test(
    'API sends only normalized text, deletes by ID and keeps the same session',
    () async {
      final methods = <String>[];
      final api = CiclaApiClient(
        config: config,
        httpClient: MockClient((request) async {
          expect(request.headers['Authorization'], 'Bearer same-token');
          methods.add(request.method);
          if (request.method == 'GET') return http.Response('[]', 200);
          expect(request.url.path, '/api/symptoms/7');
          if (request.method == 'DELETE') return http.Response('', 204);
          expect(jsonDecode(request.body), {'symptom': 'Náuseas'});
          return http.Response(
            jsonEncode({
              'id': 7,
              'patientId': 1,
              'date': '2026-10-08',
              'symptom': 'Náuseas',
            }),
            200,
          );
        }),
      )..setAccessToken('same-token');
      var expirations = 0;
      api.onSessionExpired = () => expirations++;
      final updated = await api.updateSymptom(7, '  Náuseas  ');
      expect(updated.date, '2026-10-08');
      expect(updated.id, 7);
      await api.deleteSymptom(7);
      expect(await api.getSymptoms(), isEmpty);
      expect(expirations, 0);
      expect(methods, ['PATCH', 'DELETE', 'GET']);
    },
  );

  test(
    'operation errors preserve the session and real 401 responses expire it',
    () async {
      for (final status in [400, 404, 500, 401]) {
        for (final editing in [true, false]) {
          final api = CiclaApiClient(
            config: config,
            httpClient: MockClient((_) async => http.Response('', status)),
          )..setAccessToken('token');
          var expirations = 0;
          api.onSessionExpired = () => expirations++;
          await expectLater(
            editing ? api.updateSymptom(7, 'Dolor') : api.deleteSymptom(7),
            throwsA(isA<CiclaApiException>()),
          );
          expect(expirations, status == 401 ? 1 : 0);
        }
      }
    },
  );

  testWidgets(
    'calendar day pills open the symptom screen and unticking removes them',
    (tester) async {
      final api = _Api();
      await _show(
        tester,
        CycleCalendarScreen(
          config: config,
          apiClient: api,
          today: DateTime(2026, 10, 8),
        ),
      );
      // Actions come first, then the day's symptoms as pills.
      expect(
        tester.getTopLeft(find.text('Administrar síntomas')).dy,
        lessThan(tester.getTopLeft(find.byKey(const Key('day-symptom-7'))).dy),
      );
      expect(find.byTooltip('Editar síntoma'), findsNothing);
      await _tap(tester, find.byKey(const Key('day-symptom-7')));
      expect(find.byType(SymptomScreen), findsOneWidget);
      expect(find.text('Jueves 8 de octubre'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('symptom-option-Cansancio')));
      await _tap(tester, find.byKey(const Key('save-symptoms')));
      // Both duplicate records of the unticked symptom are removed.
      expect(api.records.map((record) => record.id), [9]);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('day-symptom-7')), findsNothing);
      expect(
        find.text('Todavía no registraste síntomas este día.'),
        findsOneWidget,
      );
      expect(find.text('Período · día 1'), findsOneWidget);
      expect(await api.getPeriods(), [period]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'period detail stacks its days and refreshes after managing symptoms',
    (tester) async {
      final api = _Api();
      await _show(tester, PeriodDetailScreen(period: period, apiClient: api));
      expect(
        tester
            .getTopLeft(find.byKey(const Key('period-detail-day-2026-10-09')))
            .dy,
        greaterThan(
          tester
              .getTopLeft(find.byKey(const Key('period-detail-day-2026-10-08')))
              .dy,
        ),
      );
      expect(find.byKey(const Key('period-detail-symptom-7')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('add-period-symptom-2026-10-09')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-period-symptom-2026-10-09')));
      await tester.pumpAndSettle();
      expect(find.text('Viernes 9 de octubre'), findsOneWidget);
      await _tap(tester, find.byKey(const Key('symptom-option-Náuseas')));
      await _tap(tester, find.byKey(const Key('save-symptoms')));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('period-detail-day-2026-10-09')),
          matching: find.text('Náuseas'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
