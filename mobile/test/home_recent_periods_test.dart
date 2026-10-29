import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/history/period_detail_screen.dart';
import 'package:cicla_mobile/src/home/cicla_shell.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const config = AppConfig(apiBaseUrl: 'http://localhost:8080');

class _Api extends CiclaApiClient {
  _Api(this.periods) : super(config: config);

  List<PeriodRegistration> periods;
  bool failCycles = false;
  int _nextId = 50;

  @override
  Future<List<PeriodRegistration>> getPeriods() async => periods;

  @override
  Future<CycleSummary> getCycleSummary() async {
    if (failCycles) throw const CiclaApiException('Unavailable');
    return const CycleSummary(
      phase: 'CYCLE',
      currentCycleStartDate: '2026-10-01',
      currentPeriodEndDate: '2026-10-05',
      currentCycleDay: 21,
      averageCycleDays: 30,
      lastCycleDays: 30,
    );
  }

  @override
  Future<List<SymptomRegistration>> getSymptoms([DateTime? date]) async => [];

  @override
  Future<List<PeriodRegistration>> replacePeriods(
    List<PeriodDateRange> ranges,
  ) async {
    final unused = [...periods]..sort((a, b) => a.start.compareTo(b.start));
    periods = [
      for (final range in ranges)
        (() {
          final match = unused.cast<PeriodRegistration?>().firstWhere(
            (period) =>
                period != null &&
                !period.end.isBefore(range.start) &&
                !period.start.isAfter(range.end),
            orElse: () => null,
          );
          if (match != null) unused.remove(match);
          return PeriodRegistration(
            id: match?.id ?? _nextId++,
            patientId: 1,
            startDate: range.start.toIso8601String().split('T').first,
            durationDays: range.end.difference(range.start).inDays + 1,
          );
        })(),
    ];
    return periods;
  }

  @override
  Future<PeriodRegistration> createPeriod(DateTime date) async {
    final period = PeriodRegistration(
      id: _nextId++,
      patientId: 1,
      startDate: date.toIso8601String().split('T').first,
    );
    periods = [period, ...periods];
    return period;
  }

