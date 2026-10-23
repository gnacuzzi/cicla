import 'dart:async';
import 'dart:typed_data';

import 'package:cicla_mobile/src/analysis/blood_analysis_history_screen.dart';
import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> showAnalysisHistory(
  WidgetTester tester,
  CiclaApiClient api,
) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildCiclaTheme(),
      home: BloodAnalysisHistoryScreen(apiClient: api),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows confirmed analyses newest first with document summary', (
    tester,
  ) async {
    final api = _AnalysisHistoryApi()
      ..analyses = [
        analysis(1, '2026-08-03', 'agosto.pdf', 820, 1),
        analysis(3, '2026-10-10', 'octubre.pdf', 3148, 5),
        analysis(2, '2026-09-12', 'septiembre.pdf', 2048, 2),
      ];

    await showAnalysisHistory(tester, api);

    final cards = tester.widgetList<Container>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.key.toString().contains('blood-analysis-'),
      ),
    );
    expect(cards.take(2).map((card) => card.key), [
      const Key('blood-analysis-3'),
      const Key('blood-analysis-2'),
    ]);
    expect(find.text('Análisis de sangre'), findsOneWidget);
    expect(find.text('10 de octubre de 2026'), findsOneWidget);
    expect(find.text('5 resultados'), findsOneWidget);
    expect(find.text('octubre.pdf'), findsOneWidget);
    expect(find.text('3.1 KB'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('blood-analysis-1')),
      250,
    );
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.byKey(const Key('blood-analysis-2'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const Key('blood-analysis-1'))).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'deleting an other study refreshes history without affecting blood studies',
    (tester) async {
      final api = _AnalysisHistoryApi()
        ..analyses = [analysis(1, '2026-10-01', 'sangre.pdf', 1000, 1)]
        ..otherStudies = [
          OtherStudy(
            id: 12,
            name: 'Ecografía',
            document: const BloodAnalysisDocument(
              id: 99,
              fileName: 'original.pdf',
              contentType: 'application/pdf',
              sizeBytes: 100,
            ),
            createdAt: DateTime.utc(2026, 10, 23),
          ),
        ];
      await showAnalysisHistory(tester, api);
      await tester.tap(find.byKey(const Key('other-study-12')));
      // La descarga pendiente no impide eliminar el estudio desde su pantalla.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const Key('delete-other-study')));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const Key('confirm-delete-other-study')));
      await tester.pumpAndSettle();
      expect(api.deletedOtherIds, [12]);
      expect(find.byKey(const Key('other-study-12')), findsNothing);
      expect(find.text('Eliminamos el estudio.'), findsOneWidget);
      expect(find.text('sangre.pdf'), findsOneWidget);
      expect(api.calls, 2);
    },
  );

  testWidgets('saved other studies appear immediately without confirmation', (
    tester,
  ) async {
    final api = _AnalysisHistoryApi()
      ..otherStudies = [
        OtherStudy(
          id: 12,
          name: 'Ecografía.pdf',
          document: const BloodAnalysisDocument(
            id: 99,
            fileName: 'Ecografía.pdf',
            contentType: 'application/pdf',
            sizeBytes: 2048,
          ),
          createdAt: DateTime.utc(2026, 10, 23),
        ),
      ];
    await showAnalysisHistory(tester, api);
    expect(find.byKey(const Key('other-study-12')), findsOneWidget);
    expect(find.text('Ecografía.pdf'), findsOneWidget);
    expect(find.text('Otros estudios'), findsOneWidget);
    expect(find.text('Todavía no tenés estudios guardados.'), findsNothing);
  });

  testWidgets('other study card shows its category and actual study date', (
    tester,
  ) async {
    final api = _AnalysisHistoryApi()
      ..otherStudies = [
        OtherStudy(
          id: 12,
          name: 'eco.pdf',
          studyDate: DateTime(2026, 10, 10),
          category: OtherStudyCategory.ultrasound,
          document: const BloodAnalysisDocument(
            id: 99,
            fileName: 'eco.pdf',
            contentType: 'application/pdf',
            sizeBytes: 2048,
          ),
          createdAt: DateTime.utc(2026, 10, 23),
        ),
      ];
    await showAnalysisHistory(tester, api);
    expect(find.textContaining('Ecografía · 10 oct 2026'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('other-study-12')),
        matching: find.byIcon(Icons.waves_outlined),
      ),
      findsOneWidget,
    );
  });

  testWidgets('pencil saves a correction and refreshes the study card', (
    tester,
  ) async {
    final api = _AnalysisHistoryApi()
      ..otherStudies = [
        OtherStudy(
          id: 12,
          name: 'Original',
          studyDate: DateTime(2026, 10, 10),
          category: OtherStudyCategory.ultrasound,
          document: const BloodAnalysisDocument(
            id: 99,
            fileName: 'original.pdf',
            contentType: 'application/pdf',
            sizeBytes: 2048,
          ),
          createdAt: DateTime.utc(2026, 10, 23),
        ),
      ];
    await showAnalysisHistory(tester, api);
    await tester.tap(find.byKey(const Key('edit-other-study-12')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('edit-study-name')),
      'Nombre corregido',
    );
    await tester.tap(find.byKey(const Key('save-study-changes')));
    await tester.pumpAndSettle();
    expect(find.text('Nombre corregido'), findsOneWidget);
    expect(find.text('Actualizamos el estudio.'), findsOneWidget);
    expect(api.calls, 2);
    expect(api.otherStudies.single.document.fileName, 'original.pdf');
  });

  testWidgets('empty history explains when analyses will appear', (
    tester,
  ) async {
    await showAnalysisHistory(tester, _AnalysisHistoryApi());

    expect(find.text('Todavía no tenés estudios guardados.'), findsOneWidget);
    expect(find.text('Confirmado'), findsNothing);
  });

  testWidgets('failed load can retry and pull to refresh', (tester) async {
    final api = _AnalysisHistoryApi()..fail = true;
    await showAnalysisHistory(tester, api);
    expect(find.text('No pudimos cargar tus estudios.'), findsOneWidget);

    api.fail = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Todavía no tenés estudios guardados.'), findsOneWidget);

    api.analyses = [analysis(1, '2026-10-10', 'laboratorio.pdf', 3148, 5)];
    await tester.drag(find.byType(ListView), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('blood-analysis-1')), findsOneWidget);
    expect(api.calls, 3);
  });

  testWidgets('opens the selected analysis detail', (tester) async {
    final selected = analysis(47, '2026-10-10', 'laboratorio.pdf', 3148, 1);
    final api = _AnalysisHistoryApi()..analyses = [selected];

    await showAnalysisHistory(tester, api);
    await tester.tap(find.byKey(const Key('blood-analysis-47')));
    await tester.pumpAndSettle();

    expect(find.text('Detalle del estudio'), findsOneWidget);
    expect(find.text('Documento original'), findsOneWidget);
    expect(api.requestedAnalysisIds, [47]);
  });

  testWidgets('deletes an analysis after explicit confirmation', (
    tester,
  ) async {
    final selected = analysis(47, '2026-10-10', 'laboratorio.pdf', 3148, 1);
    final api = _AnalysisHistoryApi()..analyses = [selected];
    await showAnalysisHistory(tester, api);

    await tester.tap(find.byKey(const Key('blood-analysis-47')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete-analysis')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Cerrar'), findsOneWidget);
    expect(find.text('Cancelar'), findsNothing);

    await tester.tap(find.byKey(const Key('cancel-delete-analysis')));
    await tester.pumpAndSettle();
    expect(api.deletedAnalysisIds, isEmpty);
    expect(find.text('Detalle del estudio'), findsOneWidget);

    await tester.tap(find.byKey(const Key('delete-analysis')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-delete-analysis')));
    await tester.pumpAndSettle();

    expect(api.deletedAnalysisIds, [47]);
    expect(find.text('Estudios médicos'), findsOneWidget);
    expect(find.byKey(const Key('blood-analysis-47')), findsNothing);
    expect(find.text('Eliminamos el estudio.'), findsOneWidget);
  });

  testWidgets('shows pending analyses and reopens their review', (
    tester,
  ) async {
    final pending = analysis(37, '2026-10-10', 'pendiente.pdf', 1200, 1);
    final api = _AnalysisHistoryApi()
      ..pendingAnalyses = [
        BloodAnalysis(
          id: pending.id,
          status: 'PENDING_REVIEW',
          extractionStatus: 'PARTIAL',
          analysisDate: pending.analysisDate,
          document: pending.document,
          results: pending.results,
        ),
      ];

    await showAnalysisHistory(tester, api);

    expect(find.text('Pendientes de revisión'), findsOneWidget);
    expect(find.byKey(const Key('pending-analysis-37')), findsOneWidget);
    await tester.tap(find.byKey(const Key('pending-analysis-37')));
    await tester.pumpAndSettle();
    expect(find.text('Revisar estudio'), findsOneWidget);
    expect(find.text('pendiente.pdf'), findsOneWidget);
  });

  testWidgets('reloads a pending analysis after returning from its review', (
    tester,
  ) async {
    final api = _AnalysisHistoryApi()
      ..pendingAnalyses = [pendingAnalysis(resultId: 501, value: '92')];
    await showAnalysisHistory(tester, api);

    await tester.tap(find.byKey(const Key('pending-analysis-37')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('review-result-501')), findsOneWidget);

    api.pendingAnalyses = [pendingAnalysis(resultId: 701, value: 'corregido')];
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(api.calls, 2);
    await tester.tap(find.byKey(const Key('pending-analysis-37')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('review-result-701')), findsOneWidget);
    expect(find.byKey(const Key('review-result-501')), findsNothing);
  });

  testWidgets('other study opens the document-only upload flow', (
    tester,
  ) async {
    await showAnalysisHistory(tester, _AnalysisHistoryApi());
    await tester.tap(find.byTooltip('Cargar estudio'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Otro estudio'));
    await tester.pumpAndSettle();
    expect(find.text('Cargar otro estudio'), findsOneWidget);
    expect(find.textContaining('sin extraer ni interpretar'), findsOneWidget);
  });

  testWidgets('reloads history after returning from upload with back arrow', (
    tester,
  ) async {
    final api = _AnalysisHistoryApi();
    await showAnalysisHistory(tester, api);
    expect(api.calls, 1);

    await tester.tap(find.byTooltip('Cargar estudio'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Análisis de sangre'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('Estudios médicos'), findsOneWidget);
    expect(api.calls, 2);
  });
}

BloodAnalysis analysis(
  int id,
  String date,
  String fileName,
  int sizeBytes,
  int resultCount,
) => BloodAnalysis(
  id: id,
  status: 'CONFIRMED',
  extractionStatus: 'COMPLETED',
  analysisDate: date,
  document: BloodAnalysisDocument(
    id: id + 100,
    fileName: fileName,
    contentType: 'application/pdf',
    sizeBytes: sizeBytes,
  ),
  results: List.generate(
    resultCount,
    (index) => BloodAnalysisResult(
      id: id * 100 + index,
      originalName: 'Resultado $index',
      value: '$index',
      valueType: 'NUMERIC',
      unit: null,
      referenceRange: null,
      classification: 'UNCLASSIFIED',
    ),
  ),
);

BloodAnalysis pendingAnalysis({required int resultId, required String value}) =>
    BloodAnalysis(
      id: 37,
      status: 'PENDING_REVIEW',
      extractionStatus: 'PARTIAL',
      analysisDate: '2026-10-10',
      document: const BloodAnalysisDocument(
        id: 137,
        fileName: 'pendiente.pdf',
        contentType: 'application/pdf',
        sizeBytes: 1200,
      ),
      results: [
        BloodAnalysisResult(
          id: resultId,
          originalName: 'Glucosa',
          value: value,
          valueType: 'NUMERIC',
          unit: 'mg/dL',
          referenceRange: null,
          classification: 'UNCLASSIFIED',
        ),
      ],
    );

class _AnalysisHistoryApi extends CiclaApiClient {
  _AnalysisHistoryApi()
    : super(config: const AppConfig(apiBaseUrl: 'http://localhost:8080'));

  List<BloodAnalysis> analyses = [];
  List<BloodAnalysis> pendingAnalyses = [];
  bool fail = false;
  int calls = 0;
  final List<int> requestedAnalysisIds = [];
  final List<int> deletedAnalysisIds = [];

  List<OtherStudy> otherStudies = [];
  final List<int> deletedOtherIds = [];

  @override
  Future<Uint8List> getOtherStudyDocument(int studyId) =>
      Completer<Uint8List>().future;

  @override
  Future<void> deleteOtherStudy(int studyId) async {
    deletedOtherIds.add(studyId);
    otherStudies.removeWhere((study) => study.id == studyId);
  }

  @override
  Future<OtherStudy> updateOtherStudy({
    required int studyId,
    required String name,
    required DateTime studyDate,
    required OtherStudyCategory category,
  }) async {
    final index = otherStudies.indexWhere((study) => study.id == studyId);
    final original = otherStudies[index];
    final updated = OtherStudy(
      id: studyId,
      name: name,
      studyDate: studyDate,
      category: category,
      document: original.document,
      createdAt: original.createdAt,
    );
    otherStudies[index] = updated;
    return updated;
  }

  @override
  Future<List<OtherStudy>> getOtherStudies() async => otherStudies;

  @override
  Future<List<BloodAnalysis>> getBloodAnalyses() async {
    calls++;
    if (fail) throw const CiclaApiException('Offline');
    return analyses;
  }

  @override
  Future<List<BloodAnalysis>> getPendingBloodAnalyses() async {
    if (fail) throw const CiclaApiException('Offline');
    return pendingAnalyses;
  }

  @override
  Future<BloodAnalysis> getBloodAnalysis(int analysisId) async {
    requestedAnalysisIds.add(analysisId);
    return analyses.singleWhere((analysis) => analysis.id == analysisId);
  }

  @override
  Future<void> deleteBloodAnalysis(int analysisId) async {
    deletedAnalysisIds.add(analysisId);
    analyses.removeWhere((analysis) => analysis.id == analysisId);
  }
}
