import 'package:cicla_mobile/src/analysis/blood_analysis_review_screen.dart';
import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens the review over a launcher; [popped] receives what it closes with.
Future<void> _pushReview(
  WidgetTester tester,
  CiclaApiClient api,
  BloodAnalysis analysis,
  List<BloodAnalysis?> popped,
) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildCiclaTheme(),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async => popped.add(
                await Navigator.of(context).push<BloodAnalysis>(
                  MaterialPageRoute(
                    builder: (_) => BloodAnalysisReviewScreen(
                      apiClient: api,
                      analysis: analysis,
                    ),
                  ),
                ),
              ),
              child: const Text('Abrir revisión'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Abrir revisión'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows extracted data beside warnings and preserves bounds', (
    tester,
  ) async {
    final api = _ReviewApi();
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCiclaTheme(),
        home: BloodAnalysisReviewScreen(
          apiClient: api,
          analysis: _pendingAnalysis,
        ),
      ),
    );

    expect(find.text('Revisar análisis'), findsOneWidget);
    expect(find.text('laboratorio.pdf'), findsOneWidget);
    expect(find.text('Fecha del análisis'), findsOneWidget);
    expect(find.text('No informada'), findsOneWidget);
    expect(find.text('Anticuerpos'), findsOneWidget);
    expect(find.text('< 5'), findsOneWidget);
    expect(find.text('No se pudo identificar la unidad.'), findsOneWidget);
    expect(find.textContaining('Negativo'), findsOneWidget);
    expect(find.byKey(const Key('edit-analysis-data')), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    expect(
      tester.getSize(find.byKey(const Key('edit-analysis-data'))).height,
      tester
          .getSize(find.byKey(const Key('request-analysis-confirmation')))
          .height,
    );
    expect(
      tester.getCenter(find.text('Confirmar análisis')).dx,
      closeTo(
        tester
            .getCenter(find.byKey(const Key('request-analysis-confirmation')))
            .dx,
        0.1,
      ),
    );

    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('edit-analysis-data')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('edits and adds results before saving the pending draft', (
    tester,
  ) async {
    final api = _ReviewApi();
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCiclaTheme(),
        home: BloodAnalysisReviewScreen(
          apiClient: api,
          analysis: _pendingAnalysis,
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('edit-analysis-data')));
    await tester.pumpAndSettle();
    expect(find.text('Editar análisis'), findsOneWidget);
    expect(
      find.text('Rango de referencia informado por el laboratorio'),
      findsOneWidget,
    );
    expect(find.text('Rango mínimo'), findsNothing);
    expect(find.text('Rango máximo'), findsNothing);
    expect(find.byKey(const Key('save-analysis-corrections')), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const Key('cancel-analysis-edit'))).height,
      tester.getSize(find.byKey(const Key('save-analysis-corrections'))).height,
    );
    expect(
      tester.getCenter(find.text('Guardar cambios')).dx,
      closeTo(
        tester.getCenter(find.byKey(const Key('save-analysis-corrections'))).dx,
        0.1,
      ),
    );

    await tester.scrollUntilVisible(
      find.byKey(const Key('result-unit-501')),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(find.byKey(const Key('result-unit-501')), 'UI/mL');
    await tester.scrollUntilVisible(
      find.byKey(const Key('add-analysis-result')),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('add-analysis-result')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('result-name-new-0')),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(
      find.byKey(const Key('result-name-new-0')),
      'Vitamina D',
    );
    await tester.enterText(find.byKey(const Key('result-value-new-0')), '32');
    await tester.scrollUntilVisible(
      find.byKey(const Key('add-analysis-result')),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('add-analysis-result')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('result-name-new-1')),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(
      find.byKey(const Key('result-name-new-1')),
      'Ferritina',
    );
    await tester.enterText(find.byKey(const Key('result-value-new-1')), '45');
    await tester.tap(find.byKey(const Key('save-analysis-corrections')));
    await tester.pumpAndSettle();

    expect(api.savedResults, hasLength(3));
    expect(api.savedResults.first.id, 501);
    expect(api.savedResults.first.unit, 'UI/mL');
    expect(api.savedResults.first.valueType, 'NUMERIC_BOUND');
    expect(api.savedResults.first.referenceRange?.minimum, isNull);
    expect(api.savedResults.first.referenceRange?.maximum, isNull);
    expect(api.savedResults.first.referenceRange?.originalText, 'Negativo');
    expect(api.savedResults[1].id, isNull);
    expect(api.savedResults[1].originalName, 'Vitamina D');
    expect(api.savedResults[1].value, '32');
    expect(api.savedResults[2].id, isNull);
    expect(api.savedResults[2].originalName, 'Ferritina');
    expect(api.savedResults[2].value, '45');
    expect(find.text('Guardamos tus correcciones.'), findsOneWidget);
    expect(find.byKey(const Key('edit-analysis-data')), findsOneWidget);
  });

  testWidgets('shows clinical validation returned by the backend', (
    tester,
  ) async {
    final api = _ReviewApi();
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCiclaTheme(),
        home: BloodAnalysisReviewScreen(
          apiClient: api,
          analysis: _numericPendingAnalysis,
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('edit-analysis-data')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('result-value-601')),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(find.byKey(const Key('result-value-601')), 'hola');
    await tester.enterText(
      find.byKey(const Key('result-range-text-601')),
      'hola',
    );
    await tester.tap(find.byKey(const Key('save-analysis-corrections')));
    await tester.pumpAndSettle();

    expect(find.text('Revisá los resultados del análisis.'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('result-value-601')),
      -250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.text('Este resultado requiere un valor numérico.'),
      findsOneWidget,
    );
    expect(find.text('Ingresá un rango válido.'), findsOneWidget);
    expect(api.savedResults, isEmpty);
  });

  testWidgets('shows the complete multiline reference range while editing', (
    tester,
  ) async {
    final api = _ReviewApi();
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCiclaTheme(),
        home: BloodAnalysisReviewScreen(
          apiClient: api,
          analysis: _numericPendingAnalysis,
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('edit-analysis-data')));
    await tester.pumpAndSettle();
    final rangeFinder = find.byKey(const Key('result-range-text-601'));
    await tester.scrollUntilVisible(
      rangeFinder,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    final field = tester.widget<EditableText>(
      find.descendant(of: rangeFinder, matching: find.byType(EditableText)),
    );

    expect(field.controller.text, _multilineRange);
    expect(field.minLines, 1);
    expect(field.maxLines, 5);
  });

  testWidgets('back cancels editing before leaving the study', (tester) async {
    final api = _ReviewApi();
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCiclaTheme(),
        home: const Scaffold(body: Text('Estudios')),
      ),
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push<void>(
      MaterialPageRoute(
        builder: (_) => BloodAnalysisReviewScreen(
          apiClient: api,
          analysis: _numericPendingAnalysis,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('edit-analysis-data')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('result-value-601')),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(find.byKey(const Key('result-value-601')), '123');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.text('Revisar análisis'), findsOneWidget);
    expect(find.byKey(const Key('edit-analysis-data')), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    expect(api.savedResults, isEmpty);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Estudios'), findsOneWidget);
  });

  testWidgets('asks for confirmation before removing a result', (tester) async {
    final api = _ReviewApi();
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCiclaTheme(),
        home: BloodAnalysisReviewScreen(
          apiClient: api,
          analysis: _pendingAnalysis,
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('edit-analysis-data')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('remove-analysis-result-501')),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(ListView), const Offset(0, -120));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('remove-analysis-result-501')));
    await tester.pumpAndSettle();
    expect(find.text('¿Eliminar resultado?'), findsOneWidget);

    await tester.tap(find.byKey(const Key('cancel-remove-analysis-result')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('result-value-501')), findsOneWidget);

    await tester.tap(find.byKey(const Key('remove-analysis-result-501')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-remove-analysis-result')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('result-value-501')), findsNothing);
  });

  testWidgets('confirms the reviewed study and returns it to its caller', (
    tester,
  ) async {
    final api = _ReviewApi();
    final popped = <BloodAnalysis?>[];
    await _pushReview(tester, api, _numericPendingAnalysis, popped);

    await tester.tap(find.byKey(const Key('request-analysis-confirmation')));
    await tester.pumpAndSettle();
    expect(find.text('¿Confirmar análisis?'), findsOneWidget);
    expect(find.textContaining('se agregará a tu historial'), findsOneWidget);

    await tester.tap(find.byKey(const Key('cancel-analysis-confirmation')));
    await tester.pumpAndSettle();
    expect(api.confirmationCount, 0);
    expect(find.text('Revisar análisis'), findsOneWidget);

    await tester.tap(find.byKey(const Key('request-analysis-confirmation')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-analysis')));
    await tester.pumpAndSettle();

    expect(api.confirmationCount, 1);
    expect(api.confirmedResults, hasLength(1));
    expect(api.confirmedResults.single.originalName, 'Glucosa');
    // Estudios opens the detail, so leaving it returns to the list.
    expect(find.byType(BloodAnalysisReviewScreen), findsNothing);
    expect(popped.single!.id, _numericPendingAnalysis.id);
    expect(popped.single!.status, 'CONFIRMED');
  });

  testWidgets('allows confirmation when a result has no reference range', (
    tester,
  ) async {
    final api = _ReviewApi();
    final popped = <BloodAnalysis?>[];
    await _pushReview(
      tester,
      api,
      _pendingAnalysisWithoutReferenceRange,
      popped,
    );

    await tester.tap(find.byKey(const Key('request-analysis-confirmation')));
    await tester.pumpAndSettle();
    expect(find.text('¿Confirmar análisis?'), findsOneWidget);

    await tester.tap(find.byKey(const Key('confirm-analysis')));
    await tester.pumpAndSettle();

    expect(api.confirmationCount, 1);
    expect(api.confirmedResults.single.referenceRange, isNull);
    expect(popped.single!.status, 'CONFIRMED');
  });

  testWidgets('requires complete data before opening confirmation', (
    tester,
  ) async {
    final api = _ReviewApi();
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCiclaTheme(),
        home: BloodAnalysisReviewScreen(
          apiClient: api,
          analysis: _pendingAnalysis,
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('request-analysis-confirmation')));
    await tester.pumpAndSettle();

    expect(find.text('¿Confirmar análisis?'), findsNothing);
    expect(
      find.text('Agregá la fecha del análisis antes de confirmar.'),
      findsOneWidget,
    );
    expect(api.confirmationCount, 0);
  });

  testWidgets('identifies an empty legacy result when confirming', (
    tester,
  ) async {
    final api = _ReviewApi();
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCiclaTheme(),
        home: BloodAnalysisReviewScreen(
          apiClient: api,
          analysis: _pendingAnalysisWithEmptyResult,
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('request-analysis-confirmation')));
    await tester.pumpAndSettle();

    expect(find.text('¿Confirmar análisis?'), findsNothing);
    expect(
      find.text(
        'Hay un resultado vacío. Completalo o eliminalo antes de confirmar.',
      ),
      findsOneWidget,
    );
    expect(api.confirmationCount, 0);
  });
}

