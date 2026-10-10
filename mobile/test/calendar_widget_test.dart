import 'dart:async';

import 'package:cicla_mobile/main.dart';
import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/calendar/cycle_calendar_screen.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const config = AppConfig(apiBaseUrl: 'http://localhost:8080');

Future<void> showCalendar(
  WidgetTester tester,
  CiclaApiClient api, {
  DateTime? today,
  double textScale = 1,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildCiclaTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: CycleCalendarScreen(
        config: config,
        apiClient: api,
        today: today ?? DateTime(2026, 10, 8),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tapDay(WidgetTester tester, String date) async {
  final day = find.byKey(Key('day-$date'));
  await Scrollable.ensureVisible(tester.element(day));
  await tester.pumpAndSettle();
  await tester.tap(day);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('opens symptom registration using the selected calendar date', (
    tester,
  ) async {
    final api = _CalendarApi();
    await showCalendar(tester, api);
    await tapDay(tester, '2026-09-30');
    await tester.tap(find.text('Ahora no'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Registrar síntoma'));
    await tester.tap(find.text('Registrar síntoma'));
    await tester.pumpAndSettle();
    expect(find.text('30 de septiembre de 2026'), findsOneWidget);
    expect(find.text('Guardar síntoma'), findsOneWidget);
    expect(api.savedDates, isEmpty);
  });

  testWidgets('opens complete history from calendar and reloads on return', (
    tester,
  ) async {
    final api = _CalendarApi(
      periods: [
        const PeriodRegistration(id: 1, patientId: 1, startDate: '2026-09-28'),
      ],
    );
    await showCalendar(tester, api);
    await tester.tap(find.byTooltip('Historial de períodos'));
    await tester.pumpAndSettle();
    expect(find.text('1 período registrado'), findsOneWidget);
    expect(find.text('2 de octubre de 2026'), findsOneWidget);
    api.periods = [
      const PeriodRegistration(id: 2, patientId: 1, startDate: '2026-10-07'),
    ];
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tapDay(tester, '2026-10-09');
    expect(find.text('Período'), findsOneWidget);
    expect(api.savedDates, isEmpty);
  });

  testWidgets('loads all five assigned days across a year boundary', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final api = _CalendarApi(
      periods: [
        const PeriodRegistration(
          id: 1,
          patientId: 1,
          startDate: '2026-12-30',
          durationDays: 5,
        ),
      ],
    );
    await showCalendar(tester, api, today: DateTime(2027, 1, 1));
    for (final date in [
      '2026-12-30',
      '2026-12-31',
      '2027-01-01',
      '2027-01-02',
      '2027-01-03',
    ]) {
      expect(
        tester.getSemantics(find.byKey(Key('day-$date'))).label,
        contains('período registrado'),
      );
    }
    expect(
      tester.getSemantics(find.byKey(const Key('day-2027-01-04'))).label,
      isNot(contains('período registrado')),
    );
    semantics.dispose();
    await tapDay(tester, '2027-01-02');
    expect(find.text('Duración: 5 días'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('registration-date'))).data,
      '30 de diciembre de 2026',
    );
    expect(
      find.text('Hasta el 3 de enero de 2027, inclusive.'),
      findsOneWidget,
    );
    expect(find.text('Confirmar inicio'), findsNothing);
    expect(api.savedDates, isEmpty);
  });

  testWidgets(
    'one confirmation marks five days without separate daily requests',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final api = _CalendarApi();
      await showCalendar(tester, api);
      await tapDay(tester, '2026-10-07');
      expect(find.text('Duración asignada: 5 días'), findsOneWidget);
      await tester.tap(find.text('Confirmar inicio'));
      await tester.pumpAndSettle();
      expect(api.saveCalls, 1);
      for (var day = 7; day <= 11; day++) {
        final key = Key('day-2026-10-${day.toString().padLeft(2, '0')}');
        expect(
          tester.getSemantics(find.byKey(key)).label,
          contains('período registrado'),
        );
      }
      expect(
        tester.getSemantics(find.byKey(const Key('day-2026-10-12'))).label,
        isNot(contains('período registrado')),
      );
      semantics.dispose();
      await tapDay(tester, '2026-10-09');
      expect(find.text('Confirmar inicio'), findsNothing);
      expect(api.saveCalls, 1);
    },
  );

  testWidgets(
    'opens the calendar as the app home without development diagnostics',
    (tester) async {
      await tester.pumpWidget(
        CiclaApp(config: config, apiClient: _CalendarApi()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Conocé tu ciclo.'), findsOneWidget);
      expect(find.byTooltip('Diagnóstico de desarrollo'), findsNothing);
      expect(find.byTooltip('Historial de períodos'), findsOneWidget);
    },
  );

  testWidgets('crosses year boundaries, swipes months, and returns to today', (
    tester,
  ) async {
    await showCalendar(tester, _CalendarApi(), today: DateTime(2027, 1, 8));
    await tester.tap(find.byKey(const Key('previous-month')));
    await tester.pumpAndSettle();
    expect(find.text('Diciembre'), findsOneWidget);
    expect(find.text('2026'), findsOneWidget);
    await tester.drag(
      find.byKey(const Key('calendar-grid')),
      const Offset(-180, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('Enero'), findsOneWidget);
    await tester.drag(
      find.byKey(const Key('calendar-grid')),
      const Offset(180, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('Diciembre'), findsOneWidget);
    await tester.tap(find.text('Ir a hoy'));
    await tester.pumpAndSettle();
    expect(find.text('Enero'), findsOneWidget);
    expect(find.text('2027'), findsOneWidget);
  });

  testWidgets('renders leap day and saves the actual tapped date', (
    tester,
  ) async {
    final api = _CalendarApi();
    await showCalendar(tester, api, today: DateTime(2024, 2, 10));
    await tapDay(tester, '2024-02-29');
    expect(find.text('29 de febrero de 2024'), findsOneWidget);
    await tester.tap(find.text('Confirmar inicio'));
    await tester.pumpAndSettle();
    expect(api.savedDates, [DateTime(2024, 2, 29)]);
    await tapDay(tester, '2024-02-29');
    expect(find.text('Período'), findsOneWidget);
    expect(find.text('Confirmar inicio'), findsNothing);
  });

  testWidgets('selects adjacent-month days using their actual month', (
    tester,
  ) async {
    final api = _CalendarApi();
    await showCalendar(tester, api);
    await tapDay(tester, '2026-09-30');
    expect(find.text('30 de septiembre de 2026'), findsOneWidget);
    await tester.tap(find.text('Confirmar inicio'));
    await tester.pumpAndSettle();
    expect(api.savedDates.single, DateTime(2026, 9, 30));
    expect(find.text('Septiembre'), findsOneWidget);
  });

  testWidgets(
    'loads saved starts and avoids a second registration for the same day',
    (tester) async {
      final api = _CalendarApi(
        periods: [
          const PeriodRegistration(
            id: 1,
            patientId: 1,
            startDate: '2026-10-07',
          ),
        ],
      );
      await showCalendar(tester, api);
      await tapDay(tester, '2026-10-07');
      expect(find.text('Período'), findsOneWidget);
      await tester.tap(find.text('Listo'));
      await tester.pumpAndSettle();
      expect(api.savedDates, isEmpty);
    },
  );

  testWidgets('cancel does not save a period', (tester) async {
    final api = _CalendarApi();
    await showCalendar(tester, api);
    await tapDay(tester, '2026-10-07');
    await tester.tap(find.text('Ahora no'));
    await tester.pumpAndSettle();
    expect(api.savedDates, isEmpty);
    expect(find.text('Confirmar inicio'), findsNothing);
    final day = tester.widget<Semantics>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.label?.startsWith('7 de octubre de 2026') == true,
      ),
    );
    expect(day.properties.selected, isFalse);
    await tapDay(tester, '2026-10-07');
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Semantics>(
            find.byWidgetPredicate(
              (widget) =>
                  widget is Semantics &&
                  widget.properties.label?.startsWith('7 de octubre de 2026') ==
                      true,
            ),
          )
          .properties
          .selected,
      isFalse,
    );
    expect(api.savedDates, isEmpty);
  });

  testWidgets('a failed save stays open and can be retried', (tester) async {
    final api = _CalendarApi()..saveFails = true;
    await showCalendar(tester, api);
    await tapDay(tester, '2026-10-07');
    await tester.tap(find.text('Confirmar inicio'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('No pudimos guardar el inicio.'),
      findsOneWidget,
    );
    expect(find.text('Confirmar inicio'), findsOneWidget);
    api.saveFails = false;
    await tester.tap(find.text('Confirmar inicio'));
    await tester.pumpAndSettle();
    expect(api.savedDates, [DateTime(2026, 10, 7)]);
    expect(find.text('Confirmar inicio'), findsNothing);
  });

  testWidgets('disables confirmation while a save is pending', (tester) async {
    final api = _CalendarApi()..pendingSave = Completer<void>();
    await showCalendar(tester, api);
    await tapDay(tester, '2026-10-07');
    await tester.tap(find.text('Confirmar inicio'));
    await tester.pump();
    await tester.tap(find.text('Guardando…'));
    await tester.pump();
    expect(api.saveCalls, 1);
    api.pendingSave!.complete();
    await tester.pumpAndSettle();
    expect(api.savedDates.length, 1);
  });

  testWidgets(
    'failed history load shows retry and keeps registration disabled',
    (tester) async {
      final api = _CalendarApi()..loadFails = true;
      await showCalendar(tester, api);
      await tester.scrollUntilVisible(
        find.text('No pudimos cargar tus registros.'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('No pudimos cargar tus registros.'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Registrar período'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      final button = tester.widget<FilledButton>(
        find.ancestor(
          of: find.text('Registrar período'),
          matching: find.byWidgetPredicate((widget) => widget is FilledButton),
        ),
      );
      expect(button.onPressed, isNull);
      api.loadFails = false;
      await tester.ensureVisible(find.text('Reintentar'));
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      await tapDay(tester, '2026-10-07');
      expect(find.text('Confirmar inicio'), findsOneWidget);
    },
  );

  testWidgets('calendar and sheet fit with larger accessibility text', (
    tester,
  ) async {
    await showCalendar(tester, _CalendarApi(), textScale: 1.8);
    expect(tester.takeException(), isNull);
    await tapDay(tester, '2026-10-07');
    expect(find.text('Un nuevo comienzo.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _CalendarApi extends CiclaApiClient {
  _CalendarApi({this.periods = const []}) : super(config: config);
  List<PeriodRegistration> periods;
  final List<DateTime> savedDates = [];
  bool saveFails = false;
  bool loadFails = false;
  int saveCalls = 0;
  Completer<void>? pendingSave;

  @override
  Future<List<SymptomRegistration>> getSymptoms([DateTime? date]) async => [];

  @override
  Future<List<PeriodRegistration>> getPeriods() async {
    if (loadFails) throw const CiclaApiException('Offline');
    return periods;
  }

  @override
  Future<BackendHealth> getHealth() async =>
      const BackendHealth(status: 'UP', application: 'UP', database: 'UP');

  @override
  Future<PeriodRegistration> createPeriod(DateTime startDate) async {
    saveCalls++;
    if (saveFails) throw const CiclaApiException('Offline');
    if (pendingSave != null) await pendingSave!.future;
    savedDates.add(startDate);
    return PeriodRegistration(
      id: 1,
      patientId: 1,
      startDate:
          '${startDate.year}-${startDate.month.toString().padLeft(2, '0')}-${startDate.day.toString().padLeft(2, '0')}',
    );
  }
}
