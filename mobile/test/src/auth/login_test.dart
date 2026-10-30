import 'dart:async';
import 'dart:convert';

import 'package:cicla_mobile/main.dart';
import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/auth/login_screen.dart';
import 'package:cicla_mobile/src/auth/session_store.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const config = AppConfig(apiBaseUrl: 'http://localhost:8080');
final token = 'a' * 43;
const patient = {
  'id': 42,
  'firstName': 'Ana',
  'lastName': 'Pérez',
  'email': 'ana@example.com',
  'birthDate': '2000-03-15',
  'status': 'VERIFIED',
};
String response(DateTime expires) => jsonEncode({
  'accessToken': token,
  'tokenType': 'Bearer',
  'expiresAt': expires.toUtc().toIso8601String(),
  'patient': patient,
});
String me(DateTime expires) => jsonEncode({
  'expiresAt': expires.toUtc().toIso8601String(),
  'patient': patient,
});
String error(
  String code,
  String message, [
  Map<String, String> fields = const {},
]) => jsonEncode({'code': code, 'message': message, 'fieldErrors': fields});
CiclaApiClient api(Future<http.Response> Function(http.Request) handler) =>
    CiclaApiClient(config: config, httpClient: MockClient(handler));
Future<void> fill(
  WidgetTester tester, {
  String email = 'ana@example.com',
  String password = '  Luna sobre el rio 42!  ',
}) async {
  await tester.enterText(find.byKey(const Key('login-email')), email);
  await tester.enterText(find.byKey(const Key('login-password')), password);
}

Future<void> submit(WidgetTester tester) async {
  await tester.ensureVisible(
    find.widgetWithText(FilledButton, 'Iniciar sesión'),
  );
  await tester.tap(find.widgetWithText(FilledButton, 'Iniciar sesión'));
  await tester.pump();
}