class _ReviewApi extends CiclaApiClient {
  _ReviewApi()
    : super(config: const AppConfig(apiBaseUrl: 'http://localhost:8080'));

  List<BloodAnalysisResultUpdate> savedResults = [];
  List<BloodAnalysisResultUpdate> confirmedResults = [];
  int confirmationCount = 0;
  BloodAnalysis? confirmedAnalysis;

  @override
  Future<BloodAnalysis> updatePendingBloodAnalysis({
    required int analysisId,
    required int version,
    required DateTime? analysisDate,
    required List<BloodAnalysisResultUpdate> results,
  }) async {
    if (results.any((result) => result.value == 'hola')) {
      throw const BloodAnalysisApiException(
        'Revisá los resultados del análisis.',
        code: 'VALIDATION_ERROR',
        fieldErrors: {
          'results[0].value': 'Este resultado requiere un valor numérico.',
          'results[0].referenceRange.originalText': 'Ingresá un rango válido.',
        },
      );
    }
    savedResults = results;
    return BloodAnalysis(
      id: analysisId,
      status: 'PENDING_REVIEW',
      extractionStatus: 'PARTIAL',
      analysisDate: analysisDate?.toIso8601String().split('T').first,
      document: _pendingAnalysis.document,
      results: [
        for (var index = 0; index < results.length; index++)
          BloodAnalysisResult(
            id: 501 + index,
            originalName: results[index].originalName,
            value: results[index].value,
            valueType: index == 0 ? 'NUMERIC_BOUND' : 'NUMERIC',
            unit: results[index].unit,
            referenceRange: results[index].referenceRange,
            classification: 'UNCLASSIFIED',
          ),
      ],
    );
  }

