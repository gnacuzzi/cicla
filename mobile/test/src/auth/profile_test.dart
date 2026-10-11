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
        find.text('31/12/1998'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('31/12/1998'), findsOneWidget);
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
}