Future<void> screen(
  WidgetTester tester,
  CiclaApiClient client, {
  Future<void> Function(AuthSession)? signedIn,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildCiclaTheme(),
      home: LoginScreen(
        apiClient: client,
        onSignedIn: signedIn ?? (_) async {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'required, invalid email and over-limit values never reach server',
    (tester) async {
      var calls = 0;
      await screen(
        tester,
        api((_) async {
          calls++;
          return http.Response('{}', 500);
        }),
      );
      await submit(tester);
      await tester.pumpAndSettle();
      expect(find.text('Debés completar el email.'), findsOneWidget);
      expect(find.text('Debés completar la contraseña.'), findsOneWidget);
      await fill(tester, email: 'wrong', password: 'x' * 129);
      await submit(tester);
      await tester.pumpAndSettle();
      expect(find.text('Ingresá un email válido.'), findsOneWidget);
      expect(
        find.text('La contraseña no puede superar los 128 caracteres.'),
        findsOneWidget,
      );
      await fill(tester, email: '${'a' * 250}@example.com');
      await submit(tester);
      await tester.pumpAndSettle();
      expect(find.text('El email es demasiado largo.'), findsOneWidget);
      expect(calls, 0);
    },
  );

  testWidgets(
    'visibility toggles and login normalizes email without trimming password',
    (tester) async {
      AuthSession? session;
      final expires = DateTime.now().add(const Duration(days: 30));
      await screen(
        tester,
        api((request) async {
          expect(request.url.path, '/api/auth/login');
          expect(jsonDecode(request.body), {
            'email': 'ana@example.com',
            'password': '  Luna sobre el rio 42!  ',
          });
          expect(request.headers['Authorization'], isNull);
          return http.Response(response(expires), 200);
        }),
        signedIn: (value) async {
          session = value;
        },
      );
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: find.byKey(const Key('login-password')),
                matching: find.byType(EditableText),
              ),
            )
            .obscureText,
        isTrue,
      );
      await tester.tap(find.byTooltip('Mostrar contraseña'));
      await tester.pump();
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: find.byKey(const Key('login-password')),
                matching: find.byType(EditableText),
              ),
            )
            .obscureText,
        isFalse,
      );
      await tester.tap(find.byTooltip('Ocultar contraseña'));
      await tester.pump();
      await fill(tester, email: ' ANA@EXAMPLE.COM ');
      await submit(tester);
      await tester.pumpAndSettle();
      expect(session!.patient.id, 42);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('login-password')))
            .controller!
            .text,
        isEmpty,
      );
    },
  );

  testWidgets('one pending login disables submission', (tester) async {
    final pending = Completer<http.Response>();
    var calls = 0;
    await screen(
      tester,
      api((_) {
        calls++;
        return pending.future;
      }),
    );
    await fill(tester);
    await submit(tester);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Ingresando…'),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('Ingresando…'));
    await tester.pump();
    expect(calls, 1);
    pending.complete(
      http.Response(
        error(
          'INVALID_CREDENTIALS',
          'El email o la contraseña son incorrectos.',
        ),
        401,
      ),
    );
    await tester.pumpAndSettle();
  });

  testWidgets(
    'network, invalid credentials and rate limits preserve form and permit retries',
    (tester) async {
      var calls = 0;
      await screen(
        tester,
        api((_) async {
          calls++;
          if (calls == 1) throw Exception('offline');
          return http.Response(
            calls == 2
                ? error(
                    'INVALID_CREDENTIALS',
                    'El email o la contraseña son incorrectos.',
                  )
                : error('RATE_LIMITED', 'Esperá unos minutos.'),
            calls == 2 ? 401 : 429,
          );
        }),
      );
      await fill(tester);
      await submit(tester);
      await tester.pumpAndSettle();
      expect(find.textContaining('Revisá tu conexión'), findsOneWidget);
      await submit(tester);
      await tester.pumpAndSettle();
      expect(
        find.text('El email o la contraseña son incorrectos.'),
        findsOneWidget,
      );
      await submit(tester);
      await tester.pumpAndSettle();
      expect(find.text('Esperá unos minutos.'), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('login-password')))
            .controller!
            .text,
        '  Luna sobre el rio 42!  ',
      );
      expect(calls, 3);
    },
  );

  testWidgets(
    'pending email offers resend and handles send failure and retry',
    (tester) async {
      var resends = 0;
      await screen(
        tester,
        api((request) async {
          if (request.url.path.endsWith('/login')) {
            return http.Response(
              error(
                'EMAIL_NOT_VERIFIED',
                'Verificá tu email para iniciar sesión.',
              ),
              403,
            );
          }
          resends++;
          expect(jsonDecode(request.body)['email'], 'ana@example.com');
          if (resends == 1) {
            return http.Response(
              error('MAIL_SEND_FAILED', 'No pudimos enviar el correo.'),
              503,
            );
          }
          return http.Response('{}', 202);
        }),
      );
      await fill(tester);
      await submit(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reenviar correo de verificación'));
      await tester.pumpAndSettle();
      expect(find.text('No pudimos enviar el correo.'), findsOneWidget);
      await tester.tap(find.text('Reenviar correo de verificación'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('intentaremos enviar un correo de verificación'),
        findsOneWidget,
      );
      expect(resends, 2);
    },
  );

  testWidgets('structured validation errors appear next to fields', (
    tester,
  ) async {
    await screen(
      tester,
      api(
        (_) async => http.Response(
          error('VALIDATION_ERROR', 'Revisá los datos del formulario.', {
            'email': 'Email rechazado.',
          }),
          400,
        ),
      ),
    );
    await fill(tester);
    await submit(tester);
    await tester.pumpAndSettle();
    expect(find.text('Email rechazado.'), findsOneWidget);
  });

  testWidgets(
    'login persists only token and expiry, opens empty personal calendar and restores on next launch',
    (tester) async {
      final store = MemorySessionStore();
      final expires = DateTime.now().add(const Duration(days: 30));
      var checks = 0, reads = 0;
      final client = api((request) async {
        if (request.url.path.endsWith('/login')) {
          return http.Response(response(expires), 200);
        }
        expect(request.headers['Authorization'], 'Bearer $token');
        if (request.url.path.endsWith('/me')) {
          checks++;
          return http.Response(me(expires), 200);
        }
        reads++;
        return http.Response('[]', 200);
      });
      await tester.pumpWidget(
        CiclaApp(config: config, apiClient: client, sessionStore: store),
      );
      await tester.pumpAndSettle();
      expect(reads, 0);
      expect(find.text('Registrarme'), findsOneWidget);
      expect(find.textContaining('demo'), findsNothing);
      await fill(tester);
      await submit(tester);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cicla-shell')), findsOneWidget);
      expect(find.text('Registrarme'), findsNothing);
      final saved = await store.read();
      expect(saved!.token, token);
      expect(saved.expiresAt.isAtSameMomentAs(expires), isTrue);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        CiclaApp(config: config, apiClient: client, sessionStore: store),
      );
      await tester.pumpAndSettle();
      expect(checks, 1);
      expect(find.byKey(const Key('cicla-shell')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'edited profile stays updated when reopened without losing the session',
    (tester) async {
      final store = MemorySessionStore();
      final expires = DateTime.now().add(const Duration(days: 30));
      await store.write(StoredSession(token, expires));
      final edited = {...patient, 'firstName': 'Pilar', 'age': 26};
      final client = api((request) async {
        expect(request.headers['Authorization'], 'Bearer $token');
        if (request.url.path.endsWith('/me')) {
          if (request.method == 'PATCH') {
            return http.Response(jsonEncode(edited), 200);
          }
          return http.Response(me(expires), 200);
        }
        return http.Response('[]', 200);
      });
      await tester.pumpWidget(
        CiclaApp(config: config, apiClient: client, sessionStore: store),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tab-perfil')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byTooltip('Editar nombre'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byTooltip('Editar nombre'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('edit-firstName')), 'Pilar');
      await tester.ensureVisible(find.text('Guardar cambios'));
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tab-calendario')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tab-perfil')));
      await tester.pumpAndSettle();
      expect(find.text('Pilar'), findsOneWidget);
      expect(find.text('Pérez'), findsOneWidget);
      expect((await store.read())!.token, token);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'profile logout revokes session, clears storage and removes authenticated navigation',
    (tester) async {
      final store = MemorySessionStore();
      final expires = DateTime.now().add(const Duration(days: 30));
      await store.write(StoredSession(token, expires));
      var logoutCalls = 0;
      final pending = Completer<http.Response>();
      final client = api((request) async {
        expect(request.headers['Authorization'], 'Bearer $token');
        if (request.url.path.endsWith('/me')) {
          return http.Response(me(expires), 200);
        }
        if (request.url.path.endsWith('/logout')) {
          expect(request.method, 'POST');
          logoutCalls++;
          return pending.future;
        }
        return http.Response('[]', 200);
      });
      await tester.pumpWidget(
        CiclaApp(config: config, apiClient: client, sessionStore: store),
      );
      await tester.pumpAndSettle();
      expect(find.text('Cerrar sesión'), findsNothing);
      await tester.tap(find.byKey(const Key('tab-perfil')));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Perfil'), findsOneWidget);
      expect(find.text('Ana'), findsOneWidget);
      expect(find.text('Pérez'), findsOneWidget);
      // Under the name and in the data card.
      expect(find.text('ana@example.com'), findsNWidgets(2));
      expect(find.text('15 de marzo de 2000'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Cerrar sesión'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Cerrar sesión'));
      await tester.pump();
      expect(
        tester
            .widget<ButtonStyleButton>(
              find.ancestor(
                of: find.text('Cerrando sesión…'),
                matching: find.byWidgetPredicate(
                  (widget) => widget is ButtonStyleButton,
                ),
              ),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Cerrando sesión…'));
      expect(logoutCalls, 1);
      pending.complete(http.Response('', 204));
      await tester.pumpAndSettle();
      expect(await store.read(), isNull);
      expect(find.text('Cerraste sesión.'), findsOneWidget);
      expect(find.text('Registrarme'), findsOneWidget);
      expect(find.byKey(const Key('cicla-shell')), findsNothing);
      expect(find.text('Perfil'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        CiclaApp(config: config, apiClient: client, sessionStore: store),
      );
      await tester.pumpAndSettle();
      expect(find.text('Registrarme'), findsOneWidget);
      expect(logoutCalls, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'offline logout keeps profile and credential, then retries successfully',
    (tester) async {
      final store = MemorySessionStore();
      final expires = DateTime.now().add(const Duration(days: 30));
      await store.write(StoredSession(token, expires));
      var fail = true;
      final client = api((request) async {
        if (request.url.path.endsWith('/me')) {
          return http.Response(me(expires), 200);
        }
        if (request.url.path.endsWith('/logout')) {
          if (fail) throw http.ClientException('Offline');
          return http.Response('', 204);
        }
        return http.Response('[]', 200);
      });
      await tester.pumpWidget(
        CiclaApp(config: config, apiClient: client, sessionStore: store),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tab-perfil')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Cerrar sesión'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'No pudimos cerrar sesión. Revisá tu conexión e intentá de nuevo.',
        ),
        findsOneWidget,
      );
      expect((await store.read())!.token, token);
      fail = false;
      await tester.scrollUntilVisible(
        find.text('Cerrar sesión'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      expect(await store.read(), isNull);
      expect(find.text('Registrarme'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'restoration waits for server and offline retry preserves saved credential',
    (tester) async {
      final store = MemorySessionStore();
      final expires = DateTime.now().add(const Duration(days: 30));
      await store.write(StoredSession(token, expires));
      var checks = 0;
      final pending = Completer<http.Response>();
      final client = api((request) async {
        if (request.url.path.endsWith('/me')) {
          checks++;
          if (checks == 1) return pending.future;
          return http.Response(me(expires), 200);
        }
        return http.Response('[]', 200);
      });
      await tester.pumpWidget(
        CiclaApp(config: config, apiClient: client, sessionStore: store),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byKey(const Key('cicla-shell')), findsNothing);
      pending.completeError(Exception('offline'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('No pudimos comprobar tu sesión'),
        findsOneWidget,
      );
      expect((await store.read())!.token, token);
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cicla-shell')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'expired stored credential is erased without requesting clinical data',
    (tester) async {
      final store = MemorySessionStore();
      await store.write(
        StoredSession(
          token,
          DateTime.now().subtract(const Duration(seconds: 1)),
        ),
      );
      var calls = 0;
      await tester.pumpWidget(
        CiclaApp(
          config: config,
          sessionStore: store,
          apiClient: api((_) async {
            calls++;
            return http.Response('{}', 500);
          }),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Tu sesión venció. Volvé a iniciar sesión.'),
        findsOneWidget,
      );
      expect(await store.read(), isNull);
      expect(calls, 0);
    },
  );

  testWidgets(
    'server rejection clears stored session and never opens calendar',
    (tester) async {
      final store = MemorySessionStore();
      await store.write(
        StoredSession(token, DateTime.now().add(const Duration(days: 30))),
      );
      await tester.pumpWidget(
        CiclaApp(
          config: config,
          sessionStore: store,
          apiClient: api((_) async => http.Response('{}', 401)),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Tu sesión venció. Volvé a iniciar sesión.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('cicla-shell')), findsNothing);
      expect(await store.read(), isNull);
    },
  );

  testWidgets('expiry removes personal screens and nested routes', (
    tester,
  ) async {
    var now = DateTime.now();
    final expires = now.add(const Duration(minutes: 1));
    final store = MemorySessionStore();
    await store.write(StoredSession(token, expires));
    final client = api(
      (request) async => http.Response(
        request.url.path.endsWith('/me') ? me(expires) : '[]',
        200,
      ),
    );
    await tester.pumpWidget(
      CiclaApp(
        config: config,
        apiClient: client,
        sessionStore: store,
        now: () => now,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab-calendario')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Historial de períodos'));
    await tester.pumpAndSettle();
    now = expires;
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(
      find.text('Tu sesión venció. Volvé a iniciar sesión.'),
      findsOneWidget,
    );
    expect(find.byTooltip('Back'), findsNothing);
    expect(await store.read(), isNull);
  });

  test(
    'clinical client attaches Bearer to every operation and 401 expires once',
    () async {
      var expired = 0;
      final paths = <String>[];
      final client = api((request) async {
        expect(request.headers['Authorization'], 'Bearer $token');
        paths.add('${request.method} ${request.url.path}');
        if (request.method == 'PATCH') return http.Response('{}', 401);
        if (request.method == 'GET') return http.Response('[]', 200);
        if (request.url.path.contains('symptoms')) {
          return http.Response(
            '{"id":1,"patientId":42,"date":"2026-10-10","symptom":"Fatiga"}',
            201,
          );
        }
        return http.Response(
          '{"id":1,"patientId":42,"startDate":"2026-10-10","durationDays":5}',
          201,
        );
      });
      client.setAccessToken(token);
      client.onSessionExpired = () => expired++;
      await client.getPeriods();
      await client.getSymptoms();
      await client.createPeriod(DateTime(2026, 10, 10));
      await client.createSymptom(DateTime(2026, 10, 10), 'Fatiga');
      await expectLater(
        client.updatePeriodEnd(1, DateTime(2026, 10, 14)),
        throwsA(isA<SessionExpiredException>()),
      );
      expect(paths.length, 5);
      expect(expired, 1);
    },
  );

  test('late response from previous session is discarded without expiring current session', () async {
    final pending = Completer<http.Response>();
    var expired = 0;
    final client = api((_) => pending.future)..setAccessToken(token);
    client.onSessionExpired = () => expired++;
    final read = client.getPeriods();
    client.setAccessToken('b' * 43);
    pending.complete(http.Response('{}', 401));
    await expectLater(read, throwsA(isA<SessionExpiredException>()));
    expect(expired, 0);
  });

  test('new web memory store does not recover an earlier instance', () async {
    final first = MemorySessionStore();
    await first.write(StoredSession(token, DateTime.now()));
    expect(await MemorySessionStore().read(), isNull);
    expect(
      StoredSession(token, DateTime.now()).toString(),
      isNot(contains(token)),
    );
  });
}
