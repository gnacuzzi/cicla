import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/contraception/contraceptive_profile_card.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'contraception_api_test.dart' show selectionJson;

void main() {
  testWidgets('shows current method and brand, refreshing after reviewing it', (
    tester,
  ) async {
    var name = 'Marca A';
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCiclaTheme(),
        home: Scaffold(
          body: ContraceptiveProfileCard(
            loadCurrent: () async =>
                ContraceptiveSelection.fromJson(selectionJson(name: name)),
            onOpen: () async {
              name = 'Marca B';
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pastillas'), findsOneWidget);
    expect(find.text('Marca A'), findsOneWidget);
    await tester.tap(find.byKey(const Key('open-contraception')));
    await tester.pumpAndSettle();
    expect(find.text('Marca B'), findsOneWidget);
    expect(find.text('Marca A'), findsNothing);
  });

  testWidgets('explicit NONE is distinct from not having selected a method', (
    tester,
  ) async {
    ContraceptiveSelection? current;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCiclaTheme(),
        home: Scaffold(
          body: ContraceptiveProfileCard(
            loadCurrent: () async => current,
            onOpen: () async {
              current = ContraceptiveSelection.fromJson(
                selectionJson(code: 'NONE', name: null),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Elegí tu método actual'), findsOneWidget);
    await tester.tap(find.byKey(const Key('open-contraception')));
    await tester.pumpAndSettle();
    expect(find.text('Sin método anticonceptivo'), findsOneWidget);
    expect(find.text('Elegí tu método actual'), findsNothing);
  });

  testWidgets(
    'loading error keeps access available without claiming no selection',
    (tester) async {
      var opened = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildCiclaTheme(),
          home: Scaffold(
            body: ContraceptiveProfileCard(
              loadCurrent: () async => throw const CiclaApiException('Offline'),
              onOpen: () async {
                opened = true;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ver método e historial'), findsOneWidget);
      expect(find.text('Elegí tu método actual'), findsNothing);
      await tester.tap(find.byKey(const Key('open-contraception')));
      await tester.pumpAndSettle();
      expect(opened, isTrue);
    },
  );
}
