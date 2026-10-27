import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/history/period_history_screen.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> showHistory(WidgetTester tester, CiclaApiClient api) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildCiclaTheme(),
      home: PeriodHistoryScreen(apiClient: api),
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
  });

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
}
