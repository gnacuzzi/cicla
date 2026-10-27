import 'dart:async';
import 'dart:convert';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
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
  Future<List<CompletedCycle>> getRecentCompletedCycles() async => [];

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

Future<void> _select(WidgetTester tester, String label) async {
  await _tap(tester, find.byKey(const Key('edit-symptom-selection')));
  await tester.scrollUntilVisible(
    find.text(label).hitTestable(),
    100,
    scrollable: find.byType(Scrollable).last,
  );
  await _tap(tester, find.text(label).hitTestable());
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

  testWidgets(
    'editing blocks another same-day symptom but permits its own value',
    (tester) async {
      final api = _Api()
        ..records = [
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
            symptom: 'Dolor de cabeza',
          ),
        ];
      await _show(
        tester,
        SymptomScreen(apiClient: api, date: DateTime(2026, 10, 8)),
      );
      await _tap(tester, find.byKey(const Key('edit-symptom-7')));
      await _select(tester, 'Dolor de cabeza');
      await _tap(tester, find.text('Guardar'));
      expect(
        find.text('Ya registraste este síntoma para ese día.'),
        findsOneWidget,
      );
      expect(api.writes, 0);
      await _select(tester, 'Cansancio');
      await _tap(tester, find.text('Guardar'));
      expect(api.writes, 1);
      expect(find.text('Editar síntoma'), findsNothing);
      expect(api.records.first.symptom, 'Cansancio');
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
    'editor validates custom text, retries and updates the list and usage order',
    (tester) async {
      final api = _Api();
      await _show(
        tester,
        SymptomScreen(apiClient: api, date: DateTime(2026, 10, 8)),
      );
      await _tap(tester, find.byKey(const Key('edit-symptom-7')));
      expect(find.text('Fecha · 8 de octubre de 2026'), findsOneWidget);
      expect(find.byKey(const Key('period-edit-start')), findsNothing);
      await _select(tester, 'Otro');
      await tester.enterText(find.byKey(const Key('edit-symptom-input')), '  ');
      await _tap(tester, find.text('Guardar'));
      expect(api.writes, 0);
      expect(
        find.text('Escribí el síntoma que querés registrar.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('edit-symptom-input')),
        '  Migraña  ',
      );
      api.fail = true;
      await _tap(tester, find.text('Guardar'));
      expect(
        find.text('No pudimos guardar el síntoma. Intentá de nuevo.'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('edit-symptom-input')))
            .controller!
            .text,
        '  Migraña  ',
      );
      api.fail = false;
      api.pending = Completer<void>();
      await _tap(tester, find.text('Guardar'));
      expect(api.writes, 2);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Guardando…'),
            )
            .onPressed,
        isNull,
      );
      api.pending!.complete();
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('symptom-7')),
          matching: find.text('Migraña'),
        ),
        findsOneWidget,
      );
      expect(api.records.first.date, '2026-10-08');
      final choices = tester
          .widget<DropdownButton<String>>(
            find.descendant(
              of: find.byKey(const Key('symptom-selection')),
              matching: find.byWidgetPredicate(
                (w) => w is DropdownButton<String>,
              ),
            ),
          )
          .items!;
      expect(choices.first.value, 'Migraña');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'custom symptom is prefilled and cancelling edit or delete changes nothing',
    (tester) async {
      final api = _Api()
        ..records = [
          const SymptomRegistration(
            id: 7,
            patientId: 1,
            date: '2026-10-08',
            symptom: 'Migraña',
          ),
        ];
      await _show(
        tester,
        SymptomScreen(apiClient: api, date: DateTime(2026, 10, 8)),
      );
      await _tap(tester, find.byKey(const Key('edit-symptom-7')));
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('edit-symptom-input')))
            .controller!
            .text,
        'Migraña',
      );
      await tester.enterText(
        find.byKey(const Key('edit-symptom-input')),
        'Dolor',
      );
      await _tap(tester, find.text('Cancelar'));
      await _tap(tester, find.byKey(const Key('delete-symptom-7')));
      expect(find.text('¿Eliminar síntoma?'), findsOneWidget);
      final cancel = find.widgetWithText(OutlinedButton, 'Cancelar');
      final confirm = find.widgetWithText(FilledButton, 'Eliminar');
      expect(
        tester.getCenter(cancel).dy,
        closeTo(tester.getCenter(confirm).dy, 0.1),
      );
      await _tap(tester, cancel);
      expect(api.writes, 0);
      expect(api.records.single.symptom, 'Migraña');
    },
  );

  testWidgets(
    'delete retries, blocks duplicate submissions and preserves duplicate records',
    (tester) async {
      final api = _Api()..fail = true;
      await _show(
        tester,
        SymptomScreen(apiClient: api, date: DateTime(2026, 10, 8)),
      );
      await _tap(tester, find.byKey(const Key('delete-symptom-7')));
      await _tap(tester, find.text('Eliminar'));
      expect(
        find.text('No pudimos eliminar el síntoma. Intentá de nuevo.'),
        findsOneWidget,
      );
      api.fail = false;
      api.pending = Completer<void>();
      await _tap(tester, find.text('Eliminar'));
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Eliminando…'),
            )
            .onPressed,
        isNull,
      );
      expect(api.writes, 2);
      api.pending!.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('symptom-7')), findsNothing);
      expect(find.byKey(const Key('symptom-8')), findsOneWidget);
      api.pending = null;
      await _tap(tester, find.byKey(const Key('delete-symptom-8')));
      await _tap(tester, find.text('Eliminar'));
      expect(
        find.text('Todavía no registraste síntomas en esta fecha.'),
        findsOneWidget,
      );
      expect(api.records.single.id, 9);
    },
  );

  testWidgets(
    'calendar day edits and deletes symptoms while keeping the period',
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
      await _tap(tester, find.byKey(const Key('day-2026-10-08')));
      api.failHistory = true;
      await _tap(tester, find.byKey(const Key('edit-symptom-7')));
      expect(
        find.text('No pudimos abrir la edición. Intentá de nuevo.'),
        findsOneWidget,
      );
      api.failHistory = false;
      await _tap(tester, find.byKey(const Key('edit-symptom-7')));
      await _select(tester, 'Hinchazón');
      await _tap(tester, find.text('Guardar'));
      expect(
        find.descendant(
          of: find.byKey(const Key('day-symptom-7')),
          matching: find.text('Hinchazón'),
        ),
        findsOneWidget,
      );
      for (final id in [7, 8]) {
        await _tap(tester, find.byKey(Key('delete-symptom-$id')));
        await _tap(tester, find.text('Eliminar'));
      }
      expect(find.byKey(const Key('day-symptom-7')), findsNothing);
      expect(find.byKey(const Key('day-symptom-8')), findsNothing);
      expect(find.text('Período · día 1'), findsOneWidget);
      expect(await api.getPeriods(), [period]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'period detail refreshes symptoms after changing them in symptom registration',
    (tester) async {
      final api = _Api();
      await _show(tester, PeriodDetailScreen(apiClient: api, period: period));
      await tester.scrollUntilVisible(
        find.byKey(const Key('add-period-symptom-2026-10-08')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-period-symptom-2026-10-08')));
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const Key('edit-symptom-7')));
      await _select(tester, 'Náuseas');
      await _tap(tester, find.text('Guardar'));
      await _tap(tester, find.byKey(const Key('delete-symptom-8')));
      await _tap(tester, find.text('Eliminar'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('period-detail-symptom-7')),
          matching: find.text('Náuseas'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('period-detail-symptom-8')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'summary pencil edits in place and preserves date and horizontal position',
    (tester) async {
      final api = _Api();
      api.records[0] = const SymptomRegistration(
        id: 7,
        patientId: 1,
        date: '2026-10-10',
        symptom: 'Cansancio',
      );
      await _show(tester, PeriodDetailScreen(apiClient: api, period: period));
      await tester.ensureVisible(find.byKey(const Key('period-day-scroll')));
      await tester.drag(
        find.byKey(const Key('period-day-scroll')),
        const Offset(-660, 0),
      );
      await tester.pumpAndSettle();
      final day = find.byKey(const Key('period-detail-day-2026-10-10'));
      final before = tester.getTopLeft(day).dx;
      await tester.tap(find.byKey(const Key('edit-summary-symptom-7')));
      await tester.pumpAndSettle();
      expect(find.text('Fecha · 10 de octubre de 2026'), findsOneWidget);
      await _select(tester, 'Náuseas');
      await _tap(tester, find.text('Guardar'));
      expect(
        find.descendant(of: day, matching: find.text('Náuseas')),
        findsOneWidget,
      );
      expect(api.records.first.date, '2026-10-10');
      expect(api.writes, 1);
      expect(tester.getTopLeft(day).dx, closeTo(before, 0.1));
      expect(tester.takeException(), isNull);
    },
  );
}
