import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/calendar/calendar_dates.dart';
import 'package:cicla_mobile/src/calendar/cycle_calendar_screen.dart';
import 'package:cicla_mobile/src/calendar/period_calendar_editor.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/history/period_detail_screen.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const config = AppConfig(apiBaseUrl: 'http://localhost:8080');

class _Api extends CiclaApiClient {
  _Api(this.periods) : super(config: config);

  List<PeriodRegistration> periods;
  final writes = <String>[];
  int failNextReplacements = 0;
  int _nextId = 50;

  @override
  Future<List<PeriodRegistration>> getPeriods() async => periods;

  @override
  Future<List<SymptomRegistration>> getSymptoms([DateTime? date]) async => [];

  @override
  Future<List<PeriodRegistration>> replacePeriods(
    List<PeriodDateRange> ranges,
  ) async {
    if (failNextReplacements > 0) {
      failNextReplacements--;
      throw const CiclaApiException('Unavailable');
    }
    writes.add(
      'replace ${ranges.map((range) => '${dateKey(range.start)}..${dateKey(range.end)}').join(',')}',
    );
    periods = [
      for (var i = 0; i < ranges.length; i++)
        PeriodRegistration(
          id: i < periods.length ? periods[i].id : _nextId++,
          patientId: 1,
          startDate: dateKey(ranges[i].start),
          durationDays: ranges[i].end.difference(ranges[i].start).inDays + 1,
        ),
    ];
    return periods;
  }
}

PeriodRegistration _period(int id, String start, [int days = 5]) =>
    PeriodRegistration(
      id: id,
      patientId: 1,
      startDate: start,
      durationDays: days,
    );

final _today = DateTime(2026, 10, 27);

/// Opens the editor from a plain page and records what it returned.
Future<List<bool>> _openEditor(
  WidgetTester tester,
  _Api api, {
  DateTime? focus,
}) async {
  final results = <bool>[];
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildCiclaTheme(),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async => results.add(
                await openPeriodEditor(
                  context,
                  apiClient: api,
                  focus: focus ?? _today,
                  today: _today,
                ),
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Abrir'));
  await tester.pumpAndSettle();
  return results;
}

Finder _day(String date) => find.byKey(Key('edit-day-$date'));

/// The editor's list of months (each month's grid scrolls too, but never).
final _months = find
    .descendant(
      of: find.byType(CustomScrollView),
      matching: find.byType(Scrollable),
    )
    .first;

Future<void> _tapDay(WidgetTester tester, String date) async {
  await tester.ensureVisible(_day(date));
  await tester.pumpAndSettle();
  await tester.tap(_day(date));
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('save-periods')));
  await tester.pumpAndSettle();
}

bool _marked(WidgetTester tester, String date) =>
    tester.getSemantics(_day(date)).label.contains('de período');

