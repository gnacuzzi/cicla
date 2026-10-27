import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/calendar/cycle_calendar_screen.dart';
import 'package:cicla_mobile/src/calendar/cicla_date_picker.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/history/period_history_screen.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const config = AppConfig(apiBaseUrl: 'http://localhost:8080');

class _Api extends CiclaApiClient {
  _Api() : super(config: config);
  PeriodRegistration period = const PeriodRegistration(
    id: 1,
    patientId: 1,
    startDate: '2026-10-08',
  );
  int writes = 0;
  bool fail = false;
  @override
  Future<List<CompletedCycle>> getRecentCompletedCycles() async => [];

  @override
  Future<List<PeriodRegistration>> getPeriods() async => [period];
  @override
  Future<List<SymptomRegistration>> getSymptoms([DateTime? date]) async => [];
  @override
  Future<PeriodRegistration> updatePeriodDates(
    int id, {
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    writes++;
    if (fail) throw const CiclaApiException('Unavailable');
    period = PeriodRegistration(
      id: id,
      patientId: 1,
      startDate: period.startDate,
      durationDays: endDate.difference(period.start).inDays + 1,
    );
    return period;
  }
}

Future<void> showPage(WidgetTester tester, Widget page) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(theme: buildCiclaTheme(), home: page));
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Color? dayColor(WidgetTester tester, String date) => tester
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
  testWidgets(
    'custom picker navigates leap months, blocks earlier dates and returns actual selected date',
    (tester) async {
      DateTime? selected;
      await showPage(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async {
                selected = await showDialog<DateTime>(
                  context: context,
                  builder: (_) => CiclaDatePicker(
                    initialDate: DateTime(2028, 2, 28),
                    firstDate: DateTime(2028, 2, 27),
                  ),
                );
              },
              child: const Text('Elegir fecha'),
            ),
          ),
        ),
      );
      await tap(tester, find.text('Elegir fecha'));
      expect(
        tester
            .widget<InkWell>(find.byKey(const Key('picker-day-2028-02-26')))
            .onTap,
        isNull,
      );
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is IconButton && widget.tooltip == 'Mes anterior',
              ),
            )
            .onPressed,
        isNull,
      );
      expect(dayColor(tester, '2028-02-27'), CiclaColors.blush);
      expect(dayColor(tester, '2028-02-29'), CiclaColors.background);
      await tap(tester, find.byKey(const Key('picker-day-2028-02-29')));
      expect(dayColor(tester, '2028-02-28'), CiclaColors.blush);
      await tap(tester, find.byTooltip('Mes siguiente'));
      expect(find.text('Marzo'), findsOneWidget);
      await tap(tester, find.byKey(const Key('picker-day-2028-03-01')));
      await tap(tester, find.text('Aceptar'));
      expect(selected, DateTime(2028, 3, 1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'calendar shortens registered days immediately and cancellation does not write',
    (tester) async {
      final api = _Api();
      final semantics = tester.ensureSemantics();

      await showPage(
        tester,
        CycleCalendarScreen(
          config: config,
          apiClient: api,
          today: DateTime(2026, 10, 8),
        ),
      );
      await tap(tester, find.byKey(const Key('day-2026-10-09')));
      await tap(tester, find.byKey(const Key('day-period-action')));
      expect(find.text('Duración: 5 días'), findsOneWidget);
      expect(
        find.text('Hasta el 12 de octubre de 2026, inclusive.'),
        findsOneWidget,
      );
      await tap(tester, find.byKey(const Key('period-duration-less')));
      await tap(tester, find.byKey(const Key('period-duration-less')));
      expect(
        find.text('Hasta el 10 de octubre de 2026, inclusive.'),
        findsOneWidget,
      );
      await tap(tester, find.byKey(const Key('period-discard-changes')));
      expect(find.text('Duración: 5 días'), findsOneWidget);
      expect(api.writes, 0);
      await tap(tester, find.byKey(const Key('period-duration-less')));
      await tap(tester, find.byKey(const Key('period-duration-less')));
      await tap(tester, find.byKey(const Key('period-save-changes')));
      await tap(tester, find.text('Confirmar'));
      expect(api.writes, 1);
      expect(api.period.durationDays, 3);
      expect(find.text('Período actualizado'), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(const Key('day-2026-10-10'))).label,
        contains('período registrado'),
      );
      expect(
        tester.getSemantics(find.byKey(const Key('day-2026-10-11'))).label,
        isNot(contains('período registrado')),
      );
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );

  testWidgets(
    'editing through history retries errors, updates day list and refreshes history',
    (tester) async {
      final api = _Api()..fail = true;
      await showPage(tester, PeriodHistoryScreen(apiClient: api));
      await tap(tester, find.byKey(const Key('history-period-1')));
      await tap(tester, find.byTooltip('Editar período'));
      await tap(tester, find.byKey(const Key('period-duration-less')));
      await tap(tester, find.byKey(const Key('period-duration-less')));
      await tap(tester, find.byKey(const Key('period-duration-less')));
      await tap(tester, find.byKey(const Key('period-duration-less')));
      await tap(tester, find.byKey(const Key('period-save-changes')));
      await tap(tester, find.text('Confirmar'));
      expect(
        find.text('No pudimos guardar el período. Intentá de nuevo.'),
        findsOneWidget,
      );
      expect(api.period.durationDays, 5);
      api.fail = false;
      await tap(tester, find.byKey(const Key('period-save-changes')));
      await tap(tester, find.text('Confirmar'));
      expect(
        find.byKey(const Key('period-detail-day-2026-10-08')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('period-detail-day-2026-10-09')),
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
          matching: find.text('1 día'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
