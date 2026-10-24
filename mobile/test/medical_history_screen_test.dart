import 'package:cicla_mobile/src/history/medical_history_screen.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _showHistory(WidgetTester tester, {double textScale = 1}) async {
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
      home: const MedicalHistoryScreen(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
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
