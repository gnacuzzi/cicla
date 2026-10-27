import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/home/cycle_sync.dart';
import 'package:cicla_mobile/src/home/home_screen.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Api extends CiclaApiClient {
  _Api({this.periods = const [], this.cycles = const []})
    : super(config: const AppConfig(apiBaseUrl: 'http://localhost:8080'));

  List<PeriodRegistration> periods;
  List<CompletedCycle> cycles;
  int periodReads = 0;

  @override
  Future<List<PeriodRegistration>> getPeriods() async {
    periodReads++;
    return periods;
  }

  @override
  Future<List<CompletedCycle>> getRecentCompletedCycles() async => cycles;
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
    expect(find.text('Ciclo promedio'), findsNothing);
  });

  testWidgets('cycle stats come from completed cycles, newest first', (
    tester,
  ) async {
    await _show(
      tester,
      _Api(
        cycles: const [
          CompletedCycle(startDate: '2026-09-28', endDate: '2026-10-25'),
          CompletedCycle(startDate: '2026-08-30', endDate: '2026-09-27'),
        ],
      ),
    );
    // 28 and 29 days: the average rounds to 29, the last one is 28.
    expect(
      find.descendant(
        of: find.ancestor(
          of: find.text('Ciclo promedio'),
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
  });

  testWidgets('Editar período opens the period editor on today', (
    tester,
  ) async {
    await _show(
      tester,
      _Api(
        periods: const [
          PeriodRegistration(id: 1, patientId: 1, startDate: '2026-10-26'),
        ],
      ),
    );
    // Same label with or without a period in course.
    expect(find.text('Editar período'), findsOneWidget);
    expect(find.text('Ver período'), findsNothing);
    await tester.tap(find.byKey(const Key('home-period-action')));
    await tester.pumpAndSettle();
    expect(find.text('Editar períodos'), findsOneWidget);
    expect(find.byKey(const Key('edit-day-2026-10-27')), findsOneWidget);
  });

  testWidgets('changes elsewhere reload Inicio', (tester) async {
    final api = _Api();
    final sync = await _show(tester, api);
    final reads = api.periodReads;
    sync.periodsChanged();
    await tester.pumpAndSettle();
    expect(api.periodReads, reads + 1);
  });
}
