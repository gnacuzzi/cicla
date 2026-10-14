import 'package:cicla_mobile/src/analysis/blood_analysis_review_screen.dart';
import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows extracted data beside warnings and preserves bounds', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCiclaTheme(),
        home: BloodAnalysisReviewScreen(
          apiClient: _ReviewApi(),
          analysis: _pendingAnalysis,
        ),
      ),
    );

    expect(find.text('Revisar estudio'), findsOneWidget);
    expect(find.text('laboratorio.pdf'), findsOneWidget);
    expect(find.text('Fecha del análisis'), findsOneWidget);
    expect(find.text('No se pudo identificar'), findsOneWidget);
    expect(find.text('Anticuerpos'), findsOneWidget);
    expect(find.text('< 5'), findsOneWidget);
    expect(find.text('No se pudo identificar la unidad.'), findsOneWidget);
    expect(find.text('Rango de referencia: Negativo'), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();

    expect(find.textContaining('todavía no están confirmados'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _ReviewApi extends CiclaApiClient {
  _ReviewApi()
    : super(config: const AppConfig(apiBaseUrl: 'http://localhost:8080'));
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