void main() {
  testWidgets('a lone day becomes a new five-day period', (tester) async {
    final semantics = tester.ensureSemantics();
    final api = _Api([]);
    final results = await _openEditor(tester, api);
    expect(find.text('Editar períodos'), findsOneWidget);
    expect(
      tester
          .widget<ButtonStyleButton>(find.byKey(const Key('save-periods')))
          .onPressed,
      isNull,
    );
    await _tapDay(tester, '2026-10-05');
    for (var day = 5; day <= 9; day++) {
      expect(_marked(tester, '2026-10-0$day'), isTrue);
    }
    expect(_marked(tester, '2026-10-10'), isFalse);
    expect(
      tester.getSemantics(_day('2026-10-05')).label,
      contains('día 1 de período'),
    );
    await _save(tester);
    expect(api.writes, ['replace 2026-10-05..2026-10-09']);
    expect(results, [true]);
    expect(find.text('Períodos actualizados'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('opens on today with earlier months filling the screen', (
    tester,
  ) async {
    await _openEditor(tester, _Api([]));
    expect(_day('2026-10-27').hitTestable(), findsOneWidget);
    // September shows above October instead of a blank space below it.
    expect(_day('2026-09-30').hitTestable(), findsOneWidget);
    // Months far from the screen are not built until they are reached.
    expect(
      find.byKey(const Key('edit-day-2024-01-15'), skipOffstage: false),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens on an earlier focus month', (tester) async {
    await _openEditor(tester, _Api([]), focus: DateTime(2025, 3, 12));
    expect(_day('2025-03-12').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('scrolling up reaches periods more than a year back', (
    tester,
  ) async {
    final api = _Api([]);
    await _openEditor(tester, api);
    await tester.scrollUntilVisible(
      _day('2023-03-10'),
      -600,
      scrollable: _months,
    );
    await tester.pumpAndSettle();
    await _tapDay(tester, '2023-03-10');
    expect(_marked(tester, '2023-03-10'), isTrue);
    await _save(tester);
    expect(api.writes, ['replace 2023-03-10..2023-03-14']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the earliest month is January 1900', (tester) async {
    await _openEditor(tester, _Api([]), focus: DateTime(1900, 3, 1));
    await tester.scrollUntilVisible(
      _day('1900-01-01'),
      -600,
      scrollable: _months,
    );
    expect(_day('1900-01-01'), findsOneWidget);
    // Nothing is built before it.
    await tester.drag(_months, const Offset(0, 2000));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('edit-day-1899-12-31'), skipOffstage: false),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a nearby day extends the period and fills the gap', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final api = _Api([_period(1, '2026-10-13')]);
    await _openEditor(tester, api);
    await _tapDay(tester, '2026-10-20');
    expect(_marked(tester, '2026-10-18'), isTrue);
    expect(_marked(tester, '2026-10-20'), isTrue);
    await _save(tester);
    // Only adds days: no symptoms warning.
    expect(find.text('¿Guardar la corrección?'), findsNothing);
    expect(api.writes, ['replace 2026-10-13..2026-10-20']);
    semantics.dispose();
  });

  testWidgets('removing days warns about symptoms before saving', (
    tester,
  ) async {
    final api = _Api([_period(1, '2026-10-13')]);
    await _openEditor(tester, api);
    await _tapDay(tester, '2026-10-17');
    await _save(tester);
    expect(find.text('¿Guardar la corrección?'), findsOneWidget);
    await tester.tap(find.text('Cancelar').last);
    await tester.pumpAndSettle();
    expect(api.writes, isEmpty);
    await _save(tester);
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(api.writes, ['replace 2026-10-13..2026-10-16']);
  });

  testWidgets('filling the days between two periods merges them', (
    tester,
  ) async {
    final api = _Api([
      _period(1, '2026-10-01', 3),
      _period(2, '2026-10-06', 3),
    ]);
    await _openEditor(tester, api);
    await _tapDay(tester, '2026-10-04');
    await _tapDay(tester, '2026-10-05');
    await _save(tester);
    expect(api.writes, ['replace 2026-10-01..2026-10-08']);
    // Periods can no longer overlap.
    expect(api.periods.single.durationDays, 8);
  });

  testWidgets('future days cannot be marked but a period from today runs on', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final api = _Api([]);
    await _openEditor(tester, api);
    await _tapDay(tester, '2026-10-28');
    expect(_marked(tester, '2026-10-28'), isFalse);
    await _tapDay(tester, '2026-10-27');
    expect(_marked(tester, '2026-10-31'), isTrue);
    await _save(tester);
    expect(api.writes, ['replace 2026-10-27..2026-10-31']);
    semantics.dispose();
  });

  testWidgets('a failed save keeps the marks and the retry finishes', (
    tester,
  ) async {
    final api = _Api([])..failNextReplacements = 1;
    final results = await _openEditor(tester, api);
    await _tapDay(tester, '2026-10-05');
    await _save(tester);
    expect(
      find.text('No pudimos guardar los cambios. Intentá de nuevo.'),
      findsOneWidget,
    );
    expect(results, isEmpty);
    await _save(tester);
    expect(api.writes, ['replace 2026-10-05..2026-10-09']);
    expect(results, [true]);
  });

  testWidgets('closing with marked days asks before discarding them', (
    tester,
  ) async {
    final api = _Api([]);
    final results = await _openEditor(tester, api);
    await _tapDay(tester, '2026-10-05');
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    expect(find.text('Tenés cambios sin guardar'), findsOneWidget);
    await tester.tap(find.byKey(const Key('discard-period-changes')));
    await tester.pumpAndSettle();
    expect(results, [false]);
    expect(api.writes, isEmpty);
  });

  testWidgets('the calendar card opens the editor and reloads after saving', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final api = _Api([]);
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCiclaTheme(),
        home: CycleCalendarScreen(
          config: config,
          apiClient: api,
          today: DateTime(2026, 10, 27),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('day-2026-10-12')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('day-period-action')));
    await tester.tap(find.byKey(const Key('day-period-action')));
    await tester.pumpAndSettle();
    await _tapDay(tester, '2026-10-12');
    await _save(tester);
    expect(
      tester.getSemantics(find.byKey(const Key('day-2026-10-14'))).label,
      contains('período registrado'),
    );
    expect(find.text('Período · día 1'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('removing a whole period from its detail closes the detail', (
    tester,
  ) async {
    final api = _Api([_period(1, '2026-10-13', 2)]);
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCiclaTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => PeriodDetailScreen(
                    period: api.periods.single,
                    apiClient: api,
                  ),
                ),
              ),
              child: const Text('Abrir detalle'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir detalle'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Editar período'));
    await tester.pumpAndSettle();
    await _tapDay(tester, '2026-10-14');
    await _tapDay(tester, '2026-10-13');
    await _save(tester);
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(api.writes, ['replace ']);
    expect(find.byType(PeriodDetailScreen), findsNothing);
    expect(find.text('Abrir detalle'), findsOneWidget);
  });
}
