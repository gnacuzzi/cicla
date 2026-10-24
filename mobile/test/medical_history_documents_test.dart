import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cicla_mobile/src/analysis/blood_analysis_document_screen.dart';
import 'package:cicla_mobile/src/analysis/blood_analysis_detail_screen.dart';
import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/history/medical_history_screen.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pdfrx/pdfrx.dart';

Future<void> _show(
  WidgetTester tester,
  _Backend backend, {
  double scale = 1,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildCiclaTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: MedicalHistoryScreen(apiClient: backend.api),
    ),
  );
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    find.byKey(const Key('medical-history-documents')),
    200,
  );
  await tester.pumpAndSettle();
}

Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(finder, findsOneWidget);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final library = File('build/native_assets/macos/libpdfium.dylib');
    if (Platform.isMacOS && library.existsSync()) {
      Pdfrx.pdfiumModulePath = library.absolute.path;
    }
    await pdfrxInitialize();
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'lists confirmed PDFs by clinical date with readable metadata at scale $scale',
      (tester) async {
        final backend = _Backend();
        await _show(tester, backend, scale: scale);
        expect(
          find.byKey(const Key('history-document-bloodAnalysis-9')),
          findsNothing,
        );
        final all = find.byKey(const Key('history-all-documents'));
        await tester.ensureVisible(all);
        await tester.pumpAndSettle();
        await tester.tap(all);
        await tester.pumpAndSettle();
        const keys = [
          'history-document-otherStudy-7',
          'history-document-bloodAnalysis-7',
          'history-document-otherStudy-8',
          'history-document-bloodAnalysis-9',
        ];
        final positions = [
          for (final key in keys) tester.getTopLeft(find.byKey(Key(key))).dy,
        ];
        expect(positions, orderedEquals([...positions]..sort()));
        expect(find.text('borrador.pdf'), findsNothing);
        expect(find.text('1 nov 2026'), findsNothing);
        final ultrasound = find.byKey(
          const Key('history-document-otherStudy-7'),
        );
        for (final label in [
          'Ecografía de control',
          'Ecografía',
          '10 oct 2026',
          'ecografia_original.pdf',
          'PDF · 2.0 KB',
        ]) {
          expect(
            find.descendant(of: ultrasound, matching: find.text(label)),
            findsOneWidget,
          );
        }
        final blood = find.byKey(const Key('history-document-bloodAnalysis-7'));
        for (final label in [
          'sangre.pdf',
          'Análisis de sangre',
          '1 oct 2026',
          'PDF · 1.0 KB',
        ]) {
          expect(
            find.descendant(of: blood, matching: find.text(label)),
            findsOneWidget,
          );
        }
        expect(find.text('Categoría sin informar'), findsOneWidget);
        expect(find.text('Otro'), findsNothing);
        for (final key in keys) {
          await tester.ensureVisible(find.byKey(Key(key)));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        expect(find.byType(Scrollable), findsOneWidget);
        expect(
          backend.requests.where((path) => path.endsWith('/document')),
          isEmpty,
        );
      },
    );
  }

  testWidgets(
    'blood study opens its full detail before the original PDF and preserves source identity',
    (tester) async {
      final backend = _Backend();
      await _show(tester, backend);
      for (final source in [
        (
          key: 'history-document-otherStudy-7',
          path: '/api/other-studies/7/document',
          other: true,
          file: 'ecografia_original.pdf',
          marker: 'ULTRASOUND ORIGINAL',
        ),
        (
          key: 'history-document-bloodAnalysis-7',
          path: '/api/analyses/7/document',
          other: false,
          file: 'sangre.pdf',
          marker: 'BLOOD ORIGINAL',
        ),
      ]) {
        final tile = find.byKey(Key(source.key));
        await tester.ensureVisible(tile);
        await tester.tap(tile);
        if (!source.other) {
          await tester.pumpAndSettle();
          expect(find.byType(BloodAnalysisDetailScreen), findsOneWidget);
          expect(find.text('Detalle del estudio'), findsOneWidget);
          expect(backend.requests.last, '/api/analyses/7');
          expect(
            backend.requests.where((path) => path == source.path),
            isEmpty,
          );
          for (final label in [
            'Resultado sin asociación',
            'Resultado con rango ambiguo',
            'Resultado con límite',
          ]) {
            await tester.scrollUntilVisible(find.text(label), 200);
            expect(find.text(label), findsOneWidget);
          }
          expect(find.text('< 5 mg/dL'), findsOneWidget);
          final original = find.byKey(const Key('open-analysis-document'));
          await tester.scrollUntilVisible(original, -200);
          await tester.ensureVisible(original);
          await tester.tap(original);
        }
        await _waitFor(tester, find.text('Página 1 de 1'));
        final screen = tester.widget<BloodAnalysisDocumentScreen>(
          find.byType(BloodAnalysisDocumentScreen),
        );
        expect(screen.analysisId, 7);
        expect(screen.isOtherStudy, source.other);
        expect(screen.fileName, source.file);
        expect(backend.requests.last, source.path);
        final viewer = tester.widget<StudyPdfViewer>(
          find.byType(StudyPdfViewer),
        );
        expect(viewer.bytes, orderedEquals(backend.pdfs[source.path]!));
        final document = tester
            .widget<PdfViewer>(find.byType(PdfViewer))
            .documentRef
            .resolveListenable()
            .document;
        expect(document, isNotNull);
        final text = await tester.runAsync(
          () => document!.pages.single.loadText(),
        );
        expect(text?.fullText, contains(source.marker));

        await tester.pageBack();
        await tester.pumpAndSettle();
        if (!source.other) {
          expect(find.byType(BloodAnalysisDetailScreen), findsOneWidget);
          await tester.pageBack();
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(
            find.byKey(const Key('medical-history-documents')),
            200,
          );
          await tester.ensureVisible(tile);
        }
        expect(find.byType(MedicalHistoryScreen), findsOneWidget);
        expect(tile.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('download failure retries the same original document', (
    tester,
  ) async {
    final backend = _Backend()..failDownload = true;
    await _show(tester, backend);
    final tile = find.byKey(const Key('history-document-otherStudy-7'));
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(
      find.text('No pudimos abrir el documento original.'),
      findsOneWidget,
    );
    backend.failDownload = false;
    await tester.tap(find.text('Reintentar'));
    await _waitFor(tester, find.text('Página 1 de 1'));
    expect(
      backend.requests.where((path) => path == '/api/other-studies/7/document'),
      hasLength(2),
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'empty account explains the absence of PDFs without offering drafts',
    (tester) async {
      final backend = _Backend()..empty = true;
      await _show(tester, backend);
      expect(
        find.text('Todavía no tenés PDFs en tu historia médica.'),
        findsOneWidget,
      );
      expect(find.text('borrador.pdf'), findsNothing);
      expect(
        backend.requests.where((path) => path.endsWith('/document')),
        isEmpty,
      );
    },
  );
}

class _Backend {
  late final api = CiclaApiClient(
    config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
    httpClient: MockClient(_respond),
  )..setAccessToken('document-session');
  final requests = <String>[];
  final pdfs = {
    '/api/analyses/7/document': _pdf('BLOOD ORIGINAL'),
    '/api/other-studies/7/document': _pdf('ULTRASOUND ORIGINAL'),
  };
  bool empty = false;
  bool failDownload = false;

  Future<http.Response> _respond(http.Request request) async {
    expectSync(request.method, 'GET');
    expectSync(request.headers['Authorization'], 'Bearer document-session');
    final path = request.url.path;
    requests.add(path);
    if (path == '/api/contraception/current') return http.Response('', 204);
    if (path.endsWith('/document')) {
      if (failDownload) return http.Response('', 500);
      return http.Response.bytes(
        pdfs[path]!,
        200,
        headers: {'content-type': 'application/pdf'},
      );
    }
    final Object body = switch (path) {
      '/api/analyses/7' => _analysis(7, '2026-10-01', 'sangre.pdf'),
      '/api/periods' || '/api/symptoms' => [],
      '/api/analyses' => [
        if (!empty) ...[
          _analysis(9, '2026-01-05', 'enero.pdf'),
          _analysis(7, '2026-10-01', 'sangre.pdf'),
        ],
        _analysis(8, null, 'borrador.pdf', confirmed: false),
      ],
      '/api/other-studies' =>
        empty
            ? []
            : [
                _study(8, '2026-09-15', category: null),
                _study(7, '2026-10-10'),
              ],
      _ => throw StateError('Unexpected request: $path'),
    };
    return http.Response(
      jsonEncode(body),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }
}

Map<String, dynamic> _analysis(
  int id,
  String? date,
  String file, {
  bool confirmed = true,
}) => {
  'id': id,
  'status': confirmed ? 'CONFIRMED' : 'PENDING_REVIEW',
  'extractionStatus': 'COMPLETED',
  'analysisDate': date,
  'document': {
    'id': id,
    'fileName': file,
    'contentType': 'application/pdf',
    'sizeBytes': 1024,
  },
  'results': id == 7
      ? [
          {
            'id': 701,
            'originalName': 'Resultado sin asociación',
            'value': 'Negativo',
            'valueType': 'QUALITATIVE',
            'classification': 'UNCLASSIFIED',
            'classificationReason': 'NON_NUMERIC_VALUE',
          },
          {
            'id': 702,
            'originalName': 'Resultado con rango ambiguo',
            'value': '32',
            'valueType': 'NUMERIC',
            'unit': 'ng/mL',
            'referenceRange': {
              'originalText': 'Rango según condición informada en el PDF',
            },
            'classification': 'UNCLASSIFIED',
            'classificationReason': 'AMBIGUOUS_REFERENCE_RANGE',
            'association': {
              'status': 'AMBIGUOUS',
              'reason': 'MULTIPLE_MATCHES',
              'biomarkerCode': null,
            },
          },
          {
            'id': 703,
            'originalName': 'Resultado con límite',
            'value': '< 5',
            'valueType': 'NUMERIC_BOUND',
            'unit': 'mg/dL',
            'classification': 'UNCLASSIFIED',
            'classificationReason': 'BOUNDED_VALUE',
          },
        ]
      : [],
};

Map<String, dynamic> _study(
  int id,
  String date, {
  String? category = 'ULTRASOUND',
}) => {
  'id': id,
  'name': id == 7 ? 'Ecografía de control' : 'Estudio anterior',
  'studyDate': date,
  'category': category,
  'createdAt': '2026-11-01T12:00:00Z',
  'document': {
    'id': id,
    'fileName': 'ecografia_original.pdf',
    'contentType': 'application/pdf',
    'sizeBytes': 2048,
  },
};

Uint8List _pdf(String marker) {
  final stream = 'BT /F1 12 Tf 30 350 Td ($marker) Tj ET';
  final objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 400] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
    '<< /Length ${stream.length} >>\nstream\n$stream\nendstream',
  ];
  final pdf = StringBuffer('%PDF-1.4\n');
  final offsets = [0];
  for (var index = 0; index < objects.length; index++) {
    offsets.add(pdf.length);
    pdf.write('${index + 1} 0 obj\n${objects[index]}\nendobj\n');
  }
  final xref = pdf.length;
  pdf.write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n');
  for (final offset in offsets.skip(1)) {
    pdf.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
  }
  pdf.write(
    'trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n',
  );
  return Uint8List.fromList(ascii.encode(pdf.toString()));
}
