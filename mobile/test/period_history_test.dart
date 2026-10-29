import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/calendar/calendar_dates.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/history/period_history_screen.dart';
import 'package:cicla_mobile/src/history/medical_history_state.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> showHistory(
  WidgetTester tester,
  CiclaApiClient api, {
  MedicalHistoryDateRange? initialDateRange,
  bool allowAdding = false,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildCiclaTheme(),
      home: PeriodHistoryScreen(
        apiClient: api,
        initialDateRange: initialDateRange,
        allowAdding: allowAdding,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows every saved record newest first with stored durations', (
    tester,
  ) async {
    final api = _HistoryApi()
      ..periods = [
        const PeriodRegistration(
          id: 1,
          patientId: 1,
          startDate: '2025-12-30',
          durationDays: 7,
        ),
        const PeriodRegistration(
          id: 2,
          patientId: 1,
          startDate: '2026-02-28',
          durationDays: 1,
        ),
        const PeriodRegistration(
          id: 3,
          patientId: 1,
          startDate: '2026-03-28',
          durationDays: 4,
        ),
        const PeriodRegistration(
          id: 4,
          patientId: 1,
          startDate: '2026-04-28',
          durationDays: 5,
        ),
      ];
    await showHistory(tester, api);
    expect(find.text('4 períodos registrados'), findsOneWidget);
    final cards = tester.widgetList(
      find.byWidgetPredicate(
        (widget) => widget.key.toString().contains('history-period-'),
      ),
    );
    expect(cards.take(2).map((card) => card.key), [
      const Key('history-period-4'),
      const Key('history-period-3'),
    ]);
    await tester.scrollUntilVisible(
      find.byKey(const Key('history-period-1')),
      250,
    );
    await tester.pumpAndSettle();
    const crossYear = '30 de diciembre de 2025 – 5 de enero de 2026';
    await tester.ensureVisible(find.text(crossYear));
    expect(
      tester.getTopLeft(find.byKey(const Key('history-period-2'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const Key('history-period-1'))).dy),
    );
    // Periods are grouped by the year they started.
    expect(find.text('2026'), findsOneWidget);
    expect(find.text('2025'), findsOneWidget);
    expect(find.text('7 días'), findsOneWidget);
    expect(find.text(crossYear), findsOneWidget);
    expect(find.text('28 de febrero'), findsOneWidget);
    expect(find.text('1 día'), findsOneWidget);
    expect(find.text('Duración promedio'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty history invites registration without invented dates', (
    tester,
  ) async {
    await showHistory(tester, _HistoryApi());
    expect(find.text('Todavía no registraste períodos.'), findsOneWidget);
    expect(find.text('Duración'), findsNothing);
    expect(find.byKey(const Key('history-add-period')), findsNothing);
  });

  testWidgets(
    'adds a period from an empty filtered history and keeps its dates',
    (tester) async {
      final api = _HistoryApi();
      final today = DateUtils.dateOnly(DateTime.now());
      final range = MedicalHistoryDateRange(from: today, to: today);
      await showHistory(
        tester,
        api,
        initialDateRange: range,
        allowAdding: true,
      );
      await tester.tap(find.byKey(const Key('history-add-period')));
      await tester.pumpAndSettle();
      expect(find.text('Editar períodos'), findsOneWidget);
      await tester.tap(find.byKey(Key('edit-day-${dateKey(today)}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save-periods')));
      await tester.pumpAndSettle();
      expect(find.text('Historial de períodos'), findsOneWidget);
      expect(find.byKey(const Key('history-period-1')), findsOneWidget);
      expect(find.byKey(const Key('history-active-filters')), findsOneWidget);
      expect(api.ranges, [(today, today), (today, today)]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('failed load can retry and refresh retrieves updated records', (
    tester,
  ) async {
    final api = _HistoryApi()..fail = true;
    await showHistory(tester, api);
    expect(find.text('No pudimos cargar tu historial.'), findsOneWidget);
    api.fail = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Todavía no registraste períodos.'), findsOneWidget);
    api.periods = [
      const PeriodRegistration(id: 1, patientId: 1, startDate: '2026-09-28'),
    ];
    await tester.drag(find.byType(ListView), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(find.text('28 de septiembre – 2 de octubre'), findsOneWidget);
    expect(api.calls, 3);
  });

  testWidgets('filters the history by date through the backend', (
    tester,
  ) async {
    final now = DateTime.now();
    String date(DateTime day) => dateKey(day);
    final api = _HistoryApi()
      ..periods = [
        PeriodRegistration(
          id: 1,
          patientId: 1,
          startDate: date(DateTime(now.year - 1, 3, 1)),
        ),
        PeriodRegistration(
          id: 2,
          patientId: 1,
          startDate: date(DateTime(now.year, 1, 1)),
        ),
      ];
    await showHistory(tester, api);
    expect(find.byKey(const Key('history-period-1')), findsOneWidget);

    await tester.tap(find.byKey(const Key('history-open-filters')));
    await tester.pumpAndSettle();
    expect(find.text('Filtrar períodos'), findsOneWidget);
    // Periods only have dates; there is no study type to choose.
    expect(find.byKey(const Key('history-filter-all-types')), findsNothing);
    await tester.tap(find.byKey(const Key('history-filter-preset-year')));
    await tester.pumpAndSettle();
    final apply = find.byKey(const Key('history-apply-filters'));
    await tester.ensureVisible(apply);
    await tester.pumpAndSettle();
    await tester.tap(apply);
    await tester.pumpAndSettle();

    expect(api.ranges.single.$1, DateTime(now.year));
    expect(find.byKey(const Key('history-period-2')), findsOneWidget);
    expect(find.byKey(const Key('history-period-1')), findsNothing);
    expect(find.text('1 período registrado'), findsOneWidget);
    expect(find.byKey(const Key('history-active-filters')), findsOneWidget);

    await tester.tap(find.byKey(const Key('history-remove-filters')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('history-period-1')), findsOneWidget);
    expect(find.byKey(const Key('history-active-filters')), findsNothing);
  });

  testWidgets('an interval without periods says so', (tester) async {
    final api = _HistoryApi()
      ..periods = [
        const PeriodRegistration(id: 1, patientId: 1, startDate: '2020-03-01'),
      ];
    await showHistory(tester, api);
    await tester.tap(find.byKey(const Key('history-open-filters')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('history-filter-preset-3m')));
    final apply = find.byKey(const Key('history-apply-filters'));
    await tester.ensureVisible(apply);
    await tester.pumpAndSettle();
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(
      find.text('No hay períodos en el intervalo elegido.'),
      findsOneWidget,
    );
    expect(find.text('Todavía no registraste períodos.'), findsNothing);
  });
}

class _HistoryApi extends CiclaApiClient {
  _HistoryApi()
    : super(config: const AppConfig(apiBaseUrl: 'http://localhost:8080'));
  List<PeriodRegistration> periods = [];
  bool fail = false;
  int calls = 0;

  @override
  Future<List<PeriodRegistration>> getPeriods() async {
    calls++;
    if (fail) throw const CiclaApiException('Offline');
    return periods;
  }

  @override
  Future<List<PeriodRegistration>> replacePeriods(
    List<PeriodDateRange> ranges,
  ) async {
    periods = [
      for (final (index, range) in ranges.indexed)
        PeriodRegistration(
          id: index + 1,
          patientId: 1,
          startDate: dateKey(range.start),
          durationDays: range.end.difference(range.start).inDays + 1,
        ),
    ];
    return periods;
  }

  final ranges = <(DateTime, DateTime)>[];

  /// Stands in for the backend, which keeps the periods touching the range.
  @override
  Future<List<PeriodRegistration>> getPeriodsBetween(
    DateTime from,
    DateTime to,
  ) async {
    ranges.add((from, to));
    return [
      for (final period in periods)
        if (!period.end.isBefore(from) && !period.start.isAfter(to)) period,
    ];
  }
}
