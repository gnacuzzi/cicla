import 'dart:async';
import 'dart:convert';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/cycles/recent_cycles_section.dart';
import 'package:cicla_mobile/src/cycles/cycle_review_calendar.dart';
import 'package:cicla_mobile/src/home/cicla_shell.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const config = AppConfig(apiBaseUrl: 'http://localhost:8080');
const initialCycles = [
  CompletedCycle(startDate: '2026-09-01', endDate: '2026-09-30'),
  CompletedCycle(startDate: '2026-08-01', endDate: '2026-08-31'),
  CompletedCycle(startDate: '2026-07-01', endDate: '2026-07-31'),
];

class _Api extends CiclaApiClient {
  _Api() : super(config: config);
  List<CompletedCycle> cycles = initialCycles;
  List<CompletedCycle>? afterCreate;
  List<CompletedCycle>? afterUpdate;
  List<CompletedCycle>? afterDelete;
  bool failCycles = false;
  int cycleReads = 0;
  bool failSymptoms = false;
  List<SymptomRegistration> symptoms = [];
  Completer<List<CompletedCycle>>? firstRead;
  List<PeriodRegistration> periods = [
    const PeriodRegistration(id: 1, patientId: 1, startDate: '2026-10-01'),
    const PeriodRegistration(id: 2, patientId: 1, startDate: '2026-09-01'),
    const PeriodRegistration(id: 3, patientId: 1, startDate: '2026-08-01'),
    const PeriodRegistration(id: 4, patientId: 1, startDate: '2026-07-01'),
  ];

  @override
  Future<List<CompletedCycle>> getRecentCompletedCycles() async {
    cycleReads++;
    if (cycleReads == 1 && firstRead != null) return firstRead!.future;
    if (failCycles) throw const CiclaApiException('Unavailable');
    return cycles;
  }

  @override
  Future<CycleSymptomSummary> getCycleSymptoms(DateTime startDate) async {
    if (failSymptoms) throw const CiclaApiException('Unavailable');
    final start = startDate.toIso8601String().substring(0, 10);
    final matching = cycles.where((cycle) => cycle.startDate == start).toList();
    final end = matching.isEmpty ? null : matching.first.endDate;
    final through = end ?? '2026-10-21';
    return CycleSymptomSummary(
      startDate: start,
      endDate: end,
      throughDate: through,
      symptoms: symptoms
          .where(
            (record) =>
                record.date.compareTo(start) >= 0 &&
                record.date.compareTo(through) <= 0,
          )
          .toList(),
      frequencies: const [],
    );
  }

  @override
  Future<List<PeriodRegistration>> getPeriods() async => periods;
  @override
  Future<List<SymptomRegistration>> getSymptoms([DateTime? date]) async {
    if (failSymptoms) throw const CiclaApiException('Unavailable');
    return symptoms;
  }

  @override
  Future<PeriodRegistration> createPeriod(DateTime date) async {
    final period = PeriodRegistration(
      id: 5,
      patientId: 1,
      startDate: date.toIso8601String().split('T').first,
    );
    periods = [period, ...periods];
    cycles = afterCreate ?? cycles;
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
    cycles = afterUpdate ?? cycles;
    return period;
  }

  @override
  Future<void> deletePeriod(int id) async {
    periods = periods.where((period) => period.id != id).toList();
    cycles = afterDelete ?? cycles;
  }
}

