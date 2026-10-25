import 'dart:async';
import 'dart:convert';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/history/medical_history_screen.dart';
import 'package:cicla_mobile/src/history/medical_history_summary.dart';
import 'package:cicla_mobile/src/history/period_detail_screen.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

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
  for (final textScale in [1.0, 2.0]) {
    testWidgets(
      'each menstruation opens its own period and returns to history at scale $textScale',
      (tester) async {
        final api = _populatedApi();
        await _showHistory(tester, api: api, textScale: textScale);

        for (final id in [4, 3, 2]) {
          final summary = find.byKey(Key('medical-history-menstruation-$id'));
          await tester.scrollUntilVisible(summary, 180);
          final start = find.descendant(
            of: summary,
            matching: find.textContaining('Inicio:'),
          );
          await tester.ensureVisible(start);
          await tester.pumpAndSettle();
          await tester.tap(start);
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
        expect(find.text('Inicio: 30 may 2026'), findsNothing);
        expect(find.text('Síntoma fuera de menstruación'), findsNothing);

        final latest = find.byKey(const Key('medical-history-menstruation-4'));
        expect(
          find.descendant(
            of: latest,
            matching: find.text('Inicio: 30 ago 2026'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: latest, matching: find.text('Fin: 3 sep 2026')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: latest, matching: find.text('Cansancio')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: latest, matching: find.text('2 días')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: latest, matching: find.text('Dolor abdominal')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: latest, matching: find.text('1 día')),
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
            matching: find.text(
              'No registraste síntomas durante esta menstruación.',
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.text('No registraste síntomas en este ciclo.'),
          findsNothing,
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
        find.text('Todavía no registraste menstruaciones.'),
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
      respond: (request) => request.url.path == '/api/symptoms'
          ? symptoms.future
          : _emptyResponse(request),
    );
    await _showHistory(tester, api: api, settle: false);
    await tester.pump();
    expect(find.byKey(const Key('medical-history-loading')), findsOneWidget);
    expect(find.byType(MedicalHistorySection), findsNothing);
    expect(
      tester
          .widget<IconButton>(find.byKey(const Key('refresh-medical-history')))
          .onPressed,
      isNull,
    );

    symptoms.complete(http.Response('[]', 200));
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
        respond: (request) => failing && request.url.path == '/api/symptoms'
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
    testWidgets('four sections share one scroll at text scale $textScale', (
      tester,
    ) async {
      await _showHistory(tester, textScale: textScale);

      expect(find.text('Historia médica'), findsOneWidget);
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
      expect(find.text('PDFs cargados').hitTestable(), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const Key('medical-history-contraceptive')),
        -150,
      );
      await tester.pumpAndSettle();
      expect(find.text('Anticonceptivo actual').hitTestable(), findsOneWidget);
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

http.Response _emptyResponse(http.Request request) =>
    request.url.path == '/api/contraception/current'
    ? http.Response('', 204)
    : http.Response('[]', 200);

CiclaApiClient _populatedApi({bool noMethod = false}) => _emptyApi(
  respond: (request) {
    final Object body;
    switch (request.url.path) {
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
