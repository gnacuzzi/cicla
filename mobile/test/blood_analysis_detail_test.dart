import 'dart:typed_data';
import 'dart:async';

import 'package:cicla_mobile/src/analysis/blood_analysis_detail_screen.dart';
import 'package:cicla_mobile/src/analysis/blood_analysis_document_screen.dart';
import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> showDetail(WidgetTester tester, CiclaApiClient api) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildCiclaTheme(),
      home: BloodAnalysisDetailScreen(apiClient: api, analysisId: 47),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the document, results, ranges and classifications', (
    tester,
  ) async {
    await showDetail(tester, _DetailApi());

    expect(find.text('10 de octubre de 2026'), findsOneWidget);
    expect(find.text('laboratorio.pdf'), findsOneWidget);
    expect(find.text('Glucosa en sangre'), findsOneWidget);
    expect(find.text('92 mg/dL'), findsOneWidget);
    expect(find.text('Dentro del rango'), findsOneWidget);
    expect(find.text('Rango de referencia: 70 - 100'), findsOneWidget);
    expect(find.text('Hemoglobina'), findsOneWidget);
    expect(find.text('Alto'), findsOneWidget);
  });

  testWidgets('failed detail load can retry', (tester) async {
    final api = _DetailApi()..failDetail = true;
    await showDetail(tester, api);
    expect(find.text('No pudimos cargar este estudio.'), findsOneWidget);

    api.failDetail = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();

    expect(find.text('Glucosa en sangre'), findsOneWidget);
    expect(api.detailCalls, 2);
  });

  testWidgets('edits a confirmed analysis and refreshes its detail', (
    tester,
  ) async {
    final api = _DetailApi();
    await showDetail(tester, api);

    await tester.tap(find.byKey(const Key('edit-confirmed-analysis')));
    await tester.pumpAndSettle();

    expect(find.text('Editar estudio'), findsOneWidget);
    expect(find.text('Corregí los datos del estudio'), findsOneWidget);
    expect(
      find.byKey(const Key('request-analysis-confirmation')),
      findsNothing,
    );

    final valueField = find.byKey(const Key('result-value-501'));
    await tester.scrollUntilVisible(
      valueField,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(valueField, '105');
    await tester.tap(find.byKey(const Key('save-analysis-corrections')));
    await tester.pumpAndSettle();

    expect(api.confirmedUpdates, 1);
    expect(
      api.updatedResults.firstWhere((result) => result.id == 501).value,
      '105',
    );
    expect(find.text('Detalle del estudio'), findsOneWidget);
    expect(find.text('105 mg/dL'), findsOneWidget);
    expect(find.text('Guardamos tus correcciones.'), findsOneWidget);
  });

  testWidgets('keeps the detail open when deletion fails', (tester) async {
    final api = _DetailApi()..failDeletion = true;
    await showDetail(tester, api);

    await tester.tap(find.byKey(const Key('delete-analysis')));
    await tester.pumpAndSettle();
    expect(find.text('¿Eliminar estudio?'), findsOneWidget);
    expect(find.textContaining('documento PDF'), findsOneWidget);

    await tester.tap(find.byKey(const Key('confirm-delete-analysis')));
    await tester.pumpAndSettle();

    expect(api.deletedAnalysisIds, [47]);
    expect(find.text('Detalle del estudio'), findsOneWidget);
    expect(
      find.text('No pudimos eliminar el estudio. Intentá de nuevo.'),
      findsOneWidget,
    );
  });

  Future<void> openDeletableStudy(WidgetTester tester, _DetailApi api) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCiclaTheme(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push<bool>(
              MaterialPageRoute(
                builder: (_) => BloodAnalysisDocumentScreen(
                  apiClient: api,
                  analysisId: 12,
                  fileName: 'original.pdf',
                  displayName: 'Mi ecografía',
                  isOtherStudy: true,
                  allowDeletion: true,
                  viewerBuilder: (_, _) => const Text('Contenido original'),
                ),
              ),
            ),
            child: const Text('Abrir estudio'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir estudio'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'cancel deletion preserves the document; confirmed deletion returns',
    (tester) async {
      final api = _DetailApi();
      await openDeletableStudy(tester, api);
      await tester.tap(find.byKey(const Key('delete-other-study')));
      await tester.pumpAndSettle();
      expect(find.textContaining('«Mi ecografía»'), findsOneWidget);
      await tester.tap(find.byKey(const Key('cancel-delete-other-study')));
      await tester.pumpAndSettle();
      expect(api.deletedOtherIds, isEmpty);
      expect(find.text('Contenido original'), findsOneWidget);
      await tester.tap(find.byKey(const Key('delete-other-study')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-delete-other-study')));
      await tester.pumpAndSettle();
      expect(api.deletedOtherIds, [12]);
      expect(find.text('Abrir estudio'), findsOneWidget);
    },
  );

  testWidgets(
    'failed deletion preserves PDF and allows retry; pending deletion blocks duplicates and back',
    (tester) async {
      final api = _DetailApi()..failOtherDeletion = true;
      await openDeletableStudy(tester, api);
      Future<void> confirm() async {
        await tester.tap(find.byKey(const Key('delete-other-study')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('confirm-delete-other-study')));
      }

      await confirm();
      await tester.pumpAndSettle();
      expect(find.text('Contenido original'), findsOneWidget);
      expect(
        find.text('No pudimos eliminar el estudio. Intentá de nuevo.'),
        findsOneWidget,
      );
      api.failOtherDeletion = false;
      api.deletionPending = Completer<void>();
      await confirm();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('delete-other-study')))
            .onPressed,
        isNull,
      );
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text('Contenido original'), findsOneWidget);
      expect(api.deletedOtherIds, [12, 12]);
      api.deletionPending!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Abrir estudio'), findsOneWidget);
    },
  );

  testWidgets('downloads the document before building its viewer', (
    tester,
  ) async {
    final api = _DetailApi();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCiclaTheme(),
        home: BloodAnalysisDocumentScreen(
          apiClient: api,
          analysisId: 47,
          fileName: 'laboratorio.pdf',
          viewerBuilder: (bytes, fileName) =>
              Center(child: Text('$fileName · ${bytes.length} bytes')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('laboratorio.pdf · 4 bytes'), findsOneWidget);
    expect(api.documentCalls, 1);
  });

  testWidgets('other study viewer requests its own document endpoint', (
    tester,
  ) async {
    final api = _DetailApi();
    await tester.pumpWidget(
      MaterialApp(
        home: BloodAnalysisDocumentScreen(
          apiClient: api,
          analysisId: 12,
          fileName: 'ecografia.pdf',
          isOtherStudy: true,
          viewerBuilder: (bytes, name) => Text('$name · ${bytes.length} bytes'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('ecografia.pdf · 3 bytes'), findsOneWidget);
    expect(api.otherDocumentCalls, 1);
    expect(api.documentCalls, 0);
  });

  testWidgets('missing other study offers return instead of retry', (
    tester,
  ) async {
    final api = _DetailApi()..missingOtherDocument = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => BloodAnalysisDocumentScreen(
                  apiClient: api,
                  analysisId: 12,
                  fileName: 'original.pdf',
                  displayName: 'Control',
                  isOtherStudy: true,
                  viewerBuilder: (_, _) => const Text('PDF'),
                ),
              ),
            ),
            child: const Text('Abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Control'), findsOneWidget);
    expect(find.text('Este estudio ya no está disponible.'), findsOneWidget);
    expect(find.text('Reintentar'), findsNothing);
    await tester.tap(find.text('Volver a estudios'));
    await tester.pumpAndSettle();
    expect(find.text('Abrir'), findsOneWidget);
    expect(api.otherDocumentCalls, 1);
  });

  testWidgets(
    'page controls respect first and last page and report navigation',
    (tester) async {
      int? destination;
      Future<void> showPage(int page, int count) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PdfPageNavigation(
              page: page,
              pageCount: count,
              onGoToPage: (value) => destination = value,
            ),
          ),
        ),
      );
      await showPage(1, 3);
      expect(find.text('Página 1 de 3'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.chevron_left),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.widgetWithIcon(IconButton, Icons.chevron_right));
      expect(destination, 2);
      await showPage(3, 3);
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.chevron_right),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.widgetWithIcon(IconButton, Icons.chevron_left));
      expect(destination, 2);
      await showPage(1, 1);
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.chevron_left),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.chevron_right),
            )
            .onPressed,
        isNull,
      );
    },
  );

  testWidgets('failed document load can retry', (tester) async {
    final api = _DetailApi()..failDocument = true;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCiclaTheme(),
        home: BloodAnalysisDocumentScreen(
          apiClient: api,
          analysisId: 47,
          fileName: 'laboratorio.pdf',
          viewerBuilder: (_, _) => const SizedBox(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('No pudimos abrir el documento original.'),
      findsOneWidget,
    );

    api.failDocument = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();

    expect(api.documentCalls, 2);
    expect(find.text('No pudimos abrir el documento original.'), findsNothing);
  });
}

