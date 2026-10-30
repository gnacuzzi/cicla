import 'dart:async';
import 'dart:convert';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/auth/registration_screen.dart';
import 'package:cicla_mobile/src/auth/login_screen.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/theme/cicla_field_label.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const config = AppConfig(apiBaseUrl: 'http://localhost:8080');
const response =
    '{"id":2,"firstName":"Ana","lastName":"Pérez","email":"ana@example.com","birthDate":"2000-03-15","status":"PENDING_VERIFICATION"}';

Future<void> showRegistration(
  WidgetTester tester,
  CiclaApiClient api, {
  double textScale = 1,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildCiclaTheme(),
      locale: const Locale('es', 'AR'),
      supportedLocales: const [Locale('es', 'AR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: RegistrationScreen(apiClient: api, today: DateTime(2026, 10, 10)),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> fill(
  WidgetTester tester, {
  String birthday = '15/03/2000',
  String password = '  secreto  ',
  String? confirmation,
}) async {
  final values = {
    'firstName': ' Ana ',
    'lastName': ' Pérez ',
    'email': ' ANA@EXAMPLE.COM ',
    'birthDate': birthday,
    'password': password,
    'confirmation': confirmation ?? password,
  };
  for (final entry in values.entries) {
    final field = find.byKey(Key('register-${entry.key}'));
    await tester.ensureVisible(field);
    if (entry.key == 'birthDate') {
      tester.widget<TextFormField>(field).controller!.text = entry.value;
      await tester.pump();
    } else {
      await tester.enterText(field, entry.value);
    }
  }
  // Let the focused field finish scrolling its caret into view.
  await tester.pumpAndSettle();
}

Future<void> submit(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.byKey(const Key('register-submit')),
    150,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('register-submit')));
  await tester.pump();
}

void main() {
  test(
    'API sends normalized profile, untrimmed password and no confirmation',
    () async {
      final api = CiclaApiClient(
        config: config,
        httpClient: MockClient((request) async {
          expect(request.method, 'POST');
          expect(request.url.path, '/api/auth/register');
          expect(request.headers['Content-Type'], 'application/json');
          expect(jsonDecode(request.body), {
            'firstName': 'Ana',
            'lastName': 'Pérez',
            'email': 'ana@example.com',
            'birthDate': '2000-03-15',
            'password': '  secreto  ',
          });
          return http.Response(response, 201);
        }),
      );
      final account = await api.registerPatient(
        firstName: ' Ana ',
        lastName: ' Pérez ',
        email: ' ANA@EXAMPLE.COM ',
        birthDate: DateTime(2000, 3, 15),
        password: '  secreto  ',
      );
      expect(account.id, 2);
      expect(account.status, 'PENDING_VERIFICATION');
    },
  );

  test('API preserves structured errors and handles server failures', () async {
    for (final status in [400, 409, 503]) {
      final api = CiclaApiClient(
        config: config,
        httpClient: MockClient(
          (_) async => http.Response(
            '{"code":"EMAIL_ALREADY_EXISTS","message":"Ese email ya está registrado.","fieldErrors":{"email":"Ese email ya está registrado."}}',
            status,
          ),
        ),
      );
      expect(
        api.registerPatient(
          firstName: 'Ana',
          lastName: 'Pérez',
          email: 'ana@example.com',
          birthDate: DateTime(2000),
          password: '12345678',
        ),
        throwsA(
          status == 503
              ? isA<CiclaApiException>()
              : isA<RegistrationApiException>().having(
                  (e) => e.fieldErrors['email'],
                  'email',
                  'Ese email ya está registrado.',
                ),
        ),
      );
    }
  });

  testWidgets('rate limit preserves credentials and allows a later retry', (
    tester,
  ) async {
    var calls = 0;
    const message =
        'Hiciste demasiados intentos. Esperá unos minutos y volvé a intentar.';
    final api = CiclaApiClient(
      config: config,
      httpClient: MockClient((_) async {
        calls++;
        if (calls == 1) {
          return http.Response(
            jsonEncode({
              'code': 'RATE_LIMITED',
              'message': message,
              'fieldErrors': {},
            }),
            429,
            headers: {'retry-after': '900'},
          );
        }
        return http.Response(response, 201);
      }),
    );
    await showRegistration(tester, api);
    await fill(tester);
    await submit(tester);
    await tester.pumpAndSettle();
    expect(find.text(message), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('register-password')))
          .controller!
          .text,
      '  secreto  ',
    );
    await submit(tester);
    await tester.pumpAndSettle();
    expect(find.text('Tu cuenta fue creada'), findsOneWidget);
  });

  testWidgets('server weak password error appears beside the field', (
    tester,
  ) async {
    const message =
        'Esa contraseña es muy común. Elegí otra más difícil de adivinar.';
    final api = CiclaApiClient(
      config: config,
      httpClient: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'code': 'VALIDATION_ERROR',
            'message': 'Revisá los datos del formulario.',
            'fieldErrors': {'password': message},
          }),
          400,
        ),
      ),
    );
    await showRegistration(tester, api);
    await fill(tester, password: '12345678');
    await submit(tester);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('register-password')));
    expect(find.text(message), findsOneWidget);
  });

  testWidgets(
    'sent email confirmation shows recipient and resends without duplicates',
    (tester) async {
      var resends = 0;
      final pending = Completer<http.Response>();
      final api = CiclaApiClient(
        config: config,
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith('resend-verification')) {
            resends++;
            expect(jsonDecode(request.body), {'email': 'ana@example.com'});
            return pending.future;
          }
          final account = jsonDecode(response) as Map<String, dynamic>;
          account['verificationEmailSent'] = true;
          return http.Response(jsonEncode(account), 201);
        }),
      );
      await showRegistration(tester, api);
      await fill(tester);
      await submit(tester);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Te enviamos un correo a ana@example.com'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('register-password')), findsNothing);
      await tester.tap(find.text('Reenviar correo de verificación'));
      await tester.pump();
      expect(find.text('Enviando…'), findsOneWidget);
      final button = tester.widget<TextButton>(
        find.ancestor(
          of: find.text('Enviando…'),
          matching: find.byType(TextButton),
        ),
      );
      expect(button.onPressed, isNull);
      expect(resends, 1);
      pending.complete(http.Response('{}', 202));
      await tester.pumpAndSettle();
      expect(find.textContaining('Revisá tu correo y spam'), findsOneWidget);
    },
  );

  testWidgets(
    'unsent email keeps created account and allows recovery without registering again',
    (tester) async {
      var registrations = 0;
      var resends = 0;
      final api = CiclaApiClient(
        config: config,
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith('resend-verification')) {
            resends++;
            expect(jsonDecode(request.body), {'email': 'ana@example.com'});
            if (resends == 1) {
              return http.Response(
                jsonEncode({
                  'code': 'MAIL_NOT_CONFIGURED',
                  'message': 'El envío de correos todavía no está disponible. Intentá más tarde.',
                  'fieldErrors': {},
                }),
                503,
              );
            }
            return http.Response('{}', 202);
          }
          registrations++;
          final account = jsonDecode(response) as Map<String, dynamic>;
          account['verificationEmailSent'] = false;
          return http.Response(jsonEncode(account), 201);
        }),
      );
      await showRegistration(tester, api);
      await fill(tester);
      await submit(tester);
      await tester.pumpAndSettle();
      expect(find.text('Tu cuenta fue creada'), findsOneWidget);
      expect(find.textContaining('sin volver a registrarte'), findsOneWidget);
      expect(find.textContaining('Te enviamos un correo'), findsNothing);
      expect(find.byType(TextFormField), findsNothing);
      final resend = find.text('Reenviar correo de verificación');
      await tester.ensureVisible(resend);
      await tester.tap(resend);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('El envío de correos todavía no está disponible'),
        findsOneWidget,
      );
      expect(find.text('Tu cuenta fue creada'), findsOneWidget);
      await tester.ensureVisible(resend);
      await tester.tap(resend);
      await tester.pumpAndSettle();
      expect(find.textContaining('Revisá tu correo y spam'), findsOneWidget);
      expect(registrations, 1);
      expect(resends, 2);
    },
  );

  testWidgets('resend errors allow another attempt and preserve confirmation', (
    tester,
  ) async {
    var resends = 0;
    final api = CiclaApiClient(
      config: config,
      httpClient: MockClient((request) async {
        if (request.url.path.endsWith('resend-verification')) {
          resends++;
          if (resends == 1) {
            return http.Response(
              jsonEncode({'message': 'Esperá unos minutos.'}),
              429,
            );
          }
          return http.Response('{}', 202);
        }
        final account = jsonDecode(response) as Map<String, dynamic>;
        account['verificationEmailSent'] = true;
        return http.Response(jsonEncode(account), 201);
      }),
    );
    await showRegistration(tester, api);
    await fill(tester);
    await submit(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reenviar correo de verificación'));
    await tester.pumpAndSettle();
    expect(find.text('Esperá unos minutos.'), findsOneWidget);
    expect(find.text('Tu cuenta fue creada'), findsOneWidget);
    await tester.tap(find.text('Reenviar correo de verificación'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Revisá tu correo y spam'), findsOneWidget);
    expect(resends, 2);
  });

  testWidgets('missing fields stop submission and show errors', (tester) async {
    var calls = 0;
    final api = CiclaApiClient(
      config: config,
      httpClient: MockClient((_) async {
        calls++;
        return http.Response(response, 201);
      }),
    );
    await showRegistration(tester, api);
    await submit(tester);
    await tester.pumpAndSettle();
    expect(calls, 0);
    for (final message in [
      'Debés completar el nombre.',
      'Debés completar el apellido.',
      'Debés completar el email.',
      'Debés completar la fecha de nacimiento.',
      'Debés completar la contraseña.',
      'Debés confirmar la contraseña.',
    ]) {
      expect(find.text(message), findsOneWidget);
    }
    await tester.ensureVisible(find.byKey(const Key('register-firstName')));
    expect(find.text('Debés completar el nombre.'), findsOneWidget);
  });

  testWidgets(
    'rejects invalid and future birth dates and mismatching passwords',
    (tester) async {
      var calls = 0;
      final api = CiclaApiClient(
        config: config,
        httpClient: MockClient((_) async {
          calls++;
          return http.Response(response, 201);
        }),
      );
      await showRegistration(tester, api);
      for (final date in ['30/02/2000', '11/10/2026', '01/01/0000']) {
        await fill(tester, birthday: date, confirmation: 'different');
        await submit(tester);
        await tester.pumpAndSettle();
        expect(find.text('Las contraseñas no coinciden.'), findsOneWidget);
        await tester.ensureVisible(find.byKey(const Key('register-birthDate')));
        expect(
          find.text(
            date == '11/10/2026'
                ? 'La fecha de nacimiento no puede ser posterior a hoy.'
                : 'Ingresá una fecha válida (DD/MM/AAAA).',
          ),
          findsOneWidget,
        );
      }
      expect(calls, 0);
    },
  );

  testWidgets('rejects oversized fields, invalid email and short password', (
    tester,
  ) async {
    var calls = 0;
    final api = CiclaApiClient(
      config: config,
      httpClient: MockClient((_) async {
        calls++;
        return http.Response(response, 201);
      }),
    );
    await showRegistration(tester, api);
    await fill(tester, password: 'short');
    for (final field in ['firstName', 'lastName']) {
      await tester.ensureVisible(find.byKey(Key('register-$field')));
      await tester.enterText(find.byKey(Key('register-$field')), 'a' * 101);
    }
    await tester.ensureVisible(find.byKey(const Key('register-email')));
    await tester.enterText(
      find.byKey(const Key('register-email')),
      'a..b@example.com',
    );
    await submit(tester);
    await tester.pumpAndSettle();
    expect(calls, 0);
    expect(
      find.text('La contraseña debe tener al menos 8 caracteres.'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.byKey(const Key('register-email')));
    expect(find.text('Ingresá un email válido.'), findsOneWidget);
  });

  testWidgets('marks required fields without slogans or password range hints', (
    tester,
  ) async {
    await showRegistration(tester, CiclaApiClient(config: config));
    expect(find.text('Un espacio para vos.'), findsNothing);
    expect(find.text('Entre 8 y 128 caracteres'), findsNothing);
    final labels = find.byType(CiclaFieldLabel).evaluate();
    expect(labels, hasLength(find.byType(TextField).evaluate().length));
    for (final label in labels) {
      expect((label.widget as CiclaFieldLabel).label, endsWith(' *'));
    }
    final title = tester.widget<Text>(find.text('Registro'));
    expect(title.style!.fontFamily, editorialStyle.fontFamily);
  });

  testWidgets(
    'birth picker uses Cicla style, blocks future dates and allows choosing a year',
    (tester) async {
      await showRegistration(tester, CiclaApiClient(config: config));
      await fill(tester, birthday: '10/10/2026');
      final birthField = find.byKey(const Key('register-birthDate'));
      expect(
        tester
            .widget<TextField>(
              find.descendant(of: birthField, matching: find.byType(TextField)),
            )
            .readOnly,
        isTrue,
      );
      await tester.ensureVisible(birthField);
      await tester.pumpAndSettle();
      await tester.tap(birthField);
      await tester.pumpAndSettle();
      expect(find.text('Fecha de nacimiento'), findsOneWidget);
      expect(find.textContaining('Duración:'), findsNothing);
      expect(
        tester
            .widget<InkWell>(find.byKey(const Key('picker-day-2026-10-11')))
            .onTap,
        isNull,
      );
      expect(
        tester
            .widget<InkWell>(find.byKey(const Key('picker-day-2026-10-10')))
            .onTap,
        isNotNull,
      );
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is IconButton && widget.tooltip == 'Mes siguiente',
              ),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const Key('picker-choose-year')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('picker-year-2027')), findsNothing);
      await tester.tap(find.byKey(const Key('picker-year-2025')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('picker-day-2025-10-08')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-date')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('register-birthDate')))
            .controller!
            .text,
        '08/10/2025',
      );
      await tester.tap(find.byTooltip('Elegir fecha de nacimiento'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('picker-day-2025-10-09')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('register-birthDate')))
            .controller!
            .text,
        '08/10/2025',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'accepts today and reports excessive password length only when needed',
    (tester) async {
      final api = CiclaApiClient(
        config: config,
        httpClient: MockClient((_) async => http.Response(response, 201)),
      );
      await showRegistration(tester, api);
      await fill(tester, birthday: '10/10/2026', password: 'a' * 129);
      await submit(tester);
      await tester.pumpAndSettle();
      expect(
        find.text('La contraseña no puede superar los 128 caracteres.'),
        findsOneWidget,
      );
      expect(
        find.text('La fecha de nacimiento no puede ser posterior a hoy.'),
        findsNothing,
      );
      await fill(tester, birthday: '10/10/2026', password: '12345678');
      await submit(tester);
      await tester.pumpAndSettle();
      expect(find.text('Tu cuenta fue creada'), findsOneWidget);
    },
  );

  testWidgets('password and confirmation can be shown independently', (
    tester,
  ) async {
    await showRegistration(tester, CiclaApiClient(config: config));
    await fill(tester);
    await tester.ensureVisible(find.byKey(const Key('register-password')));
    expect(
      tester.widget<TextFormField>(find.byKey(const Key('register-password'))),
      isNotNull,
    );
    await tester.tap(find.byTooltip('Mostrar contraseña'));
    await tester.pump();
    final editable = find.descendant(
      of: find.byKey(const Key('register-password')),
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(editable).obscureText, isFalse);
    await tester.ensureVisible(find.byKey(const Key('register-confirmation')));
    final confirmation = find.descendant(
      of: find.byKey(const Key('register-confirmation')),
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(confirmation).obscureText, isTrue);
    await tester.tap(find.byTooltip('Mostrar confirmación'));
    await tester.pump();
    expect(tester.widget<EditableText>(confirmation).obscureText, isFalse);
  });

  testWidgets(
    'prevents duplicate submissions and replaces form with pending confirmation',
    (tester) async {
      final pending = Completer<http.Response>();
      var calls = 0;
      final api = CiclaApiClient(
        config: config,
        httpClient: MockClient((_) {
          calls++;
          return pending.future;
        }),
      );
      await showRegistration(tester, api, textScale: 1.5);
      await fill(tester);
      await submit(tester);
      expect(find.text('Creando cuenta…'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('register-submit')))
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const Key('register-submit')));
      expect(calls, 1);
      pending.complete(http.Response(response, 201));
      await tester.pumpAndSettle();
      expect(find.text('Tu cuenta fue creada'), findsOneWidget);
      expect(find.textContaining('pendiente de verificación'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Ir a iniciar sesión'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Ir a iniciar sesión'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'network and duplicate email errors preserve input and allow retry',
    (tester) async {
      var calls = 0;
      final api = CiclaApiClient(
        config: config,
        httpClient: MockClient((_) async {
          calls++;
          if (calls == 1) throw Exception('network');
          if (calls == 2) {
            return http.Response(
              '{"code":"EMAIL_ALREADY_EXISTS","message":"Ese email ya está registrado.","fieldErrors":{"email":"Ese email ya está registrado."}}',
              409,
            );
          }
          return http.Response(response, 201);
        }),
      );
      await showRegistration(tester, api);
      await fill(tester);
      await submit(tester);
      await tester.pumpAndSettle();
      expect(find.textContaining('Revisá tu conexión'), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('register-password')))
            .controller!
            .text,
        '  secreto  ',
      );
      await submit(tester);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('register-email')));
      expect(find.text('Ese email ya está registrado.'), findsWidgets);
      await tester.enterText(
        find.byKey(const Key('register-email')),
        'other@example.com',
      );
      await submit(tester);
      await tester.pumpAndSettle();
      expect(find.text('Tu cuenta fue creada'), findsOneWidget);
      expect(calls, 3);
    },
  );

  testWidgets(
    'login opens registration and success returns with email filled',
    (tester) async {
      final api = CiclaApiClient(
        config: config,
        httpClient: MockClient(
          (request) async => request.method == 'POST'
              ? http.Response(response, 201)
              : http.Response('[]', 200),
        ),
      );
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: buildCiclaTheme(),
          home: LoginScreen(apiClient: api, onSignedIn: (_) async {}),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Registrarme'));
      await tester.pumpAndSettle();
      await fill(tester);
      await submit(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ir a iniciar sesión'));
      await tester.pumpAndSettle();
      expect(find.text('Iniciar sesión'), findsWidgets);
      expect(find.text('CALENDARIO DEMO'), findsNothing);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('login-email')))
            .controller!
            .text,
        'ana@example.com',
      );
      expect(find.text('Tu cuenta fue creada'), findsNothing);
    },
  );
}
