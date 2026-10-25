import 'dart:async';
import 'dart:convert';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/contraception/contraception_screen.dart';
import 'package:cicla_mobile/src/contraception/contraceptive_editor.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'contraception_api_test.dart' show selectionJson;

const options = [
  {'code': 'PILL', 'displayName': 'Pastillas'},
  {'code': 'IUD', 'displayName': 'DIU'},
  {'code': 'NONE', 'displayName': 'Sin método anticonceptivo'},
  {'code': 'OTHER', 'displayName': 'Otro'},
];

CiclaApiClient client(Future<http.Response> Function(http.Request) handler) =>
    CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient(handler),
    )..setAccessToken('token');

Future<void> showScreen(WidgetTester tester, Widget screen) async {
  await tester.pumpWidget(MaterialApp(theme: buildCiclaTheme(), home: screen));
  await tester.pumpAndSettle();
}

Future<void> choose(WidgetTester tester, String label) async {
  await tester.tap(find.byType(DropdownButtonFormField<String>));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'previous contraceptive selections are read-only while the current method can change',
    (tester) async {
      final current = selectionJson();
      final previous = selectionJson(
        id: 2,
        name: 'Marca anterior',
        current: false,
      );
      final api = client((request) async {
        expect(request.method, 'GET');
        return switch (request.url.path) {
          '/api/contraception/current' => http.Response(
            jsonEncode(current),
            200,
          ),
          '/api/contraception/history' => http.Response(
            jsonEncode([
              current,
              previous,
              selectionJson(id: 3, code: 'NONE', name: null, current: false),
            ]),
            200,
          ),
          _ => throw StateError('Unexpected request: ${request.url.path}'),
        };
      });
      await showScreen(tester, ContraceptionScreen(apiClient: api));
      expect(find.byTooltip('Cambiar método'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline), findsNothing);
      expect(find.byIcon(Icons.delete_outline_rounded), findsNothing);
      for (final label in [
        'Pastillas - Marca anterior',
        'Sin método anticonceptivo',
      ]) {
        await tester.scrollUntilVisible(find.text(label), 150);
        await tester.ensureVisible(find.text(label));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(find.byType(ContraceptiveEditor), findsNothing);
        expect(find.text('Anticonceptivos'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'empty state lets patient choose NONE and reloads persisted selection',
    (tester) async {
      Map<String, dynamic>? saved;
      var writes = 0;
      final api = client((request) async {
        if (request.method == 'PUT') {
          writes++;
          expect(jsonDecode(request.body), {
            'methodCode': 'NONE',
            'methodName': null,
          });
          saved = selectionJson(code: 'NONE', name: null);
          return http.Response(jsonEncode(saved), 200);
        }
        return switch (request.url.path) {
          '/api/contraception/methods' => http.Response(
            jsonEncode(options),
            200,
          ),
          '/api/contraception/current' => http.Response(
            saved == null ? '' : jsonEncode(saved),
            saved == null ? 204 : 200,
          ),
          '/api/contraception/history' => http.Response(
            jsonEncode(saved == null ? [] : [saved]),
            200,
          ),
          _ => throw StateError('Unexpected request'),
        };
      });
      await showScreen(tester, ContraceptionScreen(apiClient: api));
      expect(find.text('Todavía no elegiste un método'), findsOneWidget);
      await tester.tap(find.text('Elegir método'));
      await tester.pumpAndSettle();
      await choose(tester, 'Sin método anticonceptivo');
      expect(find.byKey(const Key('contraceptive-name')), findsNothing);
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Sin método anticonceptivo'), findsOneWidget);
      expect(find.byTooltip('Cambiar método'), findsOneWidget);
      expect(writes, 1);
    },
  );

  testWidgets('changing only brand retains previous entry in history', (
    tester,
  ) async {
    var saved = selectionJson();
    final previous = selectionJson(current: false);
    var changed = false;
    final api = client((request) async {
      if (request.method == 'PUT') {
        expect(jsonDecode(request.body), {
          'methodCode': 'PILL',
          'methodName': 'Marca B',
        });
        saved = selectionJson(id: 2, name: 'Marca B');
        changed = true;
        return http.Response(jsonEncode(saved), 200);
      }
      return switch (request.url.path) {
        '/api/contraception/methods' => http.Response(jsonEncode(options), 200),
        '/api/contraception/current' => http.Response(jsonEncode(saved), 200),
        '/api/contraception/history' => http.Response(
          jsonEncode([saved, if (changed) previous]),
          200,
        ),
        _ => throw StateError('Unexpected request'),
      };
    });
    await showScreen(tester, ContraceptionScreen(apiClient: api));
    await tester.tap(find.byTooltip('Cambiar método'));
    await tester.pumpAndSettle();
    expect(find.text('Marca A'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '  Marca   B  ');
    await tester.ensureVisible(find.text('Guardar'));
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Marca B'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Pastillas - Marca A'), 120);
    expect(find.text('Pastillas - Marca A'), findsOneWidget);
    expect(changed, isTrue);
  });

  testWidgets('OTHER requires name, cancelling never writes', (tester) async {
    var writes = 0;
    final api = client((request) async {
      if (request.method == 'PUT') writes++;
      return http.Response(jsonEncode(options), 200);
    });
    await showScreen(tester, ContraceptiveEditor(apiClient: api));
    await choose(tester, 'Otro');
    await tester.ensureVisible(find.text('Guardar'));
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Completá el nombre del método.'), findsOneWidget);
    expect(writes, 0);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(writes, 0);
  });

  testWidgets(
    'server field errors preserve draft, retry blocks duplicate submissions',
    (tester) async {
      var writes = 0;
      final pending = Completer<http.Response>();
      final api = client((request) async {
        if (request.method == 'GET') {
          return http.Response(jsonEncode(options), 200);
        }
        writes++;
        if (writes == 1) {
          return http.Response(
            jsonEncode({
              'code': 'VALIDATION_ERROR',
              'message': 'Revisá los datos.',
              'fieldErrors': {'methodName': 'Nombre inválido'},
            }),
            400,
          );
        }
        return pending.future;
      });
      final current = ContraceptiveSelection.fromJson(selectionJson());
      await showScreen(
        tester,
        ContraceptiveEditor(apiClient: api, current: current),
      );
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Nombre inválido'), findsOneWidget);
      expect(find.text('Marca A'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'Marca B');
      await tester.ensureVisible(find.text('Guardar'));
      await tester.tap(find.text('Guardar'));
      await tester.pump();
      expect(find.text('Guardando…'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(
        tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
        isNull,
      );
      expect(writes, 2);
      pending.complete(
        http.Response(jsonEncode(selectionJson(name: 'Marca B')), 200),
      );
      await tester.pumpAndSettle();
    },
  );

  testWidgets('load failure can be retried without saving', (tester) async {
    var fail = true;
    final api = client((request) async {
      if (fail) throw http.ClientException('Offline');
      return http.Response(
        request.url.path.endsWith('/current') ? '' : '[]',
        request.url.path.endsWith('/current') ? 204 : 200,
      );
    });
    await showScreen(tester, ContraceptionScreen(apiClient: api));
    expect(find.text('Reintentar'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Todavía no elegiste un método'), findsOneWidget);
  });
  testWidgets('unavailable method reloads options and preserves name draft', (
    tester,
  ) async {
    var reads = 0;
    final api = client((request) async {
      if (request.method == 'GET') {
        reads++;
        return http.Response(jsonEncode(options), 200);
      }
      return http.Response(
        jsonEncode({
          'code': 'SELECTION_UNAVAILABLE',
          'message': 'Volvé a cargar las opciones.',
          'fieldErrors': {},
        }),
        404,
      );
    });
    await showScreen(
      tester,
      ContraceptiveEditor(
        apiClient: api,
        current: ContraceptiveSelection.fromJson(selectionJson()),
      ),
    );
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Marca A'), findsOneWidget);
    await tester.ensureVisible(find.text('Actualizar opciones'));
    await tester.tap(find.text('Actualizar opciones'));
    await tester.pumpAndSettle();
    expect(reads, 2);
    expect(find.text('Marca A'), findsOneWidget);
  });

  testWidgets('editor fits narrow screens with enlarged text', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = client((_) async => http.Response(jsonEncode(options), 200));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCiclaTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.8)),
          child: child!,
        ),
        home: ContraceptiveEditor(
          apiClient: api,
          current: ContraceptiveSelection.fromJson(selectionJson()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Guardar'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
  });
}
