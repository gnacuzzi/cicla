import 'support/medical_history_test_data.dart';

import 'dart:async';
import 'dart:typed_data';

import 'package:cicla_mobile/src/analysis/blood_analysis_document_screen.dart';
import 'package:cicla_mobile/src/analysis/blood_analysis_history_screen.dart';
import 'package:cicla_mobile/src/analysis/pending_analyses_screen.dart';
import 'package:cicla_mobile/src/analysis/blood_analysis_detail_screen.dart';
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
  testWidgets('lists every study newest first, grouped by year', (
    tester,
  ) async {
    final api = _AnalysisHistoryApi()
      ..analyses = [
        analysis(1, '2025-08-03', 'agosto.pdf', 820, 1),
        analysis(3, '2026-10-10', 'octubre.pdf', 3148, 5),
      ]
      ..otherStudies = [
        otherStudy(12, 'Ecografía transvaginal', DateTime(2026, 10, 12)),
        otherStudy(
          13,
          'Densitometría',
          null,
          category: OtherStudyCategory.other,
        ),
      ];

    await showAnalysisHistory(tester, api);

    double top(String key) => tester.getTopLeft(find.byKey(Key(key))).dy;
    expect(find.text('Estudios'), findsOneWidget);
    expect(find.text('2026'), findsOneWidget);
    expect(top('other-study-12'), lessThan(top('blood-analysis-3')));
    // Every study is titled by its type; only "Otro" shows its own name.
    expect(find.text('Ecografía transvaginal'), findsNothing);
    expect(find.text('Ecografía'), findsOneWidget);
    expect(find.text('12 de octubre'), findsOneWidget);
    expect(find.text('Análisis de sangre'), findsNWidgets(2));
    expect(find.text('10 de octubre · 5 resultados'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('blood-analysis-3')),
        matching: find.byIcon(Icons.bloodtype_outlined),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('other-study-12')),
        matching: find.byIcon(Icons.waves_rounded),
      ),
      findsOneWidget,
    );
    expect(find.text('Confirmados'), findsNothing);
    expect(find.text('Otros estudios'), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const Key('other-study-13')),
      250,
    );
    await tester.pumpAndSettle();
    expect(top('blood-analysis-1'), lessThan(top('other-study-13')));
    expect(find.text('SIN FECHA'), findsOneWidget);
    expect(find.text('Densitometría'), findsOneWidget);
    expect(find.text('Fecha sin informar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('filters the list by date and type through the backend', (
    tester,
  ) async {
    final api = _AnalysisHistoryApi()
      ..analyses = [analysis(3, '2026-10-10', 'octubre.pdf', 3148, 5)]
      ..otherStudies = [
        // "Este año" runs from 1 January to today, whenever the test runs.
        otherStudy(12, 'Ecografía transvaginal', DateTime(DateTime.now().year)),
        otherStudy(
          13,
          'Ecografía vieja',
          DateTime(DateTime.now().year - 1, 3, 2),
        ),
      ];
    await showAnalysisHistory(tester, api);
    expect(find.byKey(const Key('other-study-13')), findsOneWidget);

    await tester.tap(find.byKey(const Key('history-open-filters')));
    await tester.pumpAndSettle();
    expect(find.text('Filtrar estudios'), findsOneWidget);
    await tester.tap(find.byKey(const Key('history-filter-type-ultrasound')));
    await tester.tap(find.byKey(const Key('history-filter-preset-year')));
    await tester.pumpAndSettle();
    final apply = find.byKey(const Key('history-apply-filters'));
    await tester.ensureVisible(apply);
    await tester.pumpAndSettle();
    await tester.tap(apply);
    await tester.pumpAndSettle();

    expect(api.historyQueries.last.categories, ['ULTRASOUND']);
    expect(api.historyQueries.last.from, isNotNull);
    expect(find.byKey(const Key('other-study-12')), findsOneWidget);
    expect(find.byKey(const Key('other-study-13')), findsNothing);
    expect(find.byKey(const Key('blood-analysis-3')), findsNothing);
    expect(find.byKey(const Key('history-active-filters')), findsOneWidget);

    // Removing the filters shows every study again.
    await tester.tap(find.byKey(const Key('history-remove-filters')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('other-study-13')), findsOneWidget);
    expect(find.byKey(const Key('blood-analysis-3')), findsOneWidget);
    expect(find.byKey(const Key('history-active-filters')), findsNothing);
  });

  testWidgets('a filter without matches says so', (tester) async {
    final api = _AnalysisHistoryApi()
      ..otherStudies = [otherStudy(12, 'Ecografía', DateTime(2026, 10, 12))];
    await showAnalysisHistory(tester, api);
    await tester.tap(find.byKey(const Key('history-open-filters')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('history-filter-type-papSmear')));
    final apply = find.byKey(const Key('history-apply-filters'));
    await tester.ensureVisible(apply);
    await tester.pumpAndSettle();
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(
      find.text('No hay estudios para los filtros elegidos.'),
      findsOneWidget,
    );
    expect(find.text('Todavía no tenés estudios guardados.'), findsNothing);
  });

  testWidgets('deleting an other study from its detail refreshes the list', (
    tester,
  ) async {
    final api = _AnalysisHistoryApi()
      ..analyses = [analysis(1, '2026-10-01', 'sangre.pdf', 1000, 1)]
      ..otherStudies = [otherStudy(12, 'Ecografía', DateTime(2026, 9, 1))];
    await showAnalysisHistory(tester, api);
    await tester.tap(find.byKey(const Key('other-study-12')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('other-study-summary')), findsOneWidget);
    expect(find.text('original.pdf'), findsOneWidget);
    await tester.tap(find.byKey(const Key('delete-other-study')));
    await tester.pumpAndSettle();
    expect(find.text('¿Eliminar estudio?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-delete-other-study')));
    await tester.pumpAndSettle();
    expect(api.deletedOtherIds, [12]);
    expect(find.byKey(const Key('other-study-12')), findsNothing);
    expect(find.text('Eliminamos el estudio.'), findsOneWidget);
    expect(find.byKey(const Key('blood-analysis-1')), findsOneWidget);
    expect(api.calls, 2);
  });

  testWidgets('other study detail opens its original PDF', (tester) async {
    final api = _AnalysisHistoryApi()
      ..otherStudies = [otherStudy(12, 'Ecografía', DateTime(2026, 9, 1))];
    await showAnalysisHistory(tester, api);
    await tester.tap(find.byKey(const Key('other-study-12')));
    await tester.pumpAndSettle();
    expect(find.text('ECOGRAFÍA'), findsOneWidget);
    expect(find.text('1 de septiembre de 2026'), findsOneWidget);
    expect(find.text('PDF · 2.0 KB'), findsOneWidget);
    await tester.tap(find.byKey(const Key('open-other-study-document')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final document = tester.widget<BloodAnalysisDocumentScreen>(
      find.byType(BloodAnalysisDocumentScreen),
    );
    expect(document.isOtherStudy, isTrue);
    expect(document.allowDeletion, isFalse);
  });

  testWidgets('editing from the detail updates it and the list', (
    tester,
  ) async {
    final api = _AnalysisHistoryApi()
      ..otherStudies = [
        otherStudy(
          12,
          'Original',
          DateTime(2026, 10, 10),
          category: OtherStudyCategory.other,
        ),
      ];
    await showAnalysisHistory(tester, api);
    await tester.tap(find.byKey(const Key('other-study-12')));
    await tester.pumpAndSettle();
    expect(find.text('OTRO'), findsOneWidget);
    expect(find.text('Original'), findsOneWidget);
    await tester.tap(find.byKey(const Key('edit-other-study')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('edit-study-name')),
      'Nombre corregido',
    );
    await tester.tap(find.byKey(const Key('save-study-changes')));
    await tester.pumpAndSettle();
    expect(find.text('Nombre corregido'), findsOneWidget);
    expect(find.text('Actualizamos el estudio.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Nombre corregido'), findsOneWidget);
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
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 400));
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

    expect(find.text('Análisis'), findsOneWidget);
    expect(find.text('Ver PDF'), findsOneWidget);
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
    expect(find.text('Cancelar'), findsOneWidget);

    await tester.tap(find.byKey(const Key('cancel-delete-analysis')));
    await tester.pumpAndSettle();
    expect(api.deletedAnalysisIds, isEmpty);
    expect(find.text('Análisis'), findsOneWidget);

    await tester.tap(find.byKey(const Key('delete-analysis')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-delete-analysis')));
    await tester.pumpAndSettle();

    expect(api.deletedAnalysisIds, [47]);
    expect(find.text('Estudios'), findsOneWidget);
    expect(find.byKey(const Key('blood-analysis-47')), findsNothing);
    expect(find.text('Eliminamos el estudio.'), findsOneWidget);
  });

  testWidgets('pending banner shows the count and opens the review list', (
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
        BloodAnalysis(
          id: 38,
          status: 'PENDING_REVIEW',
          extractionStatus: 'FAILED',
          analysisDate: null,
          document: pending.document,
          results: const [],
        ),
      ];

    await showAnalysisHistory(tester, api);

    expect(find.text('Pendientes de revisión'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.byKey(const Key('pending-analysis-37')), findsNothing);
    await tester.tap(find.byKey(const Key('open-pending-analyses')));
    await tester.pumpAndSettle();
    expect(find.text('Leímos 1 resultado'), findsOneWidget);
    expect(
      find.text('No pudimos leerlo: cargá los datos a mano'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('review-pending-analysis-37')));
    await tester.pumpAndSettle();
    expect(find.text('Revisar análisis'), findsOneWidget);
    expect(find.text('pendiente.pdf'), findsOneWidget);
  });

  testWidgets('confirming a pending analysis opens its detail over Estudios', (
    tester,
  ) async {
    final api = _AnalysisHistoryApi()
      ..pendingAnalyses = [pendingAnalysis(resultId: 501, value: '92')];
    await showAnalysisHistory(tester, api);
    await tester.tap(find.byKey(const Key('open-pending-analyses')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('review-pending-analysis-37')));
    await tester.pumpAndSettle();
    final confirm = find.byKey(const Key('request-analysis-confirmation'));
    await tester.ensureVisible(confirm);
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-analysis')));
    await tester.pumpAndSettle();
    expect(api.confirmedIds, [37]);
    expect(
      tester
          .widget<BloodAnalysisDetailScreen>(
            find.byType(BloodAnalysisDetailScreen),
          )
          .analysisId,
      37,
    );
    expect(
      find.byType(PendingAnalysesScreen, skipOffstage: false),
      findsNothing,
    );

    // Leaving the detail returns to the updated list, not to Pendientes.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(BloodAnalysisDetailScreen), findsNothing);
    expect(find.text('Estudios'), findsOneWidget);
    expect(find.byKey(const Key('blood-analysis-37')), findsOneWidget);
    expect(find.byKey(const Key('open-pending-analyses')), findsNothing);
  });

  testWidgets('a pending PDF can be deleted after confirming', (tester) async {
    final api = _AnalysisHistoryApi()
      ..pendingAnalyses = [pendingAnalysis(resultId: 501, value: '92')];
    await showAnalysisHistory(tester, api);
    await tester.tap(find.byKey(const Key('open-pending-analyses')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('delete-pending-analysis-37')));
    await tester.pumpAndSettle();
    expect(find.text('¿Eliminar PDF?'), findsOneWidget);
    expect(find.textContaining('«pendiente.pdf»'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cancel-delete-pending-analysis')));
    await tester.pumpAndSettle();
    expect(api.deletedAnalysisIds, isEmpty);
    expect(find.byKey(const Key('pending-analysis-37')), findsOneWidget);

    await tester.tap(find.byKey(const Key('delete-pending-analysis-37')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-delete-pending-analysis')));
    await tester.pumpAndSettle();
    expect(api.deletedAnalysisIds, [37]);
    expect(find.byKey(const Key('pending-analysis-37')), findsNothing);
    expect(find.text('Eliminamos el PDF.'), findsOneWidget);
    expect(find.text('No tenés análisis pendientes.'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('open-pending-analyses')), findsNothing);
  });

  testWidgets('a failed deletion keeps the pending PDF', (tester) async {
    final api = _AnalysisHistoryApi()
      ..pendingAnalyses = [pendingAnalysis(resultId: 501, value: '92')]
      ..failDelete = true;
    await showAnalysisHistory(tester, api);
    await tester.tap(find.byKey(const Key('open-pending-analyses')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete-pending-analysis-37')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-delete-pending-analysis')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pending-analysis-37')), findsOneWidget);
    expect(
      find.text('No pudimos eliminar el PDF. Intentá de nuevo.'),
      findsOneWidget,
    );
  });

  testWidgets('reloads a pending analysis after returning from its review', (
    tester,
  ) async {
    final api = _AnalysisHistoryApi()
      ..pendingAnalyses = [pendingAnalysis(resultId: 501, value: '92')];
    await showAnalysisHistory(tester, api);
    await tester.tap(find.byKey(const Key('open-pending-analyses')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('review-pending-analysis-37')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('review-result-501')), findsOneWidget);

    api.pendingAnalyses = [pendingAnalysis(resultId: 701, value: 'corregido')];
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('review-pending-analysis-37')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('review-result-701')), findsOneWidget);
    expect(find.byKey(const Key('review-result-501')), findsNothing);

    api.pendingAnalyses = [];
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('No tenés análisis pendientes.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('open-pending-analyses')), findsNothing);
    expect(api.calls, 2);
  });

  testWidgets('choosing another type in upload explains it keeps the PDF', (
    tester,
  ) async {
    await showAnalysisHistory(tester, _AnalysisHistoryApi());
    await tester.tap(find.byTooltip('Cargar estudio'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('study-type-ULTRASOUND')));
    await tester.pumpAndSettle();
    expect(find.text('Cargar estudio'), findsWidgets);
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
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('Estudios'), findsOneWidget);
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

OtherStudy otherStudy(
  int id,
  String name,
  DateTime? date, {
  OtherStudyCategory category = OtherStudyCategory.ultrasound,
}) => OtherStudy(
  id: id,
  name: name,
  studyDate: date,
  category: category,
  document: const BloodAnalysisDocument(
    id: 99,
    fileName: 'original.pdf',
    contentType: 'application/pdf',
    sizeBytes: 2048,
  ),
  createdAt: DateTime.utc(2026, 10, 23),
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
  @override
  Future<MedicalHistoryData> getMedicalHistorySummary({
    DateTime? from,
    DateTime? to,
    Iterable<String> categories = const [],
  }) async => overviewProjection(
    await getMedicalHistory(from: from, to: to, categories: categories),
  );
  @override
  Future<StudyPageData> getStudyPage({
    DateTime? from,
    DateTime? to,
    Iterable<String> categories = const [],
    int limit = 20,
    String? cursor,
  }) async {
    await getBloodAnalyses();
    return pageProjection(
      await getMedicalHistory(from: from, to: to, categories: categories),
      limit: limit,
      cursor: cursor,
      pendingCount: (await getPendingBloodAnalyses()).length,
    );
  }

  _AnalysisHistoryApi()
    : super(config: const AppConfig(apiBaseUrl: 'http://localhost:8080'));

  List<BloodAnalysis> analyses = [];
  List<BloodAnalysis> pendingAnalyses = [];
  bool fail = false;
  bool failDelete = false;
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

  final historyQueries =
      <({DateTime? from, DateTime? to, List<String> categories})>[];

  /// Stands in for the backend's filtering of the history's studies.
  @override
  Future<MedicalHistoryData> getMedicalHistory({
    DateTime? from,
    DateTime? to,
    Iterable<String> categories = const [],
  }) async {
    historyQueries.add((from: from, to: to, categories: categories.toList()));
    bool included(DateTime? date, String category) =>
        (date == null
            ? from == null && to == null
            : (from == null || !date.isBefore(from)) &&
                  (to == null || !date.isAfter(to))) &&
        (categories.isEmpty || categories.contains(category));
    return MedicalHistoryData(
      currentContraceptive: null,
      menstruations: const [],
      biomarkers: const [],
      studies: [
        for (final analysis in analyses)
          if (included(analysis.date, 'BLOOD_ANALYSIS'))
            MedicalHistoryStudyData(
              type: 'BLOOD_ANALYSIS',
              date: analysis.date,
              analysis: analysis,
            ),
        for (final study in otherStudies)
          if (included(study.studyDate, study.category?.code ?? ''))
            MedicalHistoryStudyData(
              type: 'OTHER_STUDY',
              date: study.studyDate,
              otherStudy: study,
            ),
      ],
    );
  }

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

  final List<int> confirmedIds = [];

  @override
  Future<BloodAnalysis> confirmBloodAnalysis({
    required int analysisId,
    required int version,
    required DateTime analysisDate,
    required List<BloodAnalysisResultUpdate> results,
  }) async {
    confirmedIds.add(analysisId);
    final pending = pendingAnalyses.singleWhere(
      (analysis) => analysis.id == analysisId,
    );
    final confirmed = BloodAnalysis(
      id: analysisId,
      status: 'CONFIRMED',
      extractionStatus: pending.extractionStatus,
      analysisDate: analysisDate.toIso8601String().split('T').first,
      document: pending.document,
      results: pending.results,
    );
    pendingAnalyses = [
      for (final analysis in pendingAnalyses)
        if (analysis.id != analysisId) analysis,
    ];
    analyses = [...analyses, confirmed];
    return confirmed;
  }

  @override
  Future<BloodAnalysis> getBloodAnalysis(int analysisId) async {
    requestedAnalysisIds.add(analysisId);
    return analyses.singleWhere((analysis) => analysis.id == analysisId);
  }

  @override
  Future<void> deleteBloodAnalysis(int analysisId) async {
    if (failDelete) throw const CiclaApiException('Offline');
    deletedAnalysisIds.add(analysisId);
    analyses.removeWhere((analysis) => analysis.id == analysisId);
    pendingAnalyses = [
      for (final analysis in pendingAnalyses)
        if (analysis.id != analysisId) analysis,
    ];
  }
}
