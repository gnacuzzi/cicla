import 'dart:convert';

import 'package:cicla_mobile/main.dart';
import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/auth/session_store.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';

// Requires an isolated local SMTP capture (Mailpit), never a real mailbox.
const mailpitUrl = String.fromEnvironment('MAILPIT_URL');

Future<void> waitFor(WidgetTester tester, Finder finder) async {
  final deadline = DateTime.now().add(const Duration(seconds: 30));
  while (finder.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  expect(finder, findsWidgets);
  await tester.pumpAndSettle();
}

Future<String> verificationToken(String email) async {
  final result = await http.get(Uri.parse('$mailpitUrl/api/v1/messages'));
  if (result.statusCode != 200) {
    throw StateError('Local mail capture unavailable');
  }
  final messages =
      (jsonDecode(result.body) as Map<String, dynamic>)['messages']
          as List<dynamic>;
  final message = messages.cast<Map<String, dynamic>>().firstWhere(
    (item) => (item['To'] as List<dynamic>).any(
      (recipient) => recipient['Address'] == email,
    ),
  );
  final detail = await http.get(
    Uri.parse('$mailpitUrl/api/v1/message/${message['ID']}'),
  );
  final text =
      (jsonDecode(detail.body) as Map<String, dynamic>)['Text'] as String;
  final match = RegExp(r'token=([A-Za-z0-9_-]{43})').firstMatch(text);
  if (match == null) {
    throw StateError('Missing verification link in captured email');
  }
  return match.group(1)!;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'real registration, captured email, verification, login and native session restoration',
    (tester) async {
      final config = AppConfig.fromEnvironment();
      if (!['localhost', '127.0.0.1'].contains(Uri.parse(mailpitUrl).host) ||
          ![
            'localhost',
            '127.0.0.1',
          ].contains(Uri.parse(config.apiBaseUrl).host)) {
        throw StateError('This test only supports local backend/mail capture');
      }
      final suffix = DateTime.now().microsecondsSinceEpoch;
      final email = 'login-$suffix@example.com';
      final password = 'Luna del simulador $suffix!';
      final client = CiclaApiClient(config: config);
      final store = SecureSessionStore();
      // Test owns only the simulator session; preserve any existing credential.
      final previous = await store.read();
      await store.clear();
      try {
        final account = await client.registerPatient(
          firstName: 'Prueba',
          lastName: 'Simulador',
          email: email,
          birthDate: DateTime(2000, 3, 15),
          password: password,
        );
        expect(account.verificationEmailSent, isTrue);
        try {
          await client.login(email, password);
          fail('Pending account must not log in');
        } on LoginApiException catch (error) {
          expect(error.code, 'EMAIL_NOT_VERIFIED');
        }
        final token = await verificationToken(email);
        final verified = await http.post(
          Uri.parse('${config.apiBaseUrl}/verify-email'),
          body: {'token': token},
        );
        expect(verified.statusCode, 200);
        expect(verified.body, contains('Tu email fue verificado'));

        await tester.pumpWidget(
          CiclaApp(config: config, apiClient: client, sessionStore: store),
        );
        await waitFor(tester, find.byKey(const Key('login-email')));
        await tester.enterText(find.byKey(const Key('login-email')), email);
        await tester.enterText(
          find.byKey(const Key('login-password')),
          password,
        );
        await tester.ensureVisible(
          find.widgetWithText(FilledButton, 'Iniciar sesión'),
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Iniciar sesión'));
        await waitFor(tester, find.byKey(const Key('cicla-shell')));
        expect(await client.getPeriods(), isEmpty);
        expect(await client.getSymptoms(), isEmpty);
        final saved = await store.read();
        expect(saved, isNotNull);
        final period = await client.createPeriod(DateTime(2026, 10, 10));
        await client.createSymptom(DateTime(2026, 10, 10), 'Fatiga');
        await client.updatePeriodEnd(period.id, DateTime(2026, 10, 16));

        // Dispose all app state and construct fresh client/store instances: only
        // the actual native Keychain can recover the previous credential.
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        final restoredClient = CiclaApiClient(config: config);
        await tester.pumpWidget(
          CiclaApp(
            config: config,
            apiClient: restoredClient,
            sessionStore: SecureSessionStore(),
          ),
        );
        await waitFor(tester, find.byKey(const Key('cicla-shell')));
        expect(find.byKey(const Key('login-email')), findsNothing);
        expect(
          (await restoredClient.getCurrentSession()).patient.id,
          account.id,
        );
        expect((await restoredClient.getPeriods()).single.durationDays, 7);
        expect((await restoredClient.getSymptoms()).single.symptom, 'Fatiga');

        // A second verified account sees no records, including old demo rows.
        final otherEmail = 'other-$suffix@example.com';
        await client.registerPatient(
          firstName: 'Otra',
          lastName: 'Paciente',
          email: otherEmail,
          birthDate: DateTime(2000, 3, 15),
          password: password,
        );
        final otherToken = await verificationToken(otherEmail);
        await http.post(
          Uri.parse('${config.apiBaseUrl}/verify-email'),
          body: {'token': otherToken},
        );
        final otherSession = await client.login(otherEmail, password);
        client.setAccessToken(otherSession.token);
        expect(await client.getPeriods(), isEmpty);
        expect(await client.getSymptoms(), isEmpty);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        await store.clear();
        if (previous != null) await store.write(previous);
      }
    },
    skip: mailpitUrl.isEmpty,
  );
}
