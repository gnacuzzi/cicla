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
      await _tap(tester, find.byKey(const Key('period-start-later')));
      await _tap(tester, find.byKey(const Key('period-start-later')));
      await _tap(tester, find.byKey(const Key('period-save-changes')));
      expect(find.textContaining('Se eliminarán los síntomas'), findsOneWidget);
      await _tap(tester, find.text('Cancelar').last);
      expect(api.writes, 0);
      api.fail = true;
      await _tap(tester, find.byKey(const Key('period-save-changes')));
      await _tap(tester, find.text('Confirmar'));
      expect(
        find.text('No pudimos guardar el período. Intentá de nuevo.'),
        findsOneWidget,
      );
      api.fail = false;
      await _tap(tester, find.byKey(const Key('period-save-changes')));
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
      await _tap(tester, find.byTooltip('Eliminar período'));
      await _tap(tester, find.text('Cancelar'));
      expect(api.writes, 0);
      await _tap(tester, find.byTooltip('Eliminar período'));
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
    await _tap(tester, find.byKey(const Key('period-start-later')));
    await _tap(tester, find.byKey(const Key('period-start-later')));
    await _tap(tester, find.byKey(const Key('period-save-changes')));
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
  testWidgets('start and duration are adjusted in place and saved once', (
    tester,
  ) async {
    final api = _Api();
    await _show(tester, PeriodHistoryScreen(apiClient: api));
    await _tap(tester, find.byKey(const Key('history-period-7')));
    // The card is a summary; edit and delete live in the header.
    expect(find.text('8 – 12 de octubre de 2026'), findsOneWidget);
    expect(find.byKey(const Key('period-start-later')), findsNothing);
    expect(find.byTooltip('Eliminar período'), findsOneWidget);
    expect(find.byKey(const Key('period-save-changes')), findsNothing);
    final duration = find.byKey(const Key('period-duration'));
    expect(tester.widget<Text>(duration).data, 'Duración: 5 días');

    // Editing shows the -/+ in the card, with no dialog.
    await _tap(tester, find.byTooltip('Editar período'));
    expect(find.byType(Dialog), findsNothing);
    expect(find.byTooltip('Eliminar período'), findsNothing);
    expect(
      tester
          .widget<ButtonStyleButton>(
            find.byKey(const Key('period-save-changes')),
          )
          .onPressed,
      isNull,
    );

    await _tap(tester, find.byKey(const Key('period-start-later')));
    expect(find.text('9 de octubre de 2026'), findsOneWidget);
    expect(tester.widget<Text>(duration).data, 'Duración: 4 días');
    await _tap(tester, find.byKey(const Key('period-duration-more')));
    await _tap(tester, find.byKey(const Key('period-duration-more')));
    expect(tester.widget<Text>(duration).data, 'Duración: 6 días');
    expect(
      find.text('Hasta el 14 de octubre de 2026, inclusive.'),
      findsOneWidget,
    );
    expect(api.writes, 0);

    api.pending = Completer<void>();
    await _tap(tester, find.byKey(const Key('period-save-changes')));
    await _tap(tester, find.text('Confirmar'));
    expect(api.writes, 1);
    expect(find.text('Guardando…'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.descendant(
              of: find.byKey(const Key('period-start-earlier')),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNull,
    );
    api.pending!.complete();
    await tester.pumpAndSettle();
    expect(api.period.startDate, '2026-10-09');
    expect(api.period.durationDays, 6);
    expect(api.period.end, DateTime(2026, 10, 14));
    expect(find.byKey(const Key('period-save-changes')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('editing keeps every control in place', (tester) async {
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
    final more = find.byKey(const Key('period-duration-more'));
    final stepper = tester.getTopLeft(more);
    final primary = tester.getTopLeft(
      find.widgetWithText(FilledButton, 'Listo'),
    );
    final secondary = tester.getTopLeft(find.text('Eliminar período'));
    await tester.tap(more);
    await tester.pumpAndSettle();
    // The bottom button becomes "Guardar cambios" and "Eliminar" becomes
    // "Descartar cambios", each in the same place.
    expect(tester.getTopLeft(more), stepper);
    expect(find.text('Listo'), findsNothing);
    expect(
      tester.getTopLeft(find.byKey(const Key('period-save-changes'))),
      primary,
    );
    expect(tester.getTopLeft(find.text('Descartar cambios')).dy, secondary.dy);
    await _tap(tester, find.byKey(const Key('period-discard-changes')));
    expect(find.text('Listo'), findsOneWidget);
    expect(api.writes, 0);

    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    await _show(tester, PeriodHistoryScreen(apiClient: api));
    await _tap(tester, find.byKey(const Key('history-period-7')));
    await _tap(tester, find.byTooltip('Editar período'));
    final detailStepper = tester.getTopLeft(more);
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(more), detailStepper);
    expect(find.byKey(const Key('period-save-changes')), findsOneWidget);
  });
}
