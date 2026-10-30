import 'dart:async';

import 'package:cicla_mobile/main.dart';
import 'package:cicla_mobile/src/auth/session_store.dart';
import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/calendar/cycle_calendar_screen.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/history/medical_history_screen.dart';
import 'package:cicla_mobile/src/home/cicla_shell.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/medical_history_test_data.dart';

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

/// The signed-in app with its tab bar, without login.
Future<void> showShell(
  WidgetTester tester,
  CiclaApiClient api, {
  DateTime? today,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildCiclaTheme(),
      home: CiclaShell(
        config: config,
        apiClient: api,
        firstName: 'Ana',
        profile: const SizedBox(),
        today: today ?? DateTime(2026, 10, 8),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Selects a day; its card below the calendar shows symptoms and actions.
Future<void> selectDay(WidgetTester tester, String date) async {
  final day = find.byKey(Key('day-$date'));
  await Scrollable.ensureVisible(tester.element(day));
  await tester.pumpAndSettle();
  await tester.tap(day);
  await tester.pumpAndSettle();
}

/// Selects a day and opens the period editor from the day card.
Future<void> tapDay(WidgetTester tester, String date) async {
  await selectDay(tester, date);
  final action = find.byKey(const Key('day-period-action'));
  // A confirmation snackbar may still float over the card.
  ScaffoldMessenger.of(tester.element(action)).removeCurrentSnackBar();
  await tester.ensureVisible(action);
  await tester.pumpAndSettle();
  await tester.tap(action);
  await tester.pumpAndSettle();
}

/// Inicio's period button opens today's sheet in the calendar.
Future<void> openTodayFromHome(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('tab-inicio')));
  await tester.pumpAndSettle();
  final action = find.byKey(const Key('home-period-action'));
  await tester.ensureVisible(action);
  await tester.tap(action);
  await tester.pumpAndSettle();
}

Future<void> openCalendarTab(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('tab-calendario')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('tapping a day only selects it and its card offers the actions', (
    tester,
  ) async {
    final api = _CalendarApi(
      periods: [
        const PeriodRegistration(id: 1, patientId: 1, startDate: '2026-10-05'),
      ],
    );
    // Days after today cannot be selected.
    await showCalendar(tester, api, today: DateTime(2026, 10, 21));
    await selectDay(tester, '2026-10-06');
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Martes 6 de octubre'), findsOneWidget);
    expect(find.text('Período · día 2'), findsOneWidget);
    expect(
      find.text('Todavía no registraste síntomas este día.'),
      findsOneWidget,
    );
    // Without a period in course the action registers one.
    expect(find.text('Registrar período'), findsOneWidget);
    await selectDay(tester, '2026-10-20');
    expect(find.text('Sin período registrado'), findsOneWidget);
    // The label follows today's phase, not the selected day.
    expect(find.text('Registrar período'), findsOneWidget);
    expect(api.savedDates, isEmpty);
  });

  testWidgets('during a period the same action is named Editar período', (
    tester,
  ) async {
    final api =
        _CalendarApi(
            periods: [
              const PeriodRegistration(
                id: 1,
                patientId: 1,
                startDate: '2026-10-06',
              ),
            ],
          )
          ..summary = const CycleSummary(
            phase: 'MENSTRUATION',
            currentCycleStartDate: '2026-10-06',
            currentPeriodEndDate: '2026-10-10',
            currentCycleDay: 3,
          );
    await showCalendar(tester, api);
    expect(find.text('Editar período'), findsOneWidget);
    expect(find.text('Registrar período'), findsNothing);
    await tapDay(tester, '2026-10-08');
    expect(find.text('Editar períodos'), findsOneWidget);
  });

  testWidgets('the calendar never moves past the current month', (
    tester,
  ) async {
    final api = _CalendarApi();
    await showCalendar(tester, api); // Today is 8 October 2026.
    String month() =>
        tester.widget<Text>(find.byKey(const Key('month-label'))).data!;
    IconButton next() =>
        tester.widget<IconButton>(find.byKey(const Key('next-month')));
    expect(month(), 'Octubre');
    expect(next().onPressed, isNull);

    // Swiping towards the future does not move either.
    await tester.drag(
      find.byKey(const Key('calendar-grid')),
      const Offset(-300, 0),
    );
    await tester.pumpAndSettle();
    expect(month(), 'Octubre');

    // Future days are shown but cannot be chosen.
    await tester.tap(find.byKey(const Key('day-2026-10-20')));
    await tester.pumpAndSettle();
    expect(find.text('Jueves 8 de octubre'), findsOneWidget);
    expect(find.text('Martes 20 de octubre'), findsNothing);

    await tester.tap(find.byKey(const Key('previous-month')));
    await tester.pumpAndSettle();
    expect(month(), 'Septiembre');
    expect(next().onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('next-month')));
    await tester.pumpAndSettle();
    expect(month(), 'Octubre');
    expect(next().onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the cycle card in Inicio opens the calendar tab', (
    tester,
  ) async {
    await showShell(tester, _CalendarApi());
    expect(find.byKey(const Key('month-label')), findsNothing);
    await tester.tap(find.byKey(const Key('home-cycle-card')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('month-label')), findsOneWidget);
  });

  testWidgets('opens symptom registration using the selected calendar date', (
    tester,
  ) async {
    final api = _CalendarApi();
    await showCalendar(tester, api);
    await selectDay(tester, '2026-09-30');
    await tester.ensureVisible(find.text('Administrar síntomas'));
    await tester.tap(find.text('Administrar síntomas'));
    await tester.pumpAndSettle();
    expect(find.text('Miércoles 30 de septiembre'), findsOneWidget);
    expect(find.byKey(const Key('save-symptoms')), findsOneWidget);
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
    await showCalendar(tester, api, today: DateTime(2026, 10, 21));
    await tester.tap(find.byTooltip('Historial de períodos'));
    await tester.pumpAndSettle();
    expect(find.text('1 período registrado'), findsOneWidget);
    expect(find.text('28 de septiembre – 2 de octubre'), findsOneWidget);
    api.periods = [
      const PeriodRegistration(id: 2, patientId: 1, startDate: '2026-10-07'),
    ];
    await tester.pageBack();
    await tester.pumpAndSettle();
    await selectDay(tester, '2026-10-09');
    expect(find.text('Período · día 3'), findsOneWidget);
    expect(api.savedDates, isEmpty);
  });

  testWidgets('Estudios tab reloads its list when coming back from Historia', (
    tester,
  ) async {
    final api = _CalendarApi();
    await showShell(tester, api);

    await tester.tap(find.byKey(const Key('tab-estudios')));
    await tester.pumpAndSettle();
    expect(find.text('Estudios'), findsWidgets);
    expect(find.text('Todavía no tenés estudios guardados.'), findsOneWidget);
    expect(find.byTooltip('Historia médica'), findsNothing);
    expect(api.studyLoads, 1);

    await tester.tap(find.byKey(const Key('tab-historia')));
    await tester.pumpAndSettle();
    expect(find.byType(MedicalHistoryScreen), findsOneWidget);
    await tester.tap(find.byKey(const Key('tab-estudios')));
    await tester.pumpAndSettle();
    expect(api.studyLoads, 2);
  });

  testWidgets(
    'medical history replaces evolution access and returns to the same month',
    (tester) async {
      await showShell(tester, _CalendarApi());
      await tester.tap(find.byKey(const Key('tab-calendario')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('previous-month')));
      await tester.pumpAndSettle();
      expect(find.text('Septiembre'), findsOneWidget);
      expect(find.byTooltip('Evolución de biomarcadores'), findsNothing);

      await tester.tap(find.byKey(const Key('tab-historia')));
      await tester.pumpAndSettle();
      expect(find.byType(MedicalHistoryScreen), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('medical-history-contraceptive')),
        200,
        scrollable: find
            .descendant(
              of: find.byType(MedicalHistoryScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('ANTICONCEPTIVO ACTUAL'), findsOneWidget);

      // Each tab keeps its own place.
      await tester.tap(find.byKey(const Key('tab-calendario')));
      await tester.pumpAndSettle();
      expect(find.byType(MedicalHistoryScreen), findsNothing);
      expect(find.text('Septiembre'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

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
    await showCalendar(tester, api, today: DateTime(2027, 1, 5));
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
    await selectDay(tester, '2027-01-02');
    expect(find.text('Período · día 4'), findsOneWidget);
    expect(api.savedDates, isEmpty);
  });

  testWidgets('opens login as the app home without exposing the calendar', (
    tester,
  ) async {
    await tester.pumpWidget(
      CiclaApp(
        config: config,
        apiClient: _CalendarApi(),
        sessionStore: MemorySessionStore(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Iniciar sesión'), findsWidgets);
    expect(find.text('Conocé tu ciclo.'), findsNothing);
    expect(find.byTooltip('Diagnóstico de desarrollo'), findsNothing);
    expect(find.byTooltip('Historial de períodos'), findsNothing);
    expect(find.byTooltip('Estudios médicos'), findsNothing);
    expect(find.byTooltip('Historia médica'), findsNothing);
  });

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
    await tester.tap(find.byKey(const Key('go-to-today')));
    await tester.pumpAndSettle();
    expect(find.text('Enero'), findsOneWidget);
    expect(find.text('2027'), findsOneWidget);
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
        find.text('Editar período'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      final button = tester.widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text('Editar período'),
          matching: find.byWidgetPredicate(
            (widget) => widget is ButtonStyleButton,
          ),
        ),
      );
      expect(button.onPressed, isNull);
      api.loadFails = false;
      await tester.ensureVisible(find.text('Reintentar'));
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      await tapDay(tester, '2026-10-07');
      expect(find.text('Editar períodos'), findsOneWidget);
    },
  );

  testWidgets('calendar and period editor fit with larger accessibility text', (
    tester,
  ) async {
    await showCalendar(tester, _CalendarApi(), textScale: 1.8);
    expect(tester.takeException(), isNull);
    await tapDay(tester, '2026-10-07');
    expect(find.text('Editar períodos'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _CalendarApi extends CiclaApiClient {
  @override
  Future<MedicalHistoryData> getMedicalHistorySummary({
    DateTime? from,
    DateTime? to,
    Iterable<String> categories = const [],
  }) async => overviewProjection(
    await getMedicalHistory(from: from, to: to, categories: categories),
  );
  @override
  Future<StudyPageData> getStudyPage({
    DateTime? from,
    DateTime? to,
    Iterable<String> categories = const [],
    int limit = 20,
    String? cursor,
  }) async {
    studyLoads++;
    return pageProjection(
      await getMedicalHistory(from: from, to: to, categories: categories),
      limit: limit,
      cursor: cursor,
    );
  }

  _CalendarApi({this.periods = const []}) : super(config: config);
  List<PeriodRegistration> periods;
  final List<DateTime> savedDates = [];
  bool saveFails = false;
  bool loadFails = false;
  int saveCalls = 0;
  Completer<void>? pendingSave;

  @override
  Future<MedicalHistoryData> getMedicalHistory({
    DateTime? from,
    DateTime? to,
    Iterable<String> categories = const [],
  }) =>
      assembleMedicalHistory(this, from: from, to: to, categories: categories);

  @override
  Future<ContraceptiveSelection?> getCurrentContraceptive() async => null;

  int updateCalls = 0;
  bool updateFails = false;
  Completer<void>? pendingUpdate;
  @override
  Future<PeriodRegistration> updatePeriodEnd(int id, DateTime endDate) async {
    updateCalls++;
    if (pendingUpdate != null) await pendingUpdate!.future;
    if (updateFails) throw StateError('Connection failed');
    final existing = periods.firstWhere((period) => period.id == id);
    final updated = PeriodRegistration(
      id: id,
      patientId: existing.patientId,
      startDate: existing.startDate,
      durationDays: endDate.difference(existing.start).inDays + 1,
    );
    periods = [
      for (final period in periods)
        if (period.id == id) updated else period,
    ];
    return updated;
  }

  @override
  Future<List<SymptomRegistration>> getSymptoms([DateTime? date]) async => [];

  CycleSummary summary = const CycleSummary(phase: 'NO_DATA');

  @override
  Future<CycleSummary> getCycleSummary() async => summary;

  @override
  Future<List<PeriodRegistration>> getPeriods() async {
    if (loadFails) throw const CiclaApiException('Offline');
    return periods;
  }

  @override
  Future<List<BloodAnalysis>> getBloodAnalyses() async => [];

  int studyLoads = 0;

  @override
  Future<List<OtherStudy>> getOtherStudies() async => [];

  @override
  Future<List<BloodAnalysis>> getPendingBloodAnalyses() async {
    return [];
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
