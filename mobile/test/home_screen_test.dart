import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/home/cycle_sync.dart';
import 'package:cicla_mobile/src/home/home_screen.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Api extends CiclaApiClient {
  _Api({
    this.periods = const [],
    this.summary = const CycleSummary(phase: 'NO_DATA'),
  }) : super(config: const AppConfig(apiBaseUrl: 'http://localhost:8080'));

  List<PeriodRegistration> periods;
  CycleSummary summary;
  int periodReads = 0;

  @override
  Future<List<PeriodRegistration>> getPeriods() async {
    periodReads++;
    return periods;
  }

  @override
  Future<CycleSummary> getCycleSummary() async => summary;
}

Future<CycleSync> _show(WidgetTester tester, _Api api) async {
  final sync = CycleSync();
  addTearDown(sync.dispose);
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildCiclaTheme(),
      home: HomeScreen(
        apiClient: api,
        firstName: ValueNotifier('Ana'),
        sync: sync,
        today: DateTime(2026, 10, 27),
        onOpenCalendar: () {},
      ),
    ),
  );
  await tester.pumpAndSettle();
  return sync;
}

void main() {
  testWidgets('shows the period day while a registered period is ongoing', (
    tester,
  ) async {
    await _show(
      tester,
      _Api(
        periods: const [
          PeriodRegistration(id: 1, patientId: 1, startDate: '2026-10-26'),
        ],
        summary: const CycleSummary(
          phase: 'MENSTRUATION',
          currentCycleStartDate: '2026-10-26',
          currentPeriodEndDate: '2026-10-30',
          currentCycleDay: 2,
        ),
      ),
    );
    expect(find.text('Martes 27 de octubre'), findsOneWidget);
    expect(find.text('Hola, Ana'), findsOneWidget);
    expect(find.text('Período'), findsOneWidget);
    expect(find.text('día 2'), findsOneWidget);
    expect(find.textContaining('Registrado hasta el 30 de octubre'), findsOne);
  });

  testWidgets('after the period it counts cycle days from the last start', (
    tester,
  ) async {
    await _show(
      tester,
      _Api(
        periods: const [
          PeriodRegistration(id: 1, patientId: 1, startDate: '2026-10-14'),
          // A future start never becomes the current cycle.
          PeriodRegistration(id: 2, patientId: 1, startDate: '2026-11-10'),
        ],
        summary: const CycleSummary(
          phase: 'CYCLE',
          currentCycleStartDate: '2026-10-14',
          currentPeriodEndDate: '2026-10-18',
          currentCycleDay: 14,
        ),
      ),
    );
    expect(find.text('Ciclo'), findsOneWidget);
    expect(find.text('día 14'), findsOneWidget);
    expect(
      find.text('Tu último período empezó el 14 de octubre.'),
      findsOneWidget,
    );
  });

  testWidgets('without records it invites to register instead of guessing', (
    tester,
  ) async {
    await _show(tester, _Api());
    expect(find.text('Todavía no hay registros'), findsOneWidget);
    expect(find.textContaining('día '), findsNothing);
    expect(find.text('Promedio de tus últimos 3 ciclos'), findsNothing);
  });

  testWidgets('cycle stats come from completed cycles, newest first', (
    tester,
  ) async {
    await _show(
      tester,
      _Api(
        summary: const CycleSummary(
          phase: 'CYCLE',
          currentCycleStartDate: '2026-10-01',
          currentPeriodEndDate: '2026-10-05',
          currentCycleDay: 27,
          averageCycleDays: 29,
          lastCycleDays: 28,
        ),
      ),
    );
    // 28 and 29 days: the average rounds to 29, the last one is 28.
    expect(
      find.descendant(
        of: find.ancestor(
          of: find.text('Promedio de tus últimos 3 ciclos'),
          matching: find.byType(Column),
        ),
        matching: find.text('29 días'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.ancestor(
          of: find.text('Último ciclo'),
          matching: find.byType(Column),
        ),
        matching: find.text('28 días'),
      ),
      findsOneWidget,
    );
    // The longer label wraps, but both values stay on one line.
    expect(
      tester.getTopLeft(find.text('29 días')).dy,
      tester.getTopLeft(find.text('28 días')).dy,
    );
    expect(tester.takeException(), isNull);
  });

  for (final (phase, label) in [
    ('MENSTRUATION', 'Editar período'),
    ('CYCLE', 'Registrar período'),
    ('NO_DATA', 'Registrar período'),
  ]) {
    testWidgets('$label opens the period editor on today ($phase)', (
      tester,
    ) async {
      await _show(
        tester,
        _Api(
          periods: const [
            PeriodRegistration(id: 1, patientId: 1, startDate: '2026-10-26'),
          ],
          // The backend says whether a period is in course.
          summary: phase == 'NO_DATA'
              ? const CycleSummary(phase: 'NO_DATA')
              : CycleSummary(
                  phase: phase,
                  currentCycleStartDate: '2026-10-26',
                  currentPeriodEndDate: '2026-10-30',
                  currentCycleDay: 2,
                ),
        ),
      );
      final action = find.byKey(const Key('home-period-action'));
      expect(
        find.descendant(of: action, matching: find.text(label)),
        findsOneWidget,
      );
      expect(find.text('Ver período'), findsNothing);
      await tester.tap(action);
      await tester.pumpAndSettle();
      // The label changes; the editor is the same.
      expect(find.text('Editar períodos'), findsOneWidget);
      expect(find.byKey(const Key('edit-day-2026-10-27')), findsOneWidget);
    });
  }

  testWidgets('changes elsewhere reload Inicio', (tester) async {
    final api = _Api();
    final sync = await _show(tester, api);
    final reads = api.periodReads;
    sync.periodsChanged();
    await tester.pumpAndSettle();
    expect(api.periodReads, reads + 1);
  });
}
