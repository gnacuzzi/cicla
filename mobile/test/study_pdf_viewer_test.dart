import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cicla_mobile/src/analysis/blood_analysis_document_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    // Flutter tests on macOS must explicitly load the library built by the native hook.
    final nativeLibrary = File('build/native_assets/macos/libpdfium.dylib');
    if (Platform.isMacOS && nativeLibrary.existsSync()) {
      Pdfrx.pdfiumModulePath = nativeLibrary.absolute.path;
    }
    await pdfrxInitialize();
  });

  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(finder, findsOneWidget);
  }

  testWidgets('real PDF page count and controls follow the viewer', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StudyPdfViewer(
            bytes: _twoPagePdf(),
            fileName: 'two-pages.pdf',
            onRetry: () {},
          ),
        ),
      ),
    );
    await waitFor(tester, find.text('Página 1 de 2'));
    await tester.tap(find.widgetWithIcon(IconButton, Icons.chevron_right));
    await waitFor(tester, find.text('Página 2 de 2'));
    await tester.tap(find.widgetWithIcon(IconButton, Icons.chevron_left));
    await waitFor(tester, find.text('Página 1 de 2'));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('unreadable PDF shows a localized error and retry action', (
    tester,
  ) async {
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StudyPdfViewer(
            bytes: Uint8List.fromList(utf8.encode('invalid PDF')),
            fileName: 'invalid.pdf',
            onRetry: () => retries++,
          ),
        ),
      ),
    );
    await waitFor(
      tester,
      find.text('No pudimos mostrar este PDF. Intentá abrirlo de nuevo.'),
    );
    expect(find.byType(PdfPageNavigation), findsNothing);
    await tester.tap(find.text('Reintentar'));
    expect(retries, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}

Uint8List _twoPagePdf() {
  final pdf = StringBuffer('%PDF-1.4\n');
  final offsets = <int>[0];
  final objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 400] /Resources << >> >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 400] /Resources << >> >>',
  ];
  for (var i = 0; i < objects.length; i++) {
    offsets.add(pdf.length);
    pdf.write('${i + 1} 0 obj\n${objects[i]}\nendobj\n');
  }
  final xref = pdf.length;
  pdf.write('xref\n0 5\n0000000000 65535 f \n');
  for (final offset in offsets.skip(1)) {
    pdf.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
  }
  pdf.write('trailer\n<< /Size 5 /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n');
  return Uint8List.fromList(utf8.encode(pdf.toString()));
}
