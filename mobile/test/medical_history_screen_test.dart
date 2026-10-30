import 'dart:async';
import 'dart:convert';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/contraception/contraception_screen.dart';
import 'package:cicla_mobile/src/contraception/contraceptive_editor.dart';
import 'package:cicla_mobile/src/history/medical_history_screen.dart';
import 'package:cicla_mobile/src/history/medical_history_summary.dart';
import 'package:cicla_mobile/src/history/period_detail_screen.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/medical_history_test_data.dart';

Future<void> _showHistory(
  WidgetTester tester, {
  double textScale = 1,
  CiclaApiClient? api,
  bool settle = true,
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
      home: MedicalHistoryScreen(apiClient: api ?? _emptyApi()),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
    if (find
        .byKey(const Key('medical-history-load-error'))
        .evaluate()
        .isEmpty) {
      await tester.scrollUntilVisible(
        find.byKey(const Key('medical-history-contraceptive')),
        200,
      );
      await tester.pumpAndSettle();
    }
  }
}

void main() {
  testWidgets('cancelling the current method editor preserves history data', (
    tester,
  ) async {
    final backend = _ContraceptionBackend();
    await _showHistory(tester, api: backend.api);
    await tester.tap(find.byKey(const Key('history-edit-contraceptive')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ContraceptiveEditor>(find.byType(ContraceptiveEditor))
          .current!
          .methodName,
      'Marca A',
    );
    await tester.enterText(
      find.byKey(const Key('contraceptive-name')),
      'Borrador',
    );
    await tester.tap(find.byTooltip('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text('Marca A'), findsOneWidget);
    expect(find.text('Borrador'), findsNothing);
    expect(backend.writes, 0);
    expect(backend.currentReads, 1);
    expect(backend.historyReads, 0);
  });

  for (final explicitNone in [false, true]) {
    testWidgets(
      'choosing a method from history distinguishes no selection from NONE ($explicitNone)',
      (tester) async {
        final backend = _ContraceptionBackend()
          ..current = explicitNone
              ? _selection(code: 'NONE', name: null)
              : null;
        await _showHistory(tester, api: backend.api);
        expect(
          find.descendant(
            of: find.byKey(const Key('history-edit-contraceptive')),
            matching: find.text(explicitNone ? 'Cambiar' : 'Elegir'),
          ),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('history-edit-contraceptive')));
        await tester.pumpAndSettle();
        final editor = tester.widget<ContraceptiveEditor>(
          find.byType(ContraceptiveEditor),
        );
        expect(editor.current?.methodCode, explicitNone ? 'NONE' : null);
        final target = explicitNone ? 'Pastillas' : 'Sin método anticonceptivo';
        await tester.ensureVisible(find.text(target).last);
        await tester.pumpAndSettle();
        await tester.tap(find.text(target).last);
        await tester.pumpAndSettle();
        if (explicitNone) {
          await tester.enterText(
            find.byKey(const Key('contraceptive-name')),
            'Marca B',
          );
        }
        await tester.ensureVisible(find.text('Guardar'));
        await tester.tap(find.text('Guardar'));
        await tester.pumpAndSettle();
        expect(find.byType(MedicalHistoryScreen), findsOneWidget);
        expect(find.text(target), findsOneWidget);
        expect(
          find.text('Todavía no registraste un método anticonceptivo.'),
          findsNothing,
        );
        expect(backend.writes, 1);
        expect(backend.currentReads, 2);
        expect(backend.historyReads, 0);

        // Previous selections are consulted in the existing contraception screen.
        await tester.pumpWidget(
          MaterialApp(
            theme: buildCiclaTheme(),
            home: ContraceptionScreen(apiClient: backend.api),
          ),
        );
        await tester.pumpAndSettle();
        expect(backend.historyReads, 1);
        if (explicitNone) {
          await tester.scrollUntilVisible(
            find.text('Sin método anticonceptivo'),
            120,
          );
          expect(find.text('Sin método anticonceptivo'), findsOneWidget);
          expect(find.text('Marca B'), findsOneWidget);
        } else {
          expect(
            find.text(
              'Acá aparecerán tus métodos anteriores cuando registres un cambio.',
            ),
            findsOneWidget,
          );
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('failed contraceptive save preserves the draft and can retry', (
    tester,
  ) async {
    final backend = _ContraceptionBackend()..failSave = true;
    await _showHistory(tester, api: backend.api);
    await tester.tap(find.byKey(const Key('history-edit-contraceptive')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('contraceptive-name')),
      'Marca B',
    );
    await tester.ensureVisible(find.text('Guardar'));
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.byType(ContraceptiveEditor), findsOneWidget);
    expect(find.text('Marca B'), findsOneWidget);
    expect(
      find.textContaining('No pudimos guardar tu método.'),
      findsOneWidget,
    );
    expect(backend.current!['methodName'], 'Marca A');
    expect(backend.currentReads, 1);
    backend.failSave = false;
    await tester.ensureVisible(find.text('Guardar'));
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.byType(MedicalHistoryScreen), findsOneWidget);
    expect(find.text('Marca B'), findsOneWidget);
    expect(find.text('Marca A'), findsNothing);
    expect(backend.writes, 2);
    expect(backend.currentReads, 2);
    expect(tester.takeException(), isNull);
  });

  for (final textScale in [1.0, 2.0]) {
    testWidgets(
      'each menstruation opens its own period and returns to history at scale $textScale',
      (tester) async {
        final api = _populatedApi();
        await _showHistory(tester, api: api, textScale: textScale);

        for (final id in [4, 3, 2]) {
          final summary = find.byKey(Key('medical-history-menstruation-$id'));
          await tester.scrollUntilVisible(summary, 180);
          await tester.ensureVisible(summary);
          await tester.pumpAndSettle();
          await tester.tap(summary);
          await tester.pumpAndSettle();

          final detail = tester.widget<PeriodDetailScreen>(
            find.byType(PeriodDetailScreen),
          );
          expect(detail.period.id, id);
          expect(detail.period.startDate, '2026-0${id + 4}-30');
          expect(detail.period.durationDays, 5);
          expect(detail.apiClient, same(api));

          await tester.pageBack();
          await tester.pumpAndSettle();
          expect(find.byType(MedicalHistoryScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'shows current method and three menstruations with their own symptoms at scale $textScale',
      (tester) async {
        await _showHistory(tester, api: _populatedApi(), textScale: textScale);
        expect(find.text('Pastillas'), findsOneWidget);
        expect(find.text('Marca A'), findsOneWidget);
        expect(
          find.text('Todavía no registraste un método anticonceptivo.'),
          findsNothing,
        );

        await tester.scrollUntilVisible(
          find.byKey(const Key('medical-history-menstruations')),
          180,
        );
        expect(
          tester
              .widgetList<MedicalHistoryMenstruationSummary>(
                find.byType(MedicalHistoryMenstruationSummary),
              )
              .map((summary) => summary.menstruation.period.id),
          [4, 3, 2],
        );
        expect(find.text('30 de mayo – 3 de junio'), findsNothing);
        expect(
          find.textContaining('Síntoma fuera de menstruación'),
          findsNothing,
        );

        final latest = find.byKey(const Key('medical-history-menstruation-4'));
        expect(
          find.descendant(
            of: latest,
            matching: find.text('30 de agosto – 3 de septiembre'),
          ),
          findsOneWidget,
        );
        // The most frequent symptoms come first.
        expect(
          find.descendant(
            of: latest,
            matching: find.text('5 días · Cansancio, Dolor abdominal'),
          ),
          findsOneWidget,
        );

        for (final id in [4, 3, 2]) {
          final summary = find.byKey(Key('medical-history-menstruation-$id'));
          await tester.ensureVisible(summary);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        final oldest = find.byKey(const Key('medical-history-menstruation-2'));
        expect(
          find.descendant(
            of: oldest,
            matching: find.text('5 días · Sin síntomas'),
          ),
          findsOneWidget,
        );
        expect(find.byType(Scrollable), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'shows absence of registrations without inferring no contraceptive use',
    (tester) async {
      await _showHistory(tester);
      expect(
        find.text('Todavía no registraste un método anticonceptivo.'),
        findsOneWidget,
      );
      expect(find.text('Sin método anticonceptivo'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Todavía no registraste períodos.'),
        150,
      );
      expect(find.byType(MedicalHistoryMenstruationSummary), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('shows explicit NONE as the current registered method', (
    tester,
  ) async {
    await _showHistory(tester, api: _populatedApi(noMethod: true));
    expect(find.text('Sin método anticonceptivo'), findsOneWidget);
    expect(
      find.text('Todavía no registraste un método anticonceptivo.'),
      findsNothing,
    );
    expect(find.text('Marca A'), findsNothing);
  });

  testWidgets('waits for all sources before showing loaded sections', (
    tester,
  ) async {
    final symptoms = Completer<http.Response>();
    final api = _emptyApi(
      respond: (request) => request.url.path == '/api/medical-history/summary'
          ? symptoms.future
          : _emptyResponse(request),
    );
    await _showHistory(tester, api: api, settle: false);
    await tester.pump();
    expect(find.byKey(const Key('medical-history-loading')), findsOneWidget);
    expect(find.byType(MedicalHistorySection), findsNothing);

    symptoms.complete(
      http.Response(
        jsonEncode({
          'currentContraceptive': null,
          'menstruations': [],
          'studies': [],
          'biomarkers': [],
        }),
        200,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('medical-history-loading')), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const Key('medical-history-contraceptive')),
      200,
    );
    expect(
      find.byKey(const Key('medical-history-contraceptive')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'failed source shows retry and a retry loads the complete screen',
    (tester) async {
      var failing = true;
      final api = _emptyApi(
        respond: (request) =>
            failing && request.url.path == '/api/medical-history/summary'
            ? http.Response('', 500)
            : _emptyResponse(request),
      );
      await _showHistory(tester, api: api);
      expect(
        find.text('No pudimos cargar tu historia médica.'),
        findsOneWidget,
      );
      expect(find.byType(MedicalHistorySection), findsNothing);

      failing = false;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('medical-history-load-error')), findsNothing);
      await tester.scrollUntilVisible(
        find.byKey(const Key('medical-history-contraceptive')),
        200,
      );
      expect(
        find.byKey(const Key('medical-history-contraceptive')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('leaving while a request is pending safely discards its result', (
    tester,
  ) async {
    final symptoms = Completer<http.Response>();
    final api = _emptyApi(
      respond: (request) => request.url.path == '/api/symptoms'
          ? symptoms.future
          : _emptyResponse(request),
    );
    await _showHistory(tester, api: api, settle: false);
    await tester.pump();
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    symptoms.complete(http.Response('[]', 200));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  for (final textScale in [1.0, 2.0]) {
    testWidgets(
      'section links sit at the right edge at text scale $textScale',
      (tester) async {
        await _showHistory(tester, textScale: textScale);
        final section = find.byKey(const Key('medical-history-menstruations'));
        final link = find.byKey(const Key('history-all-periods'));
        await tester.scrollUntilVisible(link, 150);
        await tester.ensureVisible(link);
        await tester.pumpAndSettle();
        expect(
          tester.getTopRight(link).dx,
          closeTo(tester.getTopRight(section).dx, 0.5),
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('four sections share one scroll at text scale $textScale', (
      tester,
    ) async {
      await _showHistory(tester, textScale: textScale);

      expect(find.text('Historia médica', skipOffstage: false), findsOneWidget);
      expect(find.byType(Scrollable), findsOneWidget);
      expect(find.byType(TabBar), findsNothing);
      expect(find.text('Otros resultados'), findsNothing);

      for (final section in [
        'medical-history-contraceptive',
        'medical-history-menstruations',
        'medical-history-biomarkers',
        'medical-history-documents',
      ]) {
        await tester.scrollUntilVisible(find.byKey(Key(section)), 150);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(Key(section)));
        expect(tester.takeException(), isNull);
      }
      expect(find.text('ESTUDIOS').hitTestable(), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const Key('medical-history-contraceptive')),
        -150,
      );
      await tester.pumpAndSettle();
      expect(find.text('ANTICONCEPTIVO ACTUAL').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

CiclaApiClient _emptyApi({
  FutureOr<http.Response> Function(http.Request)? respond,
}) => CiclaApiClient(
  config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
  httpClient: MockClient(
    (request) async => (respond ?? _emptyResponse)(request),
  ),
);

Map<String, dynamic> _selection({
  String code = 'PILL',
  String? name = 'Marca A',
}) => {
  'id': 1,
  'patientId': 1,
  'methodCode': code,
  'methodDisplayName': code == 'NONE'
      ? 'Sin método anticonceptivo'
      : 'Pastillas',
  'methodName': name,
  'methodActive': true,
  'selectedAt': '2026-10-01T10:00:00Z',
  'endedAt': null,
  'current': true,
};

class _ContraceptionBackend {
  late final api = _emptyApi(respond: _respond);
  Map<String, dynamic>? current = _selection();
  final previous = <Map<String, dynamic>>[];
  int currentReads = 0;
  int historyReads = 0;
  int writes = 0;
  bool failSave = false;

  http.Response _respond(http.Request request) {
    if (request.method == 'PUT') {
      expect(request.url.path, '/api/contraception/current');
      writes++;
      if (failSave) return http.Response('', 500);
      if (current case final selection?) {
        previous.add({
          ...selection,
          'current': false,
          'endedAt': '2026-10-02T10:00:00Z',
        });
      }
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      current = {
        ..._selection(
          code: body['methodCode'] as String,
          name: body['methodName'] as String?,
        ),
        'id': 1 + previous.length,
      };
      return http.Response(jsonEncode(current), 200);
    }
    expect(request.method, 'GET');
    switch (request.url.path) {
      case '/api/medical-history':
      case '/api/medical-history/summary':
      case '/api/medical-history/studies':
        currentReads++;
        return http.Response(
          jsonEncode(
            medicalHistoryJson(
              currentContraceptive: current,
              periods: const [],
              symptoms: const [],
              analyses: const [],
              otherStudies: const [],
              requestUri: request.url,
            ),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      case '/api/contraception/current':
        currentReads++;
        return http.Response(
          current == null ? '' : jsonEncode(current),
          current == null ? 204 : 200,
        );
      case '/api/contraception/history':
        historyReads++;
        return http.Response(jsonEncode([current, ...previous]), 200);
      case '/api/contraception/methods':
        return http.Response(
          jsonEncode([
            {'code': 'PILL', 'displayName': 'Pastillas'},
            {'code': 'NONE', 'displayName': 'Sin método anticonceptivo'},
          ]),
          200,
        );
      default:
        return _emptyResponse(request);
    }
  }
}

http.Response _emptyResponse(http.Request request) =>
    switch (request.url.path) {
      '/api/contraception/current' => http.Response('', 204),
      '/api/medical-history' ||
      '/api/medical-history/summary' ||
      '/api/medical-history/studies' => http.Response(
        jsonEncode(
          medicalHistoryJson(
            currentContraceptive: null,
            periods: const [],
            symptoms: const [],
            analyses: const [],
            otherStudies: const [],
            requestUri: request.url,
          ),
        ),
        200,
      ),
      _ => http.Response('[]', 200),
    };

CiclaApiClient _populatedApi({bool noMethod = false}) => _emptyApi(
  respond: (request) {
    final Object body;
    switch (request.url.path) {
      case '/api/medical-history':
      case '/api/medical-history/summary':
      case '/api/medical-history/studies':
        final current = {
          'id': 1,
          'patientId': 1,
          'methodCode': noMethod ? 'NONE' : 'PILL',
          'methodDisplayName': noMethod
              ? 'Sin método anticonceptivo'
              : 'Pastillas',
          'methodName': noMethod ? null : 'Marca A',
          'methodActive': true,
          'selectedAt': '2026-10-01T10:00:00Z',
          'endedAt': null,
          'current': true,
        };
        return http.Response(
          jsonEncode(
            medicalHistoryJson(
              currentContraceptive: current,
              periods: [
                for (var id = 1; id <= 4; id++)
                  {
                    'id': id,
                    'patientId': 1,
                    'startDate': '2026-0${id + 4}-30',
                    'durationDays': 5,
                  },
              ],
              symptoms: const [
                {
                  'id': 1,
                  'patientId': 1,
                  'date': '2026-08-30',
                  'symptom': 'Cansancio',
                },
                {
                  'id': 2,
                  'patientId': 1,
                  'date': '2026-08-31',
                  'symptom': 'Cansancio',
                },
                {
                  'id': 3,
                  'patientId': 1,
                  'date': '2026-09-03',
                  'symptom': 'Dolor abdominal',
                },
                {
                  'id': 4,
                  'patientId': 1,
                  'date': '2026-09-04',
                  'symptom': 'Síntoma fuera de menstruación',
                },
                {
                  'id': 5,
                  'patientId': 1,
                  'date': '2026-07-30',
                  'symptom': 'Náuseas',
                },
              ],
              analyses: const [],
              otherStudies: const [],
              requestUri: request.url,
            ),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      case '/api/contraception/current':
        body = {
          'id': 1,
          'patientId': 1,
          'methodCode': noMethod ? 'NONE' : 'PILL',
          'methodDisplayName': noMethod
              ? 'Sin método anticonceptivo'
              : 'Pastillas',
          'methodName': noMethod ? null : 'Marca A',
          'methodActive': true,
          'selectedAt': '2026-10-01T10:00:00Z',
          'endedAt': null,
          'current': true,
        };
      case '/api/periods':
        body = [
          for (var id = 1; id <= 4; id++)
            {
              'id': id,
              'patientId': 1,
              'startDate': '2026-0${id + 4}-30',
              'durationDays': 5,
            },
        ];
      case '/api/symptoms':
        body = [
          {
            'id': 1,
            'patientId': 1,
            'date': '2026-08-30',
            'symptom': 'Cansancio',
          },
          {
            'id': 2,
            'patientId': 1,
            'date': '2026-08-31',
            'symptom': 'Cansancio',
          },
          {
            'id': 3,
            'patientId': 1,
            'date': '2026-09-03',
            'symptom': 'Dolor abdominal',
          },
          {
            'id': 4,
            'patientId': 1,
            'date': '2026-09-04',
            'symptom': 'Síntoma fuera de menstruación',
          },
          {'id': 5, 'patientId': 1, 'date': '2026-07-30', 'symptom': 'Náuseas'},
        ];
      default:
        return _emptyResponse(request);
    }
    return http.Response(
      jsonEncode(body),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  },
);