Future<void> _show(
  WidgetTester tester,
  Widget page, {
  double scale = 1,
  bool settle = true,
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
  if (settle) await tester.pumpAndSettle();
}

Widget _section(_Api api, {int revision = 0}) => Scaffold(
  body: SingleChildScrollView(
    padding: const EdgeInsets.all(24),
    child: RecentCyclesSection(apiClient: api, revision: revision),
  ),
);

/// Signed-in app: recent cycles live in Inicio, registration in Calendario.
Widget _app(_Api api) => CiclaShell(
  config: config,
  apiClient: api,
  firstName: 'Ana',
  profile: const SizedBox(),
  today: DateTime(2026, 10, 21),
);

Future<void> _openTab(WidgetTester tester, String tab) async {
  await tester.tap(find.byKey(Key('tab-$tab')));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _scrollToCycles(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.byKey(const Key('recent-cycles-section')),
    250,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

void main() {
  test('API uses authenticated recent cycles endpoint and preserves server ranges and order', () async {
    final api = CiclaApiClient(
      config: config,
      httpClient: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/cycles/recent');
        expect(request.url.queryParameters, isEmpty);
        expect(request.headers['Authorization'], 'Bearer token');
        return http.Response(
          jsonEncode([
            {'startDate': '2026-09-01', 'endDate': '2026-09-30'},
            {'startDate': '2026-08-01', 'endDate': '2026-08-31'},
          ]),
          200,
        );
      }),
    )..setAccessToken('token');
    final cycles = await api.getRecentCompletedCycles();
    expect(cycles.map((cycle) => cycle.startDate), [
      '2026-09-01',
      '2026-08-01',
    ]);
    expect(cycles.first.start, DateTime(2026, 9, 1));
    expect(cycles.first.end, DateTime(2026, 9, 30));
  });

  test(
    'API distinguishes empty data, request failures and expired sessions',
    () async {
      for (final status in [200, 404, 500, 401]) {
        var expirations = 0;
        final api = CiclaApiClient(
          config: config,
          httpClient: MockClient(
            (_) async => http.Response(status == 200 ? '[]' : '', status),
          ),
        )..setAccessToken('token');
        api.onSessionExpired = () => expirations++;
        if (status == 200) {
          expect(await api.getRecentCompletedCycles(), isEmpty);
        } else {
          await expectLater(
            api.getRecentCompletedCycles(),
            throwsA(isA<CiclaApiException>()),
          );
        }
        expect(expirations, status == 401 ? 1 : 0);
      }
    },
  );

  testWidgets('opens the selected cycle and reviews only its inclusive days', (
    tester,
  ) async {
    final api = _Api()
      ..cycles = [
        const CompletedCycle(startDate: '2026-09-30', endDate: '2026-10-02'),
      ]
      ..periods = [
        const PeriodRegistration(
          id: 9,
          patientId: 1,
          startDate: '2026-09-30',
          durationDays: 2,
        ),
      ]
      ..symptoms = [
        const SymptomRegistration(
          id: 1,
          patientId: 1,
          date: '2026-09-30',
          symptom: 'Cansancio',
        ),
        const SymptomRegistration(
          id: 2,
          patientId: 1,
          date: '2026-10-02',
          symptom: 'Dolor de cabeza',
        ),
        const SymptomRegistration(
          id: 3,
          patientId: 1,
          date: '2026-09-29',
          symptom: 'Fuera del ciclo anterior',
        ),
        const SymptomRegistration(
          id: 4,
          patientId: 1,
          date: '2026-10-03',
          symptom: 'Fuera del ciclo siguiente',
        ),
      ];
    await _show(tester, _section(api), scale: 1.8);
    await _tap(tester, find.text('Ver detalle'));
    expect(find.text('Ciclo'), findsOneWidget);
    expect(find.text('3 días'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Cansancio'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Cansancio'), findsOneWidget);
    await _tap(tester, find.byTooltip('Mes siguiente del ciclo'));
    await _tap(tester, find.byKey(const Key('cycle-day-2026-10-02')));
    await tester.scrollUntilVisible(
      find.text('Dolor de cabeza'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Dolor de cabeza'), findsOneWidget);
    expect(find.text('Fuera del ciclo anterior'), findsNothing);
    expect(find.text('Fuera del ciclo siguiente'), findsNothing);
    expect(
      tester
          .widget<InkWell>(find.byKey(const Key('cycle-day-2026-10-03')))
          .onTap,
      isNull,
    );
    expect(find.byKey(const Key('cycle-symptoms-2026-10-03')), findsNothing);
    expect(find.byKey(const Key('cycle-symptoms-2026-10-02')), findsOneWidget);
    expect(find.byKey(const Key('cycle-boundary-2026-10-02')), findsNothing);
    expect(find.text('Fin'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Tus últimos ciclos'), findsOneWidget);
  });

  testWidgets(
    'cycle detail retries failed symptom loading without losing dates',
    (tester) async {
      final api = _Api()..failSymptoms = true;
      await _show(tester, _section(api));
      await _tap(tester, find.byKey(const Key('recent-cycle-2026-09-01')));
      expect(
        find.text('No pudimos cargar los registros de este ciclo.'),
        findsOneWidget,
      );
      expect(find.text('30 días'), findsOneWidget);
      api.failSymptoms = false;
      await _tap(tester, find.text('Reintentar'));
      expect(
        find.text('No pudimos cargar los registros de este ciclo.'),
        findsNothing,
      );
      expect(find.byKey(const Key('cycle-day-2026-09-01')), findsOneWidget);
      expect(find.text('No registraste síntomas este día.'), findsWidgets);
    },
  );

  testWidgets(
    'calendar supports year boundaries and many symptoms on one day',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final api = _Api()
        ..cycles = [
          const CompletedCycle(startDate: '2026-12-31', endDate: '2027-01-02'),
        ]
        ..periods = [
          const PeriodRegistration(
            id: 10,
            patientId: 1,
            startDate: '2026-12-31',
            durationDays: 5,
          ),
        ]
        ..symptoms = [
          for (var index = 0; index < 20; index++)
            SymptomRegistration(
              id: index,
              patientId: 1,
              date: '2027-01-01',
              symptom: 'Síntoma $index',
            ),
        ];
      await _show(tester, _section(api));
      await _tap(tester, find.text('Ver detalle'));
      expect(
        find.bySemanticsLabel('31 de diciembre de 2026, período'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is IconButton &&
                    widget.tooltip == 'Mes anterior del ciclo',
              ),
            )
            .onPressed,
        isNull,
      );
      await _tap(tester, find.byTooltip('Mes siguiente del ciclo'));
      expect(
        find.bySemanticsLabel('1 de enero de 2027, período, con síntomas'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is IconButton &&
                    widget.tooltip == 'Mes siguiente del ciclo',
              ),
            )
            .onPressed,
        isNull,
      );
      await _tap(tester, find.byKey(const Key('cycle-day-2027-01-01')));
      await tester.scrollUntilVisible(
        find.text('Síntoma 19'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Síntoma 19'), findsOneWidget);
      expect(
        find.byKey(const Key('cycle-symptoms-2027-01-01')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('cycle-symptoms-2027-01-02')), findsNothing);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );

  testWidgets('one-day cycle uses a compact heading without boundary labels', (
    tester,
  ) async {
    final api = _Api()
      ..cycles = [
        const CompletedCycle(startDate: '2026-10-01', endDate: '2026-10-01'),
      ];
    await _show(tester, _section(api), scale: 1.8);
    await _tap(tester, find.text('Ver detalle'));
    expect(find.text('Inicio\nFin'), findsNothing);
    expect(find.text('1 oct – 1 oct 2026'), findsOneWidget);
    expect(find.byKey(const Key('cycle-boundary-2026-10-01')), findsNothing);
    expect(find.text('1 día'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'current cycle uses latest non-future period and has no finish date',
    (tester) async {
      final api = _Api()
        ..periods = [
          const PeriodRegistration(
            id: 6,
            patientId: 1,
            startDate: '2026-10-26',
          ),
          const PeriodRegistration(
            id: 2,
            patientId: 1,
            startDate: '2026-09-01',
          ),
          const PeriodRegistration(
            id: 1,
            patientId: 1,
            startDate: '2026-10-01',
          ),
        ];
      await _show(tester, _app(api));
      await _scrollToCycles(tester);
      final current = find.byKey(const Key('current-cycle'));
      expect(current, findsOneWidget);
      expect(
        find.descendant(of: current, matching: find.text('Ciclo actual')),
        findsNothing,
      );
      expect(
        find.descendant(of: current, matching: find.text('En curso')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: current,
          matching: find.text('1 de octubre de 2026'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: current, matching: find.text('Fin')),
        findsNothing,
      );
      expect(find.byKey(const Key('recent-cycle-2026-09-01')), findsOneWidget);
      expect(find.byKey(const Key('recent-cycle-2026-08-01')), findsOneWidget);
      expect(find.byKey(const Key('recent-cycle-2026-07-01')), findsNothing);
      expect(
        tester.getTopLeft(current).dy,
        greaterThan(tester.getBottomLeft(find.text('Tus últimos ciclos')).dy),
      );
      await _tap(tester, current);
      expect(find.text('Desde el 1 de octubre de 2026'), findsOneWidget);
      expect(find.text('En curso · Día 21'), findsOneWidget);
      expect(find.text('Tocá un día para ver tus síntomas.'), findsNothing);
      final selected = tester.widget<CycleReviewCalendar>(
        find.byType(CycleReviewCalendar),
      );
      expect(selected.selected, DateTime(2026, 10, 21));
      expect(selected.end, DateTime(2026, 10, 21));
      expect(
        tester
            .widget<InkWell>(find.byKey(const Key('cycle-day-2026-10-22')))
            .onTap,
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'no current cycle is fabricated without a past or present period',
    (tester) async {
      final api = _Api()
        ..periods = [
          const PeriodRegistration(
            id: 6,
            patientId: 1,
            startDate: '2026-10-26',
          ),
        ]
        ..cycles = [];
      await _show(tester, _app(api));
      await _scrollToCycles(tester);
      expect(find.byKey(const Key('current-cycle')), findsNothing);
      expect(find.byKey(const Key('recent-cycles-empty')), findsOneWidget);
    },
  );

  for (final count in [0, 1, 2, 3]) {
    testWidgets(
      'shows exactly $count available completed cycles without filling missing dates',
      (tester) async {
        final api = _Api()..cycles = initialCycles.take(count).toList();
        await _show(tester, _section(api));
        final cards = find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.key is ValueKey<String> &&
              (widget.key! as ValueKey<String>).value.startsWith(
                'recent-cycle-',
              ),
        );
        expect(cards, findsNWidgets(count));
        if (count == 0) {
          expect(
            find.text('Todavía no tenés ciclos completos registrados.'),
            findsOneWidget,
          );
        } else {
          expect(find.byKey(const Key('recent-cycles-empty')), findsNothing);
          expect(
            find.descendant(
              of: find.byKey(const Key('recent-cycle-2026-09-01')),
              matching: find.text('30 de septiembre de 2026'),
            ),
            findsOneWidget,
          );
        }
        expect(api.cycleReads, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('loading remains distinct from empty state and large text fits', (
    tester,
  ) async {
    final api = _Api()..firstRead = Completer<List<CompletedCycle>>();
    await _show(tester, _section(api), scale: 1.8, settle: false);
    expect(find.text('Cargando tus ciclos…'), findsOneWidget);
    expect(find.byKey(const Key('recent-cycles-empty')), findsNothing);
    api.firstRead!.complete(initialCycles);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('recent-cycle-2026-09-01')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a newer refresh wins over a delayed old response', (
    tester,
  ) async {
    final api = _Api()..firstRead = Completer<List<CompletedCycle>>();
    await _show(tester, _section(api), settle: false);
    api.cycles = [
      const CompletedCycle(startDate: '2026-10-01', endDate: '2026-10-20'),
    ];
    await _show(tester, _section(api, revision: 1));
    api.firstRead!.complete(initialCycles);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('recent-cycle-2026-10-01')), findsOneWidget);
    expect(find.byKey(const Key('recent-cycle-2026-09-01')), findsNothing);
  });

  testWidgets(
    'cycle load failure can retry and does not disable period registration',
    (tester) async {
      final api = _Api()..failCycles = true;
      await _show(tester, _app(api));
      await _scrollToCycles(tester);
      expect(find.text('No pudimos cargar tus ciclos.'), findsOneWidget);
      expect(find.byKey(const Key('recent-cycles-empty')), findsNothing);
      api.failCycles = false;
      await _tap(tester, find.byKey(const Key('retry-recent-cycles')));
      expect(find.byKey(const Key('recent-cycle-2026-09-01')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Registrar período'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Registrar período'),
      );
      expect(button.onPressed, isNotNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'registering a new period refreshes completed cycles from the server',
    (tester) async {
      final api = _Api()
        ..afterCreate = [
          const CompletedCycle(startDate: '2026-10-01', endDate: '2026-10-20'),
          ...initialCycles.take(2),
        ];
      await _show(tester, _app(api));
      await _scrollToCycles(tester);
      final reads = api.cycleReads;
      await tester.scrollUntilVisible(
        find.text('Registrar período'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await _tap(tester, find.text('Registrar período'));
      await _tap(tester, find.text('Aceptar'));
      await _tap(tester, find.text('Confirmar inicio'));
      await _openTab(tester, 'inicio');
      await _scrollToCycles(tester);
      expect(api.cycleReads, greaterThan(reads));
      expect(find.byKey(const Key('recent-cycle-2026-10-01')), findsOneWidget);
      expect(find.byKey(const Key('recent-cycle-2026-07-01')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'editing and deleting periods through history refreshes cycle dates',
    (tester) async {
      final api = _Api()
        ..afterUpdate = [
          const CompletedCycle(startDate: '2026-09-02', endDate: '2026-09-30'),
          const CompletedCycle(startDate: '2026-08-01', endDate: '2026-09-01'),
          initialCycles.last,
        ]
        ..afterDelete = [
          const CompletedCycle(startDate: '2026-08-01', endDate: '2026-09-30'),
          initialCycles.last,
        ];
      await _show(tester, _app(api));
      await _openTab(tester, 'calendario');
      await _tap(tester, find.byTooltip('Historial de períodos'));
      await _tap(tester, find.byKey(const Key('history-period-2')));
      await _tap(tester, find.byTooltip('Editar período'));
      await _tap(tester, find.byKey(const Key('period-edit-start')));
      await _tap(tester, find.byKey(const Key('picker-day-2026-09-02')));
      await _tap(tester, find.text('Aceptar'));
      await _tap(tester, find.text('Guardar'));
      await _tap(tester, find.text('Confirmar'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _openTab(tester, 'inicio');
      await _scrollToCycles(tester);
      expect(find.byKey(const Key('recent-cycle-2026-09-02')), findsOneWidget);
      expect(find.byKey(const Key('recent-cycle-2026-09-01')), findsNothing);
      await _openTab(tester, 'calendario');
      await _tap(tester, find.byTooltip('Historial de períodos'));
      await _tap(tester, find.byKey(const Key('history-period-2')));
      await _tap(tester, find.text('Eliminar período'));
      await _tap(tester, find.text('Eliminar'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _openTab(tester, 'inicio');
      await _scrollToCycles(tester);
      expect(find.byKey(const Key('recent-cycle-2026-09-02')), findsNothing);
      expect(find.byKey(const Key('recent-cycle-2026-08-01')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'editing a start directly in the calendar also refreshes completed cycles',
    (tester) async {
      final api = _Api()
        ..afterUpdate = [
          const CompletedCycle(startDate: '2026-09-01', endDate: '2026-10-01'),
          ...initialCycles.skip(1),
        ];
      await _show(tester, _app(api));
      await _openTab(tester, 'calendario');
      await _tap(tester, find.byKey(const Key('day-2026-10-02')));
      await _tap(tester, find.byKey(const Key('day-period-action')));
      await _tap(tester, find.byTooltip('Editar período'));
      await _tap(tester, find.byKey(const Key('period-edit-start')));
      await _tap(tester, find.byKey(const Key('picker-day-2026-10-02')));
      await _tap(tester, find.text('Aceptar'));
      await _tap(tester, find.text('Guardar'));
      await _tap(tester, find.text('Confirmar'));
      await _openTab(tester, 'inicio');
      await _scrollToCycles(tester);
      expect(
        find.descendant(
          of: find.byKey(const Key('recent-cycle-2026-09-01')),
          matching: find.text('1 de octubre de 2026'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