  @override
  Future<PeriodRegistration> updatePeriodDates(
    int id, {
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final period = PeriodRegistration(
      id: id,
      patientId: 1,
      startDate: startDate.toIso8601String().split('T').first,
      durationDays: endDate.difference(startDate).inDays + 1,
    );
    periods = [
      for (final saved in periods)
        if (saved.id == id) period else saved,
    ];
    return period;
  }

  @override
  Future<void> deletePeriod(int id) async {
    periods = periods.where((period) => period.id != id).toList();
  }
}

PeriodRegistration _period(int id, String start) =>
    PeriodRegistration(id: id, patientId: 1, startDate: start);

Future<void> _showApp(WidgetTester tester, _Api api) async {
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
        today: DateTime(2026, 10, 21),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _openTab(WidgetTester tester, String tab) =>
    _tap(tester, find.byKey(Key('tab-$tab')));

Finder _row(int id) => find.byKey(Key('home-period-$id'));

void main() {
  testWidgets('Inicio lists the last three periods with their real dates', (
    tester,
  ) async {
    await _showApp(
      tester,
      _Api([
        _period(1, '2026-10-01'),
        _period(2, '2026-09-01'),
        _period(3, '2026-08-01'),
        _period(4, '2026-07-01'),
      ]),
    );
    await tester.ensureVisible(find.byKey(const Key('recent-periods')));
    expect(find.text('Tus últimos períodos'), findsOneWidget);
    // Period dates, not the cycle up to the next start.
    expect(
      find.descendant(of: _row(1), matching: find.text('1 – 5 de octubre')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _row(2), matching: find.text('1 – 5 de septiembre')),
      findsOneWidget,
    );
    expect(_row(3), findsOneWidget);
    expect(_row(4), findsNothing);
    expect(find.text('Ver detalle'), findsNothing);
    expect(find.text('En curso'), findsNothing);
    // Each row opens that period's detail.
    await _tap(tester, _row(2));
    expect(
      tester
          .widget<PeriodDetailScreen>(find.byType(PeriodDetailScreen))
          .period
          .id,
      2,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(PeriodDetailScreen), findsNothing);
    expect(find.text('Tus últimos períodos'), findsOneWidget);
  });

  testWidgets('a current period is marked and future starts are left out', (
    tester,
  ) async {
    await _showApp(
      tester,
      _Api([_period(1, '2026-10-19'), _period(2, '2026-10-26')]),
    );
    await tester.ensureVisible(find.byKey(const Key('recent-periods')));
    expect(
      find.descendant(of: _row(1), matching: find.text('En curso')),
      findsOneWidget,
    );
    expect(_row(2), findsNothing);
  });

  testWidgets('without past periods Inicio says so', (tester) async {
    await _showApp(tester, _Api([_period(1, '2026-10-26')]));
    await tester.ensureVisible(find.byKey(const Key('recent-periods')));
    expect(find.text('Todavía no registraste períodos.'), findsOneWidget);
  });

  testWidgets('Ver todos opens the full period history', (tester) async {
    await _showApp(tester, _Api([_period(1, '2026-10-01')]));
    await _tap(tester, find.text('Ver todos'));
    expect(find.text('Historial de períodos'), findsOneWidget);
    expect(find.byKey(const Key('history-period-1')), findsOneWidget);
  });

  testWidgets('without cycle stats the periods and registration remain', (
    tester,
  ) async {
    final api = _Api([_period(1, '2026-10-01')])..failCycles = true;
    await _showApp(tester, api);
    expect(find.text('Promedio de tus últimos 3 ciclos'), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('recent-periods')));
    expect(_row(1), findsOneWidget);
    expect(
      tester
          .widget<ButtonStyleButton>(
            find.byKey(const Key('home-period-action')),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('registering, editing and deleting elsewhere refresh Inicio', (
    tester,
  ) async {
    final api = _Api([_period(1, '2026-10-01'), _period(2, '2026-09-01')]);
    await _showApp(tester, api);

    // Register from the full history opened through Ver todos.
    await _tap(tester, find.text('Ver todos'));
    await _tap(tester, find.byKey(const Key('history-add-period')));
    await _tap(tester, find.byKey(const Key('edit-day-2026-10-21')));
    await _tap(tester, find.byKey(const Key('save-periods')));
    expect(find.byKey(const Key('history-period-50')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _openTab(tester, 'inicio');
    await tester.ensureVisible(find.byKey(const Key('recent-periods')));
    expect(
      find.descendant(of: _row(50), matching: find.text('21 – 25 de octubre')),
      findsOneWidget,
    );

    // Move a start one day later from the calendar.
    await _openTab(tester, 'calendario');
    await _tap(tester, find.byKey(const Key('day-2026-10-02')));
    await _tap(tester, find.byKey(const Key('day-period-action')));
    await _tap(tester, find.byKey(const Key('edit-day-2026-10-01')));
    await _tap(tester, find.byKey(const Key('save-periods')));
    await _openTab(tester, 'inicio');
    await tester.ensureVisible(find.byKey(const Key('recent-periods')));
    expect(
      find.descendant(of: _row(1), matching: find.text('2 – 5 de octubre')),
      findsOneWidget,
    );

    // Delete one through the history.
    await _tap(tester, find.text('Ver todos'));
    await _tap(tester, find.byKey(const Key('history-period-2')));
    await _tap(tester, find.byTooltip('Eliminar período'));
    await _tap(tester, find.text('Eliminar'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('recent-periods')));
    expect(_row(2), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a period open in Inicio follows edits made in Calendario', (
    tester,
  ) async {
    final api = _Api([_period(1, '2026-10-01'), _period(2, '2026-09-01')]);
    await _showApp(tester, api);
    await _tap(tester, _row(1));
    expect(find.text('1 – 5 de octubre de 2026'), findsOneWidget);

    // Lengthen it from the calendar, in the other tab.
    await _openTab(tester, 'calendario');
    await _tap(tester, find.byKey(const Key('day-2026-10-02')));
    await _tap(tester, find.byKey(const Key('day-period-action')));
    await _tap(tester, find.byKey(const Key('edit-day-2026-10-07')));
    await _tap(tester, find.byKey(const Key('save-periods')));

    // Back in Inicio the detail already shows the new length.
    await _openTab(tester, 'inicio');
    expect(find.byType(PeriodDetailScreen), findsOneWidget);
    expect(find.text('1 – 7 de octubre de 2026'), findsOneWidget);
    expect(find.text('1 – 5 de octubre de 2026'), findsNothing);

    // Deleted elsewhere, the detail closes and Inicio is shown.
    await _openTab(tester, 'calendario');
    await _tap(tester, find.byTooltip('Historial de períodos'));
    await _tap(tester, find.byKey(const Key('history-period-1')));
    await _tap(tester, find.byTooltip('Eliminar período'));
    await _tap(tester, find.text('Eliminar'));
    await _openTab(tester, 'inicio');
    expect(find.byType(PeriodDetailScreen), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('recent-periods')));
    expect(_row(1), findsNothing);
    expect(_row(2), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the period history open in Inicio follows edits elsewhere', (
    tester,
  ) async {
    final api = _Api([_period(1, '2026-10-01'), _period(2, '2026-09-01')]);
    await _showApp(tester, api);
    await _tap(tester, find.text('Ver todos'));
    final first = find.byKey(const Key('history-period-1'));
    expect(
      find.descendant(of: first, matching: find.text('1 – 5 de octubre')),
      findsOneWidget,
    );

    await _openTab(tester, 'calendario');
    await _tap(tester, find.byKey(const Key('day-2026-10-02')));
    await _tap(tester, find.byKey(const Key('day-period-action')));
    await _tap(tester, find.byKey(const Key('edit-day-2026-10-07')));
    await _tap(tester, find.byKey(const Key('save-periods')));

    await _openTab(tester, 'inicio');
    expect(
      find.descendant(of: first, matching: find.text('1 – 7 de octubre')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
