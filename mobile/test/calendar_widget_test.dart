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

/// Selects a day and opens its period sheet from the day card.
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

/// Inicio's "Registrar período" opens the calendar's date picker.
Future<void> registerFromHome(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('tab-inicio')));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Registrar período'));
  await tester.tap(find.text('Registrar período'));
  await tester.pumpAndSettle();
}

Future<void> openCalendarTab(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('tab-calendario')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'tapping a day only selects it and its card offers the actions',
    (tester) async {
      final api = _CalendarApi(
        periods: [
          const PeriodRegistration(
            id: 1,
            patientId: 1,
            startDate: '2026-10-05',
          ),
        ],
      );
      await showCalendar(tester, api);
      await selectDay(tester, '2026-10-06');
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Martes 6 de octubre'), findsOneWidget);
      expect(find.text('Período · día 2'), findsOneWidget);
      expect(
        find.text('Todavía no registraste síntomas este día.'),
        findsOneWidget,
      );
      expect(find.text('Ver período'), findsOneWidget);
      await selectDay(tester, '2026-10-20');
      expect(find.text('Sin período registrado'), findsOneWidget);
      expect(find.text('Registrar período'), findsOneWidget);
      expect(api.savedDates, isEmpty);
    },
  );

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

  testWidgets(
    'opens study history and reaches unified medical history from its header',
    (tester) async {
      final api = _CalendarApi();
      await showShell(tester, api);

      await tester.tap(find.byKey(const Key('tab-estudios')));
      await tester.pumpAndSettle();

      expect(find.text('Estudios médicos'), findsOneWidget);
      expect(find.text('Todavía no tenés estudios guardados.'), findsOneWidget);

      await tester.tap(find.byTooltip('Historia médica'));
      await tester.pumpAndSettle();
      expect(find.byType(MedicalHistoryScreen), findsOneWidget);
      expect(find.text('Historia médica'), findsOneWidget);
    },
  );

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
      expect(find.text('Anticonceptivo actual'), findsOneWidget);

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
    // The day stays selected so its card below the calendar shows it.
    expect(day.properties.selected, isTrue);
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
      isTrue,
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
      final button = tester.widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text('Registrar período'),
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
      expect(find.text('Confirmar inicio'), findsOneWidget);
    },
  );

  testWidgets(
    'register button chooses a new start after previously viewing an existing period',
    (tester) async {
      final api = _CalendarApi(
        periods: [
          const PeriodRegistration(
            id: 7,
            patientId: 1,
            startDate: '2026-10-07',
          ),
        ],
      );
      await showShell(tester, api);
      await openCalendarTab(tester);
      await tapDay(tester, '2026-10-09');
      await tester.tap(find.text('Listo'));
      await tester.pumpAndSettle();
      await registerFromHome(tester);
      expect(find.text('INICIO DE PERÍODO'), findsOneWidget);
      expect(find.text('Período'), findsNothing);
      expect(
        tester
            .widget<InkWell>(find.byKey(const Key('picker-day-2026-10-09')))
            .onTap,
        isNull,
      );
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Aceptar'))
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const Key('picker-day-2026-10-13')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aceptar'));
      await tester.pumpAndSettle();
      expect(find.text('Un nuevo comienzo.'), findsOneWidget);
      expect(find.text('Agregar día'), findsNothing);
      await tester.ensureVisible(find.text('Confirmar inicio'));
      await tester.tap(find.text('Confirmar inicio'));
      await tester.pumpAndSettle();
      expect(api.savedDates, [DateTime(2026, 10, 13)]);
    },
  );

  testWidgets(
    'canceling start date picker never saves or opens the previous record',
    (tester) async {
      final api = _CalendarApi();
      await showShell(tester, api);
      await registerFromHome(tester);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(api.saveCalls, 0);
      expect(find.text('Confirmar inicio'), findsNothing);
    },
  );

  testWidgets(
    'one or two days after a period offers extension; three days does not',
    (tester) async {
      final api = _CalendarApi(
        periods: [
          const PeriodRegistration(
            id: 7,
            patientId: 1,
            startDate: '2026-12-28',
          ),
        ],
      );
      await showShell(tester, api, today: DateTime(2027, 1, 8));
      await openCalendarTab(tester);
      for (final date in ['2027-01-02', '2027-01-03']) {
        await tapDay(tester, date);
        expect(find.text('Agregar día'), findsOneWidget);
        expect(find.text('Confirmar inicio'), findsNothing);
        expect(find.text('Registrar un nuevo período'), findsNothing);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Agregar día'),
              )
              .onPressed,
          isNotNull,
        );
        await tester.tap(find.byTooltip('Cerrar'));
        await tester.pumpAndSettle();
      }
      await tapDay(tester, '2027-01-04');
      expect(find.text('Agregar día'), findsNothing);
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();
      await registerFromHome(tester);
      await tester.tap(find.byKey(const Key('picker-day-2027-01-02')));
      await tester.tap(find.text('Aceptar'));
      await tester.pumpAndSettle();
      expect(find.text('Confirmar inicio'), findsOneWidget);
      expect(find.text('Un nuevo comienzo.'), findsOneWidget);
      expect(api.saveCalls, 0);
    },
  );

  testWidgets(
    'adding tapped day directly updates original period without a second calendar',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final api = _CalendarApi(
        periods: [
          const PeriodRegistration(
            id: 7,
            patientId: 1,
            startDate: '2026-12-28',
          ),
        ],
      );
      await showCalendar(tester, api, today: DateTime(2027, 1, 8));
      await tapDay(tester, '2027-01-03');
      await tester.tap(find.text('Ahora no'));
      await tester.pumpAndSettle();
      expect(api.updateCalls, 0);
      await tapDay(tester, '2027-01-03');
      await tester.ensureVisible(find.text('Agregar día'));
      await tester.tap(find.text('Agregar día'));
      await tester.pumpAndSettle();
      expect(find.text('Guardar'), findsNothing);
      expect(find.text('Cancelar'), findsNothing);
      expect(api.updateCalls, 1);
      expect(api.saveCalls, 0);
      expect(api.periods.single.id, 7);
      expect(api.periods.single.durationDays, 7);
      expect(
        tester.getSemantics(find.byKey(const Key('day-2027-01-03'))).label,
        contains('período registrado'),
      );
      await tapDay(tester, '2027-01-03');
      expect(find.text('Período'), findsOneWidget);
      expect(find.text('Agregar día'), findsNothing);
      semantics.dispose();
    },
  );

  testWidgets(
    'adding day disables duplicate submission and preserves failed selection for retry',
    (tester) async {
      final api = _CalendarApi(
        periods: [
          const PeriodRegistration(
            id: 7,
            patientId: 1,
            startDate: '2026-12-28',
          ),
        ],
      );
      api.pendingUpdate = Completer<void>();
      api.updateFails = true;
      await showCalendar(tester, api, today: DateTime(2027, 1, 8));
      await tapDay(tester, '2027-01-02');
      await tester.tap(find.text('Agregar día'));
      await tester.pump();
      expect(find.text('Guardando…'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Guardando…'),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Guardando…'));
      expect(api.updateCalls, 1);
      api.pendingUpdate!.complete();
      await tester.pumpAndSettle();
      expect(
        find.text(
          'No pudimos agregar el día. Revisá la conexión e intentá de nuevo.',
        ),
        findsOneWidget,
      );
      expect(api.periods.single.durationDays, 5);
      expect(
        find.text(
          'Tu período quedará registrado hasta el 2 de enero de 2027, inclusive.',
        ),
        findsOneWidget,
      );
      api.updateFails = false;
      api.pendingUpdate = null;
      await tester.tap(find.text('Agregar día'));
      await tester.pumpAndSettle();
      expect(api.updateCalls, 2);
      expect(api.periods.single.durationDays, 6);
      expect(api.saveCalls, 0);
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

  @override
  Future<List<CompletedCycle>> getRecentCompletedCycles() async => [];

  @override
  Future<List<PeriodRegistration>> getPeriods() async {
    if (loadFails) throw const CiclaApiException('Offline');
    return periods;
  }

  @override
  Future<List<BloodAnalysis>> getBloodAnalyses() async => [];

  @override
  Future<List<OtherStudy>> getOtherStudies() async => [];

  @override
  Future<List<BloodAnalysis>> getPendingBloodAnalyses() async => [];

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
