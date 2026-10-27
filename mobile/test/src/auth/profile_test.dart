import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/auth/profile_screen.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'profile shows supplied patient data read-only and handles large text and long email',
    (tester) async {
      const patient = PatientAccount(
        id: 27,
        firstName: 'María Elena',
        lastName: 'Fernández de los Santos',
        email: 'maria.elena.fernandez.de.los.santos@example.com',
        birthDate: '1998-12-31',
        status: 'VERIFIED',
        age: 27,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: buildCiclaTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.8)),
            child: child!,
          ),
          home: ProfileScreen(patient: patient, onSignOut: () async {}),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(patient.firstName), findsOneWidget);
      expect(find.text(patient.lastName), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text(patient.email),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(patient.email), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('31 de diciembre de 1998'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('31 de diciembre de 1998'), findsOneWidget);
      // Age sits next to the email under the name.
      expect(find.text('${patient.email} · 27 años'), findsOneWidget);
      expect(find.text('María Elena Fernández de los Santos'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      expect(find.text('Contraseña'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Cerrar sesión'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('profile opens contraceptive selection through its entry', (
    tester,
  ) async {
    var opened = false;
    const patient = PatientAccount(
      id: 27,
      firstName: 'Ana',
      lastName: 'Pérez',
      email: 'ana@example.com',
      birthDate: null,
      status: 'VERIFIED',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCiclaTheme(),
        home: ProfileScreen(
          patient: patient,
          onSignOut: () async {},
          onOpenContraception: () async {
            opened = true;
          },
        ),
      ),
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('open-contraception')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester.getTopLeft(find.byKey(const Key('open-contraception'))).dy,
      lessThan(tester.getTopLeft(find.text('TUS DATOS')).dy),
    );
    await tester.tap(find.byKey(const Key('open-contraception')));
    await tester.pumpAndSettle();
    expect(opened, isTrue);
  });

  for (final age in <int?>[0, 1, null]) {
    testWidgets('profile handles age $age and missing birth date', (
      tester,
    ) async {
      final patient = PatientAccount(
        id: 27,
        firstName: 'Ana',
        lastName: 'Pérez',
        email: 'ana@example.com',
        birthDate: age == null ? null : '2025-10-12',
        status: 'VERIFIED',
        age: age,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: buildCiclaTheme(),
          home: ProfileScreen(patient: patient, onSignOut: () async {}),
        ),
      );
      await tester.scrollUntilVisible(
        find.text('TUS DATOS'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      final summary = tester
          .widget<Text>(find.byKey(const Key('profile-summary')))
          .data;
      if (age == null) {
        expect(find.text('Sin información'), findsOneWidget);
        expect(summary, patient.email);
      } else {
        expect(summary, endsWith(age == 1 ? '· 1 año' : '· 0 años'));
      }
      expect(tester.takeException(), isNull);
    });
  }
}
