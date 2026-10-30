import 'dart:async';
import 'dart:convert';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/auth/forgot_password_screen.dart';
import 'package:cicla_mobile/src/auth/login_screen.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const config = AppConfig(apiBaseUrl: 'http://localhost:8080');
CiclaApiClient api(Future<http.Response> Function(http.Request) handler) =>
    CiclaApiClient(config: config, httpClient: MockClient(handler));

Future<void> screen(
  WidgetTester tester,
  CiclaApiClient client, {
  String email = '',
  DateTime Function()? now,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildCiclaTheme(),
      home: ForgotPasswordScreen(
        apiClient: client,
        initialEmail: email,
        now: now,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> submit(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('recovery-submit')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('recovery-submit')));
  await tester.pumpAndSettle();
}

Future<void> dispose(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpAndSettle();
}

void main() {
  test(
    'recovery uses normalized email without transmitting session credentials',
    () async {
      var expired = false;
      final client = api((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/auth/forgot-password');
        expect(jsonDecode(request.body), {'email': 'ana@example.com'});
        expect(request.headers['Authorization'], isNull);
        return http.Response('{}', 202);
      })..setAccessToken('secret-session');
      client.onSessionExpired = () => expired = true;
      await client.requestPasswordReset(' ANA@example.com ');
      expect(expired, isFalse);
    },
  );

  for (final status in [400, 429, 503]) {
    test('recovery preserves structured errors for $status', () async {
      final client = api(
        (_) async => http.Response(
          jsonEncode({
            'code': 'CONTROLLED_ERROR',
            'message': 'Intentá de nuevo.',
            'fieldErrors': {'email': 'Revisá el email.'},
          }),
          status,
        ),
      );
      await expectLater(
        client.requestPasswordReset('ana@example.com'),
        throwsA(
          isA<RegistrationApiException>()
              .having((e) => e.code, 'code', 'CONTROLLED_ERROR')
              .having(
                (e) => e.fieldErrors['email'],
                'email',
                'Revisá el email.',
              ),
        ),
      );
    });
  }

  testWidgets('invalid emails never reach the server', (tester) async {
    var calls = 0;
    await screen(
      tester,
      api((_) async {
        calls++;
        return http.Response('{}', 202);
      }),
    );
    for (final entry in {
      '': 'Debés completar el email.',
      'invalid': 'Ingresá un email válido.',
      'a' * 255: 'El email es demasiado largo.',
    }.entries) {
      await tester.enterText(
        find.byKey(const Key('recovery-email')),
        entry.key,
      );
      await submit(tester);
      expect(find.text(entry.value), findsOneWidget);
    }
    expect(calls, 0);
  });

  testWidgets(
    'success gives generic instructions and enforces resend cooldown',
    (tester) async {
      var now = DateTime(2026, 10, 12, 12);
      var calls = 0;
      await screen(
        tester,
        api((_) async {
          calls++;
          return http.Response('{}', 202);
        }),
        email: 'ANA@example.com',
        now: () => now,
      );
      await submit(tester);
      expect(find.text('Revisá tu correo'), findsOneWidget);
      expect(find.text('ana@example.com'), findsOneWidget);
      expect(
        find.textContaining('Si el email corresponde a una cuenta'),
        findsOneWidget,
      );
      expect(
        find.textContaining('intentaremos enviar un enlace'),
        findsOneWidget,
      );
      expect(find.textContaining('recibirás un enlace'), findsNothing);
      expect(
        find.textContaining('El enlace vence en 30 minutos'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<ButtonStyleButton>(find.byKey(const Key('recovery-submit')))
            .onPressed,
        isNull,
      );
      now = now.add(const Duration(seconds: 59));
      await tester.pump(const Duration(seconds: 59));
      expect(find.text('Reenviar en 1s'), findsOneWidget);
      expect(calls, 1);
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await submit(tester);
      expect(calls, 2);
      await dispose(tester);
    },
  );

  testWidgets('only one request is sent while pending', (tester) async {
    final pending = Completer<http.Response>();
    var calls = 0;
    await screen(
      tester,
      api((_) {
        calls++;
        return pending.future;
      }),
      email: 'ana@example.com',
    );
    await submit(tester);
    expect(find.text('Enviando…'), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('recovery-email')))
          .enabled,
      isFalse,
    );
    await submit(tester);
    expect(calls, 1);
    pending.complete(http.Response('{}', 202));
    await tester.pumpAndSettle();
    await dispose(tester);
  });

  testWidgets('server field errors preserve email and allow editing', (
    tester,
  ) async {
    await screen(
      tester,
      api(
        (_) async => http.Response(
          jsonEncode({
            'code': 'VALIDATION_ERROR',
            'message': 'Revisá los datos.',
            'fieldErrors': {'email': 'Email rechazado.'},
          }),
          400,
        ),
      ),
      email: 'ana@example.com',
    );
    await submit(tester);
    expect(find.text('Email rechazado.'), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('recovery-email')))
          .controller!
          .text,
      'ana@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('recovery-email')),
      'eva@example.com',
    );
    await tester.pump();
    expect(find.text('Revisá los datos.'), findsNothing);
  });

  testWidgets('connection failures keep the email for retry', (tester) async {
    var fail = true;
    await screen(
      tester,
      api((_) async {
        if (fail) throw http.ClientException('offline');
        return http.Response('{}', 202);
      }),
      email: 'ana@example.com',
    );
    await submit(tester);
    expect(find.textContaining('Revisá tu conexión'), findsOneWidget);
    expect(find.byKey(const Key('recovery-email')), findsOneWidget);
    fail = false;
    await submit(tester);
    expect(find.text('Revisá tu correo'), findsOneWidget);
    await dispose(tester);
  });

  testWidgets('resend failure keeps confirmation and permits retry', (
    tester,
  ) async {
    var now = DateTime(2026, 10, 12);
    var calls = 0;
    await screen(
      tester,
      api((_) async {
        calls++;
        if (calls == 2) {
          return http.Response(
            jsonEncode({
              'code': 'MAIL_SEND_FAILED',
              'message': 'No pudimos enviar el correo.',
              'fieldErrors': {},
            }),
            503,
          );
        }
        return http.Response('{}', 202);
      }),
      email: 'ana@example.com',
      now: () => now,
    );
    await submit(tester);
    now = now.add(const Duration(seconds: 60));
    await tester.pump(const Duration(seconds: 60));
    await submit(tester);
    expect(find.text('Revisá tu correo'), findsOneWidget);
    expect(find.text('No pudimos enviar el correo.'), findsOneWidget);
    await submit(tester);
    expect(calls, 3);
    await dispose(tester);
  });

  testWidgets(
    'changing email allows another request during previous cooldown',
    (tester) async {
      final emails = <String>[];
      await screen(
        tester,
        api((request) async {
          emails.add(jsonDecode(request.body)['email'] as String);
          return http.Response('{}', 202);
        }),
        email: 'ana@example.com',
      );
      await submit(tester);
      await tester.ensureVisible(find.text('Usar otro email'));
      await tester.tap(find.text('Usar otro email'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ButtonStyleButton>(find.byKey(const Key('recovery-submit')))
            .onPressed,
        isNull,
      );
      await tester.enterText(
        find.byKey(const Key('recovery-email')),
        'eva@example.com',
      );
      await submit(tester);
      expect(emails, ['ana@example.com', 'eva@example.com']);
      await dispose(tester);
    },
  );

  testWidgets(
    'login opens recovery with email and returns without password or session',
    (tester) async {
      var signedIn = false;
      final client = api((_) async => http.Response('{}', 202));
      await tester.pumpWidget(
        MaterialApp(
          theme: buildCiclaTheme(),
          home: LoginScreen(
            apiClient: client,
            onSignedIn: (_) async => signedIn = true,
          ),
        ),
      );
      await tester.enterText(
        find.byKey(const Key('login-email')),
        'ana@example.com',
      );
      await tester.enterText(
        find.byKey(const Key('login-password')),
        'secret-password',
      );
      await tester.ensureVisible(find.byKey(const Key('forgot-password')));
      await tester.tap(find.byKey(const Key('forgot-password')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('recovery-email')))
            .controller!
            .text,
        'ana@example.com',
      );
      await submit(tester);
      await tester.ensureVisible(find.text('Volver a iniciar sesión'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Volver a iniciar sesión'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('login-email')), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('login-password')))
            .controller!
            .text,
        isEmpty,
      );
      expect(signedIn, isFalse);
      await dispose(tester);
    },
  );
}