  @override
  Future<BloodAnalysis> confirmBloodAnalysis({
    required int analysisId,
    required int version,
    required DateTime analysisDate,
    required List<BloodAnalysisResultUpdate> results,
  }) async {
    confirmationCount++;
    confirmedResults = results;
    confirmedAnalysis = BloodAnalysis(
      id: analysisId,
      status: 'CONFIRMED',
      extractionStatus: 'COMPLETED',
      analysisDate: analysisDate.toIso8601String().split('T').first,
      document: _numericPendingAnalysis.document,
      results: [
        for (var index = 0; index < results.length; index++)
          BloodAnalysisResult(
            id: results[index].id ?? 700 + index,
            originalName: results[index].originalName,
            value: results[index].value,
            valueType: results[index].valueType ?? 'UNKNOWN',
            unit: results[index].unit,
            referenceRange: results[index].referenceRange,
            classification: results[index].classification,
          ),
      ],
    );
    return confirmedAnalysis!;
  }

  @override
  Future<BloodAnalysis> getBloodAnalysis(int analysisId) async =>
      confirmedAnalysis ?? _numericPendingAnalysis;
}

const _pendingAnalysis = BloodAnalysis(
  id: 37,
  status: 'PENDING_REVIEW',
  extractionStatus: 'PARTIAL',
  analysisDate: null,
  document: BloodAnalysisDocument(
    id: 81,
    fileName: 'laboratorio.pdf',
    contentType: 'application/pdf',
    sizeBytes: 3148,
  ),
  results: [
    BloodAnalysisResult(
      id: 501,
      originalName: 'Anticuerpos',
      value: '< 5',
      valueType: 'NUMERIC_BOUND',
      unit: null,
      referenceRange: BloodAnalysisReferenceRange(
        minimum: null,
        maximum: null,
        originalText: 'Negativo',
      ),
      classification: 'UNCLASSIFIED',
    ),
  ],
  extractionIssues: [
    BloodAnalysisExtractionIssue(
      resultId: null,
      field: 'analysisDate',
      code: 'DATE_NOT_EXTRACTED',
      message: 'No se pudo identificar la fecha.',
    ),
    BloodAnalysisExtractionIssue(
      resultId: 501,
      field: 'unit',
      code: 'UNIT_NOT_EXTRACTED',
      message: 'No se pudo identificar la unidad.',
    ),
  ],
);

