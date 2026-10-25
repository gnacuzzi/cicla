import 'package:cicla_mobile/src/theme/cicla_retained_scroll_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final userScrolls in [false, true]) {
    testWidgets(
      'late content growth ${userScrolls ? 'respects a new user scroll' : 'restores the consultation position'}',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final content = ValueNotifier((ready: true, rows: 30));
        addTearDown(content.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ValueListenableBuilder(
                valueListenable: content,
                builder: (context, value, _) => CiclaRetainedScrollView(
                  contentReady: value.ready,
                  children: [
                    if (!value.ready)
                      const Text('Cargando')
                    else
                      for (var row = 0; row < value.rows; row++)
                        SizedBox(height: 100, child: Text('Registro $row')),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final position = tester
            .state<ScrollableState>(find.byType(Scrollable))
            .position;
        position.jumpTo(1200);
        await tester.pumpAndSettle();
        content.value = (ready: false, rows: 0);
        await tester.pumpAndSettle();
        expect(find.text('Registro 12'), findsNothing);
        content.value = (ready: true, rows: 16);
        await tester.pumpAndSettle();
        expect(position.pixels, closeTo(position.maxScrollExtent, 0.1));
        expect(position.pixels, lessThan(1200));
        if (userScrolls) {
          await tester.drag(find.byType(ListView), const Offset(0, 200));
          await tester.pumpAndSettle();
        }
        final shorterPosition = position.pixels;
        content.value = (ready: true, rows: 30);
        await tester.pumpAndSettle();
        expect(
          position.pixels,
          closeTo(userScrolls ? shorterPosition : 1200, 0.1),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
