import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/calendar/cycle_calendar_screen.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/history/period_history_screen.dart';
import 'package:cicla_mobile/src/history/period_detail_screen.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const config = AppConfig(apiBaseUrl: 'http://localhost:8080');
const period = PeriodRegistration(
  id: 1,
  patientId: 1,
  startDate: '2026-12-30',
  durationDays: 5,
);

Future<void> showPage(
  WidgetTester tester,
  Widget page, {
  double scale = 1,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildCiclaTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: page,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'period summary scrolls from start to end and excludes symptoms outside its dates',
    (tester) async {
      final api = _Api()
        ..symptoms = [
          const SymptomRegistration(
            id: 1,
            patientId: 1,
            date: '2026-12-29',
            symptom: 'Fuera del período',
          ),
          const SymptomRegistration(
            id: 2,
            patientId: 1,
            date: '2026-12-30',
            symptom: 'Dolor de cabeza',
          ),
          const SymptomRegistration(
            id: 3,
            patientId: 1,
            date: '2027-01-02',
            symptom: 'Cansancio',
          ),
          const SymptomRegistration(
            id: 4,
            patientId: 1,
            date: '2027-01-03',
            symptom: 'Migraña',
          ),
          const SymptomRegistration(
            id: 5,
            patientId: 1,
            date: '2027-01-04',
            symptom: 'Después del período',
          ),
        ];
      await showPage(tester, PeriodHistoryScreen(apiClient: api));
      await tester.tap(find.byKey(const Key('history-period-1')));
      await tester.pumpAndSettle();
      expect(find.text('Día a día'), findsOneWidget);
      expect(find.text('Dolor de cabeza'), findsOneWidget);
      expect(find.text('Fuera del período'), findsNothing);
      expect(find.text('Después del período'), findsNothing);
      // Days are stacked: the patient scrolls down through them.
      expect(
        tester
            .getTopLeft(find.byKey(const Key('period-detail-day-2026-12-31')))
            .dy,
        greaterThan(
          tester
              .getTopLeft(find.byKey(const Key('period-detail-day-2026-12-30')))
              .dy,
        ),
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('add-period-symptom-2027-01-03')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Finalización'), findsOneWidget);
      expect(find.text('Cansancio'), findsOneWidget);
      expect(find.text('Migraña'), findsOneWidget);
      expect(
        find.byKey(const Key('period-detail-day-2027-01-04')),
        findsNothing,
      );
      await tester.tap(find.byKey(const Key('add-period-symptom-2027-01-03')));
      await tester.pumpAndSettle();
      expect(find.text('Domingo 3 de enero'), findsOneWidget);
      expect(find.text('1 síntoma registrado'), findsOneWidget);
      expect(find.text('Confirmar inicio'), findsNothing);
      expect(api.writes, 0);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Finalización'), findsOneWidget);
    },
  );

  testWidgets(
    'add symptom uses the chosen summary date and refreshes on return',
    (tester) async {
      final api = _Api();
      await showPage(
        tester,
        PeriodDetailScreen(period: period, apiClient: api),
      );
      final action = find.byKey(const Key('add-period-symptom-2026-12-31'));
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(find.text('Jueves 31 de diciembre'), findsOneWidget);
      await tester.tap(find.byKey(const Key('symptom-option-Cansancio')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save-symptoms')));
      await tester.pumpAndSettle();
      expect(api.symptomWrites, 1);
      expect(api.symptoms.single.date, '2026-12-31');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('period-detail-day-2026-12-31')),
          matching: find.text('Cansancio'),
        ),
        findsOneWidget,
      );
      expect(find.text('Ver registro del día'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a one-day period has a single summary and no adjacent dates', (
    tester,
  ) async {
    final api = _Api()
      ..symptoms = [
        const SymptomRegistration(
          id: 1,
          patientId: 1,
          date: '2026-12-30',
          symptom: 'Cansancio',
        ),
        const SymptomRegistration(
          id: 2,
          patientId: 1,
          date: '2026-12-31',
          symptom: 'Fuera del período',
        ),
      ];
    await showPage(
      tester,
      PeriodDetailScreen(
        period: const PeriodRegistration(
          id: 1,
          patientId: 1,
          startDate: '2026-12-30',
          durationDays: 1,
        ),
        apiClient: api,
      ),
    );
    expect(find.text('DÍA 1 DE 1'), findsOneWidget);
    expect(find.text('Inicio y fin'), findsOneWidget);
    expect(find.text('Cansancio'), findsOneWidget);
    expect(find.text('Fuera del período'), findsNothing);
    expect(
      find.text('Deslizá para recorrer los días de tu período.'),
      findsNothing,
    );
    expect(find.byKey(const Key('period-detail-day-2026-12-31')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'calendar day shows its symptoms inside and outside a registered period',
    (tester) async {
      final api = _Api()
        ..symptoms = [
          const SymptomRegistration(
            id: 1,
            patientId: 1,
            date: '2027-01-02',
            symptom: 'Cansancio',
          ),
          const SymptomRegistration(
            id: 2,
            patientId: 1,
            date: '2027-01-06',
            symptom: 'Migraña',
          ),
        ];
      await showPage(
        tester,
        CycleCalendarScreen(
          config: config,
          apiClient: api,
          today: DateTime(2027, 1, 8),
        ),
      );
      // Tapping a day shows its symptoms in the card below the calendar.
      await tester.tap(find.byKey(const Key('day-2027-01-02')));
      await tester.pumpAndSettle();
      expect(find.text('Cansancio'), findsOneWidget);
      expect(find.text('Migraña'), findsNothing);
      expect(find.text('Confirmar inicio'), findsNothing);
      await tester.tap(find.byKey(const Key('day-2027-01-06')));
      await tester.pumpAndSettle();
      expect(find.text('Migraña'), findsOneWidget);
      expect(find.text('Cansancio'), findsNothing);
      expect(api.requestedDates.last, DateTime(2027, 1, 6));
      await tester.ensureVisible(find.byKey(const Key('day-period-action')));
      await tester.tap(find.byKey(const Key('day-period-action')));
      await tester.pumpAndSettle();
      expect(find.text('Editar períodos'), findsOneWidget);
      expect(api.writes, 0);
    },
  );

  testWidgets(
    'period symptom load retries and refresh does not mistake an error for no symptoms',
    (tester) async {
      final api = _Api()..fails = true;
      await showPage(
        tester,
        PeriodDetailScreen(period: period, apiClient: api),
      );
      expect(
        find.text('No pudimos cargar los síntomas de este período.'),
        findsOneWidget,
      );
      expect(find.text('No registraste síntomas este día.'), findsNothing);
      api.fails = false;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('No registraste síntomas este día.'), findsWidgets);
      expect(
        find.byKey(const Key('period-detail-day-2026-12-30')),
        findsOneWidget,
      );
      api.symptoms = [
        const SymptomRegistration(
          id: 1,
          patientId: 1,
          date: '2026-12-30',
          symptom: 'Cansancio',
        ),
      ];
      await tester.drag(find.byType(ListView), const Offset(0, 400));
      await tester.pumpAndSettle();
      expect(find.text('Cansancio'), findsOneWidget);
      expect(api.writes, 0);
    },
  );

  testWidgets(
    'day symptom load retries without preventing period registration',
    (tester) async {
      final api = _Api()..fails = true;
      await showPage(
        tester,
        CycleCalendarScreen(
          config: config,
          apiClient: api,
          today: DateTime(2027, 1, 8),
        ),
      );
      await tester.tap(find.byKey(const Key('day-2027-01-06')));
      await tester.pumpAndSettle();
      expect(
        find.text('No pudimos cargar los síntomas de este día.'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.byKey(const Key('day-period-action')));
      await tester.tap(find.byKey(const Key('day-period-action')));
      await tester.pumpAndSettle();
      expect(find.text('Editar períodos'), findsOneWidget);
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();
      api.fails = false;
      api.symptoms = [
        const SymptomRegistration(
          id: 1,
          patientId: 1,
          date: '2027-01-06',
          symptom: 'Migraña',
        ),
      ];
      await tester.ensureVisible(find.text('Reintentar'));
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('Migraña'), findsOneWidget);
      expect(api.writes, 0);
    },
  );

  testWidgets(
    'day cards fit large accessibility text and long custom symptoms',
    (tester) async {
      final api = _Api()
        ..symptoms = [
          const SymptomRegistration(
            id: 1,
            patientId: 1,
            date: '2026-12-30',
            symptom: 'Sensibilidad en los senos y sensación de hinchazón',
          ),
        ];
      await showPage(
        tester,
        PeriodDetailScreen(period: period, apiClient: api),
        scale: 1.8,
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('period-detail-symptom-1')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}

class _Api extends CiclaApiClient {
  _Api() : super(config: config);
  List<SymptomRegistration> symptoms = [];
  List<DateTime?> requestedDates = [];
  bool fails = false;
  int writes = 0;
  int symptomWrites = 0;

  @override
  Future<CycleSummary> getCycleSummary() async =>
      const CycleSummary(phase: 'NO_DATA');

  @override
  Future<List<PeriodRegistration>> getPeriods() async => [period];
  @override
  Future<List<SymptomRegistration>> getSymptoms([DateTime? date]) async {
    requestedDates.add(date);
    if (fails) throw const CiclaApiException('Offline');
    return symptoms
        .where((record) => date == null || DateTime.parse(record.date) == date)
        .toList();
  }

  @override
  Future<SymptomRegistration> createSymptom(DateTime date, String text) async {
    symptomWrites++;
    final saved = SymptomRegistration(
      id: 100,
      patientId: 1,
      date: date.toIso8601String().split('T').first,
      symptom: text,
    );
    symptoms = [saved, ...symptoms];
    return saved;
  }

  @override
  Future<PeriodRegistration> createPeriod(DateTime startDate) async {
    writes++;
    throw StateError('Consulting must not create periods');
  }
}