const _numericPendingAnalysis = BloodAnalysis(
  id: 38,
  status: 'PENDING_REVIEW',
  extractionStatus: 'COMPLETED',
  analysisDate: '2026-10-10',
  document: BloodAnalysisDocument(
    id: 82,
    fileName: 'glucosa.pdf',
    contentType: 'application/pdf',
    sizeBytes: 2048,
  ),
  results: [
    BloodAnalysisResult(
      id: 601,
      originalName: 'Glucosa',
      value: '92',
      valueType: 'NUMERIC',
      unit: 'mg/dL',
      referenceRange: BloodAnalysisReferenceRange(
        minimum: null,
        maximum: null,
        originalText: _multilineRange,
      ),
      classification: 'UNCLASSIFIED',
    ),
  ],
);

const _pendingAnalysisWithoutReferenceRange = BloodAnalysis(
  id: 39,
  status: 'PENDING_REVIEW',
  extractionStatus: 'PARTIAL',
  analysisDate: '2026-10-10',
  document: BloodAnalysisDocument(
    id: 83,
    fileName: 'sin-rango.pdf',
    contentType: 'application/pdf',
    sizeBytes: 1024,
  ),
  results: [
    BloodAnalysisResult(
      id: 701,
      originalName: 'Índice aterogénico',
      value: '2,4',
      valueType: 'NUMERIC',
      unit: null,
      referenceRange: null,
      classification: 'UNCLASSIFIED',
    ),
  ],
  extractionIssues: [
    BloodAnalysisExtractionIssue(
      resultId: 701,
      field: 'referenceRange',
      code: 'RANGE_NOT_EXTRACTED',
      message: 'No se pudo identificar el rango de referencia.',
    ),
  ],
);

const _pendingAnalysisWithEmptyResult = BloodAnalysis(
  id: 40,
  status: 'PENDING_REVIEW',
  extractionStatus: 'PARTIAL',
  analysisDate: '2026-10-10',
  document: BloodAnalysisDocument(
    id: 84,
    fileName: 'resultado-vacio.pdf',
    contentType: 'application/pdf',
    sizeBytes: 1024,
  ),
  results: [
    BloodAnalysisResult(
      id: 801,
      originalName: 'Glucosa',
      value: '92',
      valueType: 'NUMERIC',
      unit: 'mg/dL',
      referenceRange: null,
      classification: 'UNCLASSIFIED',
    ),
    BloodAnalysisResult(
      id: 802,
      originalName: '',
      value: '',
      valueType: 'UNKNOWN',
      unit: null,
      referenceRange: null,
      classification: 'UNCLASSIFIED',
    ),
  ],
);

const _multilineRange =
    '70-99\nGlucemia en ayuno alterada: 100-125\nEmbarazadas: 70-92\nSegún ADA 2016';
