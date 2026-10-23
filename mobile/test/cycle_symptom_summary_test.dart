import 'dart:convert';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/cycles/cycle_detail_screen.dart';
import 'package:cicla_mobile/src/cycles/cycle_review_calendar.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const config = AppConfig(apiBaseUrl: 'http://localhost:8080');

Map<String, dynamic> summary({
  String start = '2026-09-01',
  String? end = '2026-09-30',
  String through = '2026-09-30',
}) => {
  'startDate': start,
  'endDate': end,
  'throughDate': through,
  'symptoms': [
    {'id': 1, 'patientId': 1, 'date': start, 'symptom': 'Cansancio'},
  ],
  'frequencies': [
    {'symptom': 'Cansancio', 'days': 4},
    {'symptom': 'Dolor de cabeza', 'days': 3},
    {'symptom': 'Náuseas', 'days': 2},
    {'symptom': 'Dolor abdominal', 'days': 1},
  ],
};

Future<void> showCycle(
  WidgetTester tester,
  CiclaApiClient api, {
  double scale = 1,
  bool current = false,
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
      home: CycleDetailScreen(
        apiClient: api,
        start: DateTime(2026, current ? 10 : 9, 1),
        end: DateTime(2026, current ? 10 : 9, current ? 21 : 30),
        isCurrent: current,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> reveal(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

void main() {
  test(
    'API requests only a cycle start and retains server ranking and boundaries',
    () async {
      final api = CiclaApiClient(
        config: config,
        httpClient: MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.path, '/api/cycles/2026-09-01/symptoms');
          expect(request.url.queryParameters, isEmpty);
          expect(request.headers['Authorization'], 'Bearer same-token');
          return http.Response(jsonEncode(summary()), 200);
        }),
      )..setAccessToken('same-token');
      final result = await api.getCycleSymptoms(DateTime(2026, 9, 1));
      expect(result.startDate, '2026-09-01');
      expect(result.endDate, '2026-09-30');
      expect(result.throughDate, '2026-09-30');
      expect(result.frequencies.map((frequency) => frequency.days), [
        4,
        3,
        2,
        1,
      ]);
      expect(result.symptoms.single.id, 1);
      expect(result.isCurrent, isFalse);
    },
  );

  test(
    'only an actual 401 expires the session for cycle summary failures',
    () async {
      for (final status in [400, 404, 500, 401]) {
        final api = CiclaApiClient(
          config: config,
          httpClient: MockClient((_) async => http.Response('', status)),
        )..setAccessToken('token');
        var expirations = 0;
        api.onSessionExpired = () => expirations++;
        await expectLater(
          api.getCycleSymptoms(DateTime(2026, 9, 1)),
          throwsA(isA<CiclaApiException>()),
        );
        expect(expirations, status == 401 ? 1 : 0);
      }
    },
  );

  testWidgets(
    'detail uses scoped symptoms and server frequencies with progressive disclosure',
    (tester) async {
      final requests = <String>[];
      final api = CiclaApiClient(
        config: config,
        httpClient: MockClient((request) async {
          requests.add(request.url.path);
          if (request.url.path == '/api/periods') {
            return http.Response('[]', 200);
          }
          expect(request.url.path, '/api/cycles/2026-09-01/symptoms');
          return http.Response(jsonEncode(summary()), 200);
        }),
      );
      await showCycle(tester, api, scale: 1.8);
      expect(requests, isNot(contains('/api/symptoms')));
      await reveal(tester, find.byKey(const Key('cycle-symptom-frequencies')));
      final card = find.byKey(const Key('cycle-symptom-frequencies'));
      expect(
        find.descendant(of: card, matching: find.text('Cansancio')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('4 días')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('Dolor abdominal')),
        findsNothing,
      );
      await reveal(tester, find.byKey(const Key('toggle-cycle-frequencies')));
      await tester.tap(find.byKey(const Key('toggle-cycle-frequencies')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: card, matching: find.text('Dolor abdominal')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('1 día')),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Ver menos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ver menos'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: card, matching: find.text('Dolor abdominal')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'current cycle follows the server observation date without inventing a finish',
    (tester) async {
      final data = summary(
        start: '2026-10-01',
        end: null,
        through: '2026-10-22',
      );
      final api = CiclaApiClient(
        config: config,
        httpClient: MockClient(
          (request) async => request.url.path == '/api/periods'
              ? http.Response('[]', 200)
              : http.Response(jsonEncode(data), 200),
        ),
      );
      await showCycle(tester, api, current: true);
      expect(find.text('Ciclo actual'), findsOneWidget);
      expect(find.text('En curso · Día 22'), findsOneWidget);
      final calendar = tester.widget<CycleReviewCalendar>(
        find.byType(CycleReviewCalendar),
      );
      expect(calendar.end, DateTime(2026, 10, 22));
      expect(calendar.selected, DateTime(2026, 10, 22));
    },
  );

  testWidgets('summary has explicit empty state and retries request errors', (
    tester,
  ) async {
    var fail = true;
    final data = summary()
      ..['symptoms'] = []
      ..['frequencies'] = [];
    final api = CiclaApiClient(
      config: config,
      httpClient: MockClient((request) async {
        if (request.url.path == '/api/periods') return http.Response('[]', 200);
        return fail
            ? http.Response('', 500)
            : http.Response(jsonEncode(data), 200);
      }),
    );
    await showCycle(tester, api);
    expect(
      find.text('No pudimos cargar los registros de este ciclo.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('cycle-symptom-frequencies')), findsNothing);
    fail = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    await reveal(tester, find.byKey(const Key('cycle-symptom-frequencies')));
    expect(find.text('No registraste síntomas en este ciclo.'), findsOneWidget);
  });
}
