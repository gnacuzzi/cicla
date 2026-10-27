import 'dart:async';
import 'dart:convert';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/calendar/cycle_calendar_screen.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/history/period_history_screen.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _config = AppConfig(apiBaseUrl: 'http://localhost:8080');

class _Api extends CiclaApiClient {
  _Api() : super(config: _config);
  PeriodRegistration period = const PeriodRegistration(
    id: 7,
    patientId: 1,
    startDate: '2026-10-08',
    durationDays: 5,
  );
  bool deleted = false;
  bool fail = false;
  int writes = 0;
  Completer<void>? pending;

  @override
  Future<List<CompletedCycle>> getRecentCompletedCycles() async => [];

  @override
  Future<List<PeriodRegistration>> getPeriods() async =>
      deleted ? [] : [period];
  @override
  Future<List<SymptomRegistration>> getSymptoms([DateTime? date]) async => [];
  @override
  Future<PeriodRegistration> updatePeriodDates(
    int id, {
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final start = startDate;
    writes++;
    if (pending != null) await pending!.future;
    if (fail) throw const CiclaApiException('Unavailable');
    period = PeriodRegistration(
      id: id,
      patientId: 1,
      startDate:
          '${start.year}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}',
      durationDays: endDate.difference(start).inDays + 1,
    );
    return period;
  }

  @override
  Future<void> deletePeriod(int id) async {
    writes++;
    if (pending != null) await pending!.future;
    if (fail) throw const CiclaApiException('Unavailable');
    deleted = true;
  }
}

Future<void> _show(WidgetTester tester, Widget widget) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(theme: buildCiclaTheme(), home: widget));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Color? _dayColor(WidgetTester tester, String date) => tester
    .widget<Material>(
      find
          .ancestor(
            of: find.byKey(Key('picker-day-$date')),
            matching: find.byType(Material),
          )
          .first,
    )
    .color;

