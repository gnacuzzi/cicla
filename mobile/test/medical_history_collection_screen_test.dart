import 'dart:async';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/history/medical_history_collection_screen.dart';
import 'package:cicla_mobile/src/history/medical_history_controller.dart';
import 'package:cicla_mobile/src/history/medical_history_documents.dart';
import 'package:cicla_mobile/src/history/medical_history_state.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final collection in MedicalHistoryCollection.values) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        '${collection.name} hides stale or partial data during refresh and retries with filters at scale $scale',
        (tester) async {
          await tester.binding.setSurfaceSize(const Size(390, 844));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final api = _Api();
          final controller = MedicalHistoryController(apiClient: api);
          addTearDown(controller.dispose);
          final filters = MedicalHistoryFilters(
            dateRange: MedicalHistoryDateRange(
              from: DateTime(2026, 9, 1),
              to: DateTime(2026, 9, 30),
            ),
            studyCategories: {MedicalHistoryStudyCategory.ultrasound},
          );
          controller.setFilters(filters);
          await controller.load();
          await tester.pumpWidget(
            MaterialApp(
              theme: buildCiclaTheme(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: MedicalHistoryCollectionScreen(
                collection: collection,
                controller: controller,
                apiClient: api,
                onOpenStudy: (_) {},
                onEditOtherStudy: (_) {},
                onOpenMeasurements: (_) {},
              ),
            ),
          );
          await tester.pumpAndSettle();
          final content = collection == MedicalHistoryCollection.documents
              ? find.byKey(const Key('history-document-otherStudy-7'))
              : find.text(
                  'No hay biomarcadores asociados a los PDFs seleccionados.',
                );
          expect(content, findsOneWidget);

          // Four successful sources cannot mask the remaining incomplete query.
          final pending = Completer<List<SymptomRegistration>>();
          api.symptoms = pending.future;
          await tester.tap(
            find.byWidgetPredicate(
              (widget) =>
                  widget is IconButton &&
                  widget.tooltip == 'Actualizar historia médica',
            ),
          );
          await tester.pump();
          expect(find.byType(CircularProgressIndicator), findsOneWidget);
          expect(find.byType(MedicalHistoryDocuments), findsNothing);
          expect(find.byType(MedicalHistoryBiomarkers), findsNothing);
          expect(
            find.text('No hay PDFs para los filtros elegidos.'),
            findsNothing,
          );
          expect(content, findsNothing);
          expect(controller.state.snapshot, isNull);
          expect(
            tester
                .widget<IconButton>(
                  find.byWidgetPredicate(
                    (widget) =>
                        widget is IconButton &&
                        widget.tooltip == 'Actualizar historia médica',
                  ),
                )
                .onPressed,
            isNull,
          );

          pending.completeError(
            const CiclaApiException('No se pudo consultar síntomas.'),
          );
          await tester.pumpAndSettle();
          expect(find.byType(CircularProgressIndicator), findsNothing);
          expect(
            find.text('No pudimos cargar tu historia médica.'),
            findsOneWidget,
          );
          expect(content, findsNothing);
          expect(find.byType(MedicalHistoryDocuments), findsNothing);
          expect(find.byType(MedicalHistoryBiomarkers), findsNothing);
          expect(controller.state.filters, same(filters));
          expect(
            find.byKey(const Key('history-active-filters')),
            findsOneWidget,
          );

          api.symptoms = null;
          final retry = find.text('Reintentar');
          await Scrollable.ensureVisible(tester.element(retry), alignment: 0.5);
          await tester.pumpAndSettle();
          await tester.tap(retry);
          await tester.pumpAndSettle();
          expect(
            find.text('No pudimos cargar tu historia médica.'),
            findsNothing,
          );
          expect(content, findsOneWidget);
          expect(controller.state.filters, same(filters));
          expect(controller.state.view!.studies.single.identity.id, 7);
          expect(
            find.byKey(const Key('history-active-filters')),
            findsOneWidget,
          );
          expect(api.studyCalls, 3);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}

class _Api extends CiclaApiClient {
  _Api() : super(config: const AppConfig(apiBaseUrl: 'http://localhost:8080'));

  Future<List<SymptomRegistration>>? symptoms;
  int studyCalls = 0;

  @override
  Future<ContraceptiveSelection?> getCurrentContraceptive() async => null;

  @override
  Future<List<PeriodRegistration>> getPeriods() async => [];

  @override
  Future<List<SymptomRegistration>> getSymptoms([DateTime? date]) async =>
      await (symptoms ?? Future.value(<SymptomRegistration>[]));

  @override
  Future<List<BloodAnalysis>> getBloodAnalyses() async => [];

  @override
  Future<List<OtherStudy>> getOtherStudies() async {
    studyCalls++;
    return [
      OtherStudy(
        id: 7,
        name: 'Ecografía de control',
        document: const BloodAnalysisDocument(
          id: 7,
          fileName: 'ecografia.pdf',
          contentType: 'application/pdf',
          sizeBytes: 100,
        ),
        createdAt: DateTime(2026, 10, 1),
        studyDate: DateTime(2026, 9, 20),
        category: OtherStudyCategory.ultrasound,
      ),
    ];
  }
}
