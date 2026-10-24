import 'dart:async';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/history/medical_history_screen.dart';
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
  if (settle) await tester.pumpAndSettle();
}

void main() {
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