void main() {
  test(
    'start correction and deletion use authenticated period endpoints',
    () async {
      final requests = <http.Request>[];
      final api = CiclaApiClient(
        config: _config,
        httpClient: MockClient((request) async {
          requests.add(request);
          expect(request.url.path, '/api/periods/7');
          expect(request.headers['Authorization'], 'Bearer token');
          if (request.method == 'DELETE') return http.Response('', 204);
          expect(jsonDecode(request.body), {
            'startDate': '2026-10-09',
            'endDate': '2026-10-12',
          });
          return http.Response(
            jsonEncode({
              'id': 7,
              'patientId': 1,
              'startDate': '2026-10-09',
              'durationDays': 4,
            }),
            200,
          );
        }),
      )..setAccessToken('token');
      final updated = await api.updatePeriodDates(
        7,
        startDate: DateTime(2026, 10, 9),
        endDate: DateTime(2026, 10, 12),
      );
      expect(updated.durationDays, 4);
      await api.deletePeriod(7);
      expect(requests.map((r) => r.method), ['PATCH', 'DELETE']);
    },
  );

  test('start correction and deletion surface API failures', () async {
    final api = CiclaApiClient(
      config: _config,
      httpClient: MockClient((_) async => http.Response('', 404)),
    )..setAccessToken('token');
    await expectLater(
      api.updatePeriodDates(
        7,
        startDate: DateTime(2026, 10, 9),
        endDate: DateTime(2026, 10, 12),
      ),
      throwsA(isA<CiclaApiException>()),
    );
    await expectLater(api.deletePeriod(7), throwsA(isA<CiclaApiException>()));
  });

  test(
    'deleting a period preserves the session on success and operation errors',
    () async {
      for (final status in [204, 404, 405, 500]) {
        var expirations = 0;
        final api = CiclaApiClient(
          config: _config,
          httpClient: MockClient((request) async {
            expect(request.headers['Authorization'], 'Bearer same-session');
            if (request.method == 'DELETE') return http.Response('', status);
            expect(request.method, 'GET');
            return http.Response('[]', 200);
          }),
        )..setAccessToken('same-session');
        api.onSessionExpired = () => expirations++;
        if (status == 204) {
          await api.deletePeriod(7);
        } else {
          await expectLater(
            api.deletePeriod(7),
            throwsA(isA<CiclaApiException>()),
          );
        }
        expect(await api.getPeriods(), isEmpty);
        expect(expirations, 0);
      }
    },
  );

  testWidgets(
    'start correction can cancel symptom removal, retry and refresh history',
    (tester) async {
      final api = _Api();
      await _show(tester, PeriodHistoryScreen(apiClient: api));
      await _tap(tester, find.byKey(const Key('history-period-7')));
      await _tap(tester, find.byTooltip('Editar período'));
      await _tap(tester, find.byKey(const Key('period-edit-start')));
      await _tap(tester, find.byKey(const Key('picker-day-2026-10-10')));
      await _tap(tester, find.text('Aceptar'));
      await _tap(tester, find.text('Guardar'));
      expect(find.textContaining('Se eliminarán los síntomas'), findsOneWidget);
      await _tap(tester, find.text('Cancelar').last);
      expect(api.writes, 0);
      api.fail = true;
      await _tap(tester, find.text('Guardar'));
      await _tap(tester, find.text('Confirmar'));
      expect(
        find.text('No pudimos guardar el período. Intentá de nuevo.'),
        findsOneWidget,
      );
      api.fail = false;
      await _tap(tester, find.text('Guardar'));
      await _tap(tester, find.text('Confirmar'));
      expect(api.period.startDate, '2026-10-10');
      expect(api.period.durationDays, 3);
      expect(
        find.byKey(const Key('period-detail-day-2026-10-08')),
        findsNothing,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      // The history row shows the new duration (the average card does too).
      expect(
        find.descendant(
          of: find.byWidgetPredicate(
            (widget) => widget.key.toString().contains('history-period-'),
          ),
          matching: find.text('3 días'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'deletion cancels, retries failures and refreshes empty history',
    (tester) async {
      final api = _Api();
      await _show(tester, PeriodHistoryScreen(apiClient: api));
      await _tap(tester, find.byKey(const Key('history-period-7')));
      await _tap(tester, find.text('Eliminar período'));
      await _tap(tester, find.text('Cancelar'));
      expect(api.writes, 0);
      await _tap(tester, find.text('Eliminar período'));
      api.fail = true;
      await _tap(tester, find.text('Eliminar'));
      expect(
        find.text('No pudimos eliminar el período. Intentá de nuevo.'),
        findsOneWidget,
      );
      api.fail = false;
      api.pending = Completer<void>();
      await _tap(tester, find.text('Eliminar'));
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Eliminando…'),
      );
      expect(button.onPressed, isNull);
      expect(api.writes, 2);
      api.pending!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Todavía no registraste períodos.'), findsOneWidget);
    },
  );

  testWidgets('calendar start correction and deletion refresh day markers', (
    tester,
  ) async {
    final api = _Api();
    await _show(
      tester,
      CycleCalendarScreen(
        config: _config,
        apiClient: api,
        today: DateTime(2026, 10, 8),
      ),
    );
    await _tap(tester, find.byKey(const Key('day-2026-10-08')));
    await _tap(tester, find.byKey(const Key('day-period-action')));
    await _tap(tester, find.byTooltip('Editar período'));
    await _tap(tester, find.byKey(const Key('period-edit-start')));
    await _tap(tester, find.byKey(const Key('picker-day-2026-10-10')));
    await _tap(tester, find.text('Aceptar'));
    await _tap(tester, find.text('Guardar'));
    await _tap(tester, find.text('Confirmar'));
    final semantics = tester.ensureSemantics();
    expect(
      tester.getSemantics(find.byKey(const Key('day-2026-10-08'))).label,
      isNot(contains('período registrado')),
    );
    await _tap(tester, find.byKey(const Key('day-2026-10-10')));
    await _tap(tester, find.byKey(const Key('day-period-action')));
    await _tap(tester, find.text('Eliminar período'));
    await _tap(tester, find.text('Eliminar'));
    expect(api.deleted, isTrue);
    expect(
      tester.getSemantics(find.byKey(const Key('day-2026-10-10'))).label,
      isNot(contains('período registrado')),
    );
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
  testWidgets(
    'duration is calculated and calendars preview the range and selected endpoint',
    (tester) async {
      final api = _Api();
      await _show(tester, PeriodHistoryScreen(apiClient: api));
      await _tap(tester, find.byKey(const Key('history-period-7')));
      expect(
        tester
            .getCenter(find.widgetWithText(TextButton, 'Eliminar período'))
            .dx,
        closeTo(195, 0.1),
      );
      expect(find.text('Modificar inicio'), findsNothing);
      await _tap(tester, find.byTooltip('Editar período'));
      expect(find.byType(TextFormField), findsNothing);
      await _tap(tester, find.byKey(const Key('period-edit-start')));
      expect(_dayColor(tester, '2026-10-08'), CiclaColors.primary);
      expect(_dayColor(tester, '2026-10-10'), CiclaColors.softRose);
      expect(_dayColor(tester, '2026-10-12'), CiclaColors.softRose);
      await _tap(tester, find.byKey(const Key('picker-day-2026-10-09')));
      expect(_dayColor(tester, '2026-10-08'), CiclaColors.background);
      expect(_dayColor(tester, '2026-10-09'), CiclaColors.primary);
      await _tap(tester, find.text('Aceptar'));
      final duration = find.byKey(const Key('period-duration'));
      expect(tester.widget<Text>(duration).data, 'Duración: 4 días');
      await _tap(tester, find.byKey(const Key('period-edit-end')));
      expect(_dayColor(tester, '2026-10-09'), CiclaColors.softRose);
      expect(_dayColor(tester, '2026-10-12'), CiclaColors.primary);
      await _tap(tester, find.byKey(const Key('picker-day-2026-10-14')));
      expect(_dayColor(tester, '2026-10-12'), CiclaColors.softRose);
      expect(_dayColor(tester, '2026-10-14'), CiclaColors.primary);
      expect(_dayColor(tester, '2026-10-15'), CiclaColors.background);
      await _tap(tester, find.text('Aceptar'));
      expect(tester.widget<Text>(duration).data, 'Duración: 6 días');
      expect(api.writes, 0);
      api.pending = Completer<void>();
      await _tap(tester, find.text('Guardar'));
      await _tap(tester, find.text('Confirmar'));
      expect(api.writes, 1);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Guardando…'),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('period-edit-start')))
            .onPressed,
        isNull,
      );
      api.pending!.complete();
      await tester.pumpAndSettle();
      expect(api.period.startDate, '2026-10-09');
      expect(api.period.durationDays, 6);
      expect(api.period.end, DateTime(2026, 10, 14));
      expect(tester.takeException(), isNull);
    },
  );
}