class _DetailApi extends CiclaApiClient {
  _DetailApi()
    : super(config: const AppConfig(apiBaseUrl: 'http://localhost:8080'));

  final List<int> deletedOtherIds = [];
  bool failOtherDeletion = false;
  Completer<void>? deletionPending;

  @override
  Future<void> deleteOtherStudy(int studyId) async {
    deletedOtherIds.add(studyId);
    if (failOtherDeletion) throw const CiclaApiException('Offline');
    await deletionPending?.future;
  }

  bool missingOtherDocument = false;
  bool failDetail = false;
  bool failDocument = false;
  bool failDeletion = false;
  int detailCalls = 0;
  int documentCalls = 0;
  int otherDocumentCalls = 0;

  @override
  Future<Uint8List> getOtherStudyDocument(int studyId) async {
    otherDocumentCalls++;
    if (missingOtherDocument) throw const OtherStudyNotFoundException();
    return Uint8List.fromList([1, 2, 3]);
  }

  int confirmedUpdates = 0;
  List<BloodAnalysisResultUpdate> updatedResults = [];
  final List<int> deletedAnalysisIds = [];

  @override
  Future<BloodAnalysis> getBloodAnalysis(int analysisId) async {
    detailCalls++;
    if (failDetail) throw const CiclaApiException('Offline');
    return _analysis;
  }

