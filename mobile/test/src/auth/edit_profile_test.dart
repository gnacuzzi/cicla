import 'dart:async';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/auth/edit_profile_screen.dart';
import 'package:cicla_mobile/src/auth/profile_screen.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const patient = PatientAccount(
  id: 42,
  firstName: 'Ana',
  lastName: 'Pérez',
  email: 'ana@example.com',
  birthDate: '2000-03-15',
  status: 'VERIFIED',
  age: 26,
);
const updated = PatientAccount(
  id: 42,
  firstName: 'Pilar',
  lastName: 'Pérez',
  email: 'ana@example.com',
  birthDate: '2000-03-15',
  status: 'VERIFIED',
  age: 26,
);

Future<void> openEditor(
  WidgetTester tester,
  SaveProfile save, {
  ProfileEditField field = ProfileEditField.firstName,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildCiclaTheme(),
      home: ProfileScreen(
        patient: patient,
        onSignOut: () async {},
        onSave: save,
      ),
    ),
  );
  await tester.scrollUntilVisible(
    find.byTooltip('Editar ${field.label.toLowerCase()}'),
    150,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.tap(find.byTooltip('Editar ${field.label.toLowerCase()}'));
  await tester.pumpAndSettle();
}

Future<void> save(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Guardar cambios'));
  await tester.tap(find.text('Guardar cambios'));
  await tester.pump();
}

void main() {
  testWidgets('surname pencil edits only surname', (tester) async {
    await openEditor(tester, (first, last, date) async {
      expect(first, 'Ana');
      expect(last, 'Frutos');
      expect(date, DateTime(2000, 3, 15));
      return patient;
    }, field: ProfileEditField.lastName);
    expect(find.byKey(const Key('edit-firstName')), findsNothing);
    expect(find.byKey(const Key('edit-birthDate')), findsNothing);
    expect(find.byType(TextFormField), findsOneWidget);
    await tester.enterText(find.byKey(const Key('edit-lastName')), 'Frutos');
    await save(tester);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Editar apellido'), findsOneWidget);
    expect(find.byTooltip('Editar email'), findsNothing);
    expect(find.byTooltip('Editar edad'), findsNothing);
    expect(find.text('Editar perfil'), findsNothing);
  });

  testWidgets('birth date pencil edits only date and preserves names', (
    tester,
  ) async {
    await openEditor(tester, (first, last, date) async {
      expect(first, 'Ana');
      expect(last, 'Pérez');
      expect(date, DateTime(2000, 3, 16));
      return patient;
    }, field: ProfileEditField.birthDate);
    expect(find.byType(TextFormField), findsNothing);
    await tester.tap(find.text('15/03/2000'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('16').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('confirm-date')));
    await tester.tap(find.byKey(const Key('confirm-date')));
    await tester.pumpAndSettle();
    expect(find.text('16/03/2000'), findsOneWidget);
    await save(tester);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Editar fecha de nacimiento'), findsOneWidget);
  });

  testWidgets('prepopulates, saves and refreshes displayed profile and age', (
    tester,
  ) async {
    await openEditor(tester, (first, last, date) async {
      expect(first, 'Pilar');
      expect(last, 'Pérez');
      expect(date, DateTime(2000, 3, 15));
      return updated;
    });
    expect(find.text('Ana'), findsOneWidget);
    expect(find.byKey(const Key('edit-lastName')), findsNothing);
    expect(find.byKey(const Key('edit-birthDate')), findsNothing);
    await tester.enterText(find.byKey(const Key('edit-firstName')), 'Pilar');
    await save(tester);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Editar nombre'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('profile-summary'))).data,
      endsWith('· 26 años'),
    );
    expect(find.text('15 de marzo de 2000'), findsOneWidget);
    expect(find.text('Pilar'), findsOneWidget);
    expect(find.text('Pilar Pérez'), findsOneWidget);
  });

  testWidgets('cancel discards unsaved edits', (tester) async {
    int calls = 0;
    await openEditor(tester, (_, _, _) async {
      calls++;
      return updated;
    });
    await tester.enterText(find.byKey(const Key('edit-firstName')), 'Pilar');
    await tester.tap(find.byTooltip('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text('Ana'), findsOneWidget);
    expect(calls, 0);
  });

  testWidgets('invalid names do not save', (tester) async {
    int calls = 0;
    await openEditor(tester, (_, _, _) async {
      calls++;
      return updated;
    });
    await tester.enterText(find.byKey(const Key('edit-firstName')), '  ');
    await save(tester);
    await tester.pumpAndSettle();
    expect(find.text('Debés completar el nombre.'), findsOneWidget);
    expect(calls, 0);
  });

  testWidgets(
    'blocks duplicate saves and preserves input after network error',
    (tester) async {
      int calls = 0;
      final pending = Completer<PatientAccount>();
      await openEditor(tester, (_, _, _) {
        calls++;
        return calls == 1 ? pending.future : Future.value(updated);
      });
      await tester.enterText(find.byKey(const Key('edit-firstName')), 'Pilar');
      await save(tester);
      expect(find.text('Guardando…'), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('edit-firstName')))
            .enabled,
        isFalse,
      );
      pending.completeError(Exception('offline'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Revisá tu conexión'), findsOneWidget);
      expect(find.text('Pilar'), findsOneWidget);
      await save(tester);
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.byTooltip('Editar nombre'), findsOneWidget);
    },
  );

  testWidgets('shows server validation errors without losing changes', (
    tester,
  ) async {
    await openEditor(
      tester,
      (_, _, _) async => throw const RegistrationApiException(
        'Revisá los datos.',
        code: 'VALIDATION_ERROR',
        fieldErrors: {'firstName': 'Nombre inválido'},
      ),
    );
    await tester.enterText(find.byKey(const Key('edit-firstName')), 'Pilar');
    await save(tester);
    await tester.pumpAndSettle();
    expect(find.text('Nombre inválido'), findsOneWidget);
    expect(find.text('Pilar'), findsOneWidget);
  });
}