  @override
  Future<Uint8List> getBloodAnalysisDocument(int analysisId) async {
    documentCalls++;
    if (failDocument) throw const CiclaApiException('Offline');
    return Uint8List.fromList(const [0x25, 0x50, 0x44, 0x46]);
  }

  @override
  Future<void> deleteBloodAnalysis(int analysisId) async {
    deletedAnalysisIds.add(analysisId);
    if (failDeletion) throw const CiclaApiException('Offline');
  }

  @override
  Future<BloodAnalysis> updateConfirmedBloodAnalysis({
    required int analysisId,
    required DateTime analysisDate,
    required List<BloodAnalysisResultUpdate> results,
  }) async {
    confirmedUpdates++;
    updatedResults = results;
    return BloodAnalysis(
      id: analysisId,
      status: 'CONFIRMED',
      extractionStatus: 'COMPLETED',
      analysisDate: analysisDate.toIso8601String().split('T').first,
      document: _analysis.document,
      results: [
        for (final result in results)
          BloodAnalysisResult(
            id: result.id ?? 700,
            originalName: result.originalName,
            value: result.value,
            valueType: result.valueType ?? 'UNKNOWN',
            unit: result.unit,
            referenceRange: result.referenceRange,
            classification: result.value == '105'
                ? 'ABOVE_RANGE'
                : 'WITHIN_RANGE',
          ),
      ],
    );
  }
}

final _analysis = BloodAnalysis(
  id: 47,
  status: 'CONFIRMED',
  extractionStatus: 'COMPLETED',
  analysisDate: '2026-10-10',
  document: const BloodAnalysisDocument(
    id: 81,
    fileName: 'laboratorio.pdf',
    contentType: 'application/pdf',
    sizeBytes: 3148,
  ),
  results: const [
    BloodAnalysisResult(
      id: 501,
      originalName: 'Glucosa en sangre',
      value: '92',
      valueType: 'NUMERIC',
      unit: 'mg/dL',
      referenceRange: BloodAnalysisReferenceRange(
        minimum: '70',
        maximum: '100',
        originalText: '70 - 100',
      ),
      classification: 'WITHIN_RANGE',
    ),
    BloodAnalysisResult(
      id: 502,
      originalName: 'Hemoglobina',
      value: '16.2',
      valueType: 'NUMERIC',
      unit: 'g/dL',
      referenceRange: BloodAnalysisReferenceRange(
        minimum: '12',
        maximum: '15.5',
        originalText: null,
      ),
      classification: 'ABOVE_RANGE',
    ),
  ],
);
