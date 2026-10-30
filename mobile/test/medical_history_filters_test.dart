import 'dart:async';

import 'package:cicla_mobile/src/analysis/biomarker_evolution_chart.dart';
import 'package:cicla_mobile/src/analysis/biomarker_evolution_screen.dart';
import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/calendar/calendar_dates.dart';
import 'package:cicla_mobile/src/calendar/cicla_date_picker.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/history/medical_history_biomarker_row.dart';
import 'package:cicla_mobile/src/history/medical_history_screen.dart';
import 'package:cicla_mobile/src/history/medical_history_summary.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/medical_history_test_data.dart';

final _month = DateTime(DateTime.now().year, DateTime.now().month);
DateTime _day(int day) => DateTime(_month.year, _month.month, day);
String _date(int day) => dateKey(_day(day));

Future<void> _show(WidgetTester tester, _Api api, {double scale = 1}) async {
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
      home: MedicalHistoryScreen(apiClient: api),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  if ((key.startsWith('history-filter-') || key == 'history-clear-filters') &&
      find.byKey(const Key('history-filter-from')).evaluate().isEmpty) {
    final open = find.byKey(const Key('history-open-filters'));
    await tester.scrollUntilVisible(open, -300);
    await Scrollable.ensureVisible(tester.element(open), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(open);
    await tester.pumpAndSettle();
  }
  final target = find.byKey(Key(key));
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(target, -200);
  }
  await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _pick(WidgetTester tester, String field, int day) async {
  await _tap(tester, 'history-filter-$field');
  await tester.tap(find.byKey(Key('picker-day-${_date(day)}')));
  await tester.tap(find.byKey(const Key('confirm-date')));
  await tester.pumpAndSettle();
}

Future<void> _section(WidgetTester tester, String section) async {
  await tester.scrollUntilVisible(
    find.byKey(Key('medical-history-$section')),
    200,
  );
  await tester.pumpAndSettle();
}

List<int> _periodIds(WidgetTester tester) => tester
    .widgetList<MedicalHistoryMenstruationSummary>(
      find.byType(MedicalHistoryMenstruationSummary),
    )
    .map((summary) => summary.menstruation.period.id)
    .toList();

/// How many hemoglobin results the history's filters leave.
int _hemoglobinCount(WidgetTester tester) => tester
    .widget<MedicalHistoryBiomarkerRow>(
      find.byKey(const ValueKey('history-biomarker-HGB')),
    )
    .biomarker
    .count;

Future<void> _refresh(WidgetTester tester) async {
  unawaited(
    tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator).last)
        .onRefresh(),
  );
  await tester.pumpAndSettle();
}

Finder _dateValue(String field, int day) => find.descendant(
  of: find.byKey(Key('history-filter-$field')),
  matching: find.text(shortDateLabel(_day(day))),
);

void main() {
  testWidgets(
    'summary limits recent graphs and PDFs; full screens keep filters and source navigation',
    (tester) async {
      await _show(tester, _ManyApi());
      await _section(tester, 'biomarkers');
      expect(_visibleCodes(tester), ['E', 'D', 'C']);
      expect(find.byKey(const Key('history-biomarker-A')), findsNothing);
      await _pick(tester, 'from', 1);
      await _pick(tester, 'to', 22);
      await _tap(tester, 'history-apply-filters');
      await _section(tester, 'biomarkers');
      expect(_visibleCodes(tester), ['D', 'C', 'B']);
      await _tap(tester, 'history-all-biomarkers');
      expect(_visibleCodes(tester), ['D', 'C', 'B', 'A']);
      expect(find.byKey(const Key('history-active-filters')), findsOneWidget);
      await _tap(tester, 'history-biomarker-A');
      expect(
        find.byKey(const Key('evolution-measurement-101'), skipOffstage: false),
        findsOneWidget,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(_visibleCodes(tester), ['D', 'C', 'B', 'A']);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(_visibleCodes(tester), ['D', 'C', 'B']);
      await _section(tester, 'documents');
      expect(
        find.byKey(const Key('history-document-bloodAnalysis-1')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('history-document-bloodAnalysis-4')),
        findsOneWidget,
      );
      await _tap(tester, 'history-all-documents');
      expect(
        find.byKey(const Key('history-document-bloodAnalysis-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('history-document-bloodAnalysis-5')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('history-document-otherStudy-7')),
        findsNothing,
      );
      await _tap(tester, 'history-document-bloodAnalysis-1');
      expect(find.text('Análisis'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('history-active-filters')), findsOneWidget);
      await _pick(tester, 'to', 10);
      await _tap(tester, 'history-apply-filters');
      expect(
        find.byKey(const Key('history-document-bloodAnalysis-4')),
        findsNothing,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _section(tester, 'biomarkers');
      expect(_visibleCodes(tester), ['B', 'A']);
      expect(find.byKey(const Key('history-all-biomarkers')), findsNothing);
      await _section(tester, 'documents');
      expect(find.byKey(const Key('history-all-documents')), findsOneWidget);
      expect(
        find.byKey(const Key('history-document-bloodAnalysis-1')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('closing the filter panel discards uncommitted changes', (
    tester,
  ) async {
    await _show(tester, _Api());
    await _pick(tester, 'from', 1);
    await _pick(tester, 'to', 14);
    await _tap(tester, 'history-apply-filters');
    final applied = tester
        .widget<Text>(find.byKey(const Key('history-active-filters')))
        .data;
    await _pick(tester, 'to', 20);
    await Scrollable.ensureVisible(
      tester.element(find.byTooltip('Cerrar filtros')),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Cerrar filtros'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('history-active-filters'))).data,
      applied,
    );
    await _tap(tester, 'history-open-filters');
    expect(_dateValue('from', 1), findsOneWidget);
    expect(_dateValue('to', 14), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'date interval selects older menstruations and restricts PDFs and chart sources',
    (tester) async {
      final api = _Api();
      await _show(tester, api);
      await _pick(tester, 'from', 1);
      await _pick(tester, 'to', 14);
      await _tap(tester, 'history-apply-filters');
      await _section(tester, 'contraceptive');
      expect(find.text('Pastillas'), findsOneWidget);
      await _section(tester, 'menstruations');
      expect(_periodIds(tester), [3, 2, 1]);
      final menstruation = tester.widget<MedicalHistoryMenstruationSummary>(
        find.byKey(const Key('medical-history-menstruation-3')),
      );
      expect(menstruation.menstruation.frequencies.single.days, 2);
      await _section(tester, 'biomarkers');
      expect(_hemoglobinCount(tester), 2);
      await _section(tester, 'documents');
      expect(
        find.byKey(const Key('history-document-bloodAnalysis-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('history-document-bloodAnalysis-2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('history-document-otherStudy-7')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('history-document-bloodAnalysis-3')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('history-document-otherStudy-8')),
        findsNothing,
      );
      expect(api.periodCalls, 2);
    },
  );

  testWidgets(
    'study types are shared between Historia and studies without affecting biomarkers',
    (tester) async {
      final api = _Api();
      await _show(tester, api);
      await _tap(tester, 'history-filter-type-ultrasound');
      await _tap(tester, 'history-apply-filters');
      await _section(tester, 'biomarkers');
      expect(_hemoglobinCount(tester), 3);
      await _tap(tester, 'history-biomarker-HGB');
      final chart = tester.widget<BiomarkerEvolutionChart>(
        find.byType(BiomarkerEvolutionChart),
      );
      expect(chart.series.points, hasLength(3));
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _section(tester, 'documents');
      await _tap(tester, 'history-all-documents');
      expect(
        find.byKey(const Key('history-document-otherStudy-7')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('history-document-bloodAnalysis-1')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('history-document-otherStudy-8')),
        findsNothing,
      );

      // Back in Historia, the studies section keeps the selected type.
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('history-active-filters')),
        -250,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('history-active-filters')), findsOneWidget);
      await _section(tester, 'menstruations');
      expect(_periodIds(tester), [4, 3, 2]);
      await _section(tester, 'biomarkers');
      expect(_hemoglobinCount(tester), 3);
      await _section(tester, 'documents');
      expect(
        find.byKey(const Key('history-document-bloodAnalysis-3')),
        findsNothing,
      );
    },
  );

  testWidgets('all periods inherit dates and preserve study types on return', (
    tester,
  ) async {
    final api = _Api();
    await _show(tester, api);
    await _pick(tester, 'from', 1);
    await _pick(tester, 'to', 14);
    await _tap(tester, 'history-filter-type-ultrasound');
    await _tap(tester, 'history-apply-filters');
    await _section(tester, 'menstruations');
    expect(find.text('ÚLTIMOS PERÍODOS'), findsOneWidget);
    await _tap(tester, 'history-all-periods');
    expect(find.byKey(const Key('history-add-period')), findsNothing);
    expect(api.periodRanges.single, (_day(1), _day(14)));
    expect(find.byKey(const Key('history-active-filters')), findsOneWidget);
    expect(find.byKey(const Key('history-period-4')), findsNothing);
    expect(find.byKey(const Key('history-period-3')), findsOneWidget);
    await _tap(tester, 'history-remove-filters');
    expect(find.byKey(const Key('history-period-4')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tap(tester, 'history-open-filters');
    expect(
      tester
          .widget<FilterChip>(
            find.byKey(const Key('history-filter-type-ultrasound')),
          )
          .selected,
      isTrue,
    );
    expect(_dateValue('from', 1), findsNothing);
  });

  testWidgets(
    'date filters survive table refresh and return from a study detail',
    (tester) async {
      final api = _Api();
      await _show(tester, api);
      await _pick(tester, 'from', 1);
      await _pick(tester, 'to', 14);
      await _tap(tester, 'history-apply-filters');
      await _section(tester, 'biomarkers');
      await _tap(tester, 'history-biomarker-HGB');
      expect(find.byType(BiomarkerMeasurementsScreen), findsOneWidget);
      expect(
        tester
            .widget<BiomarkerEvolutionChart>(
              find.byKey(const ValueKey('evolution-chart-HGB-HGB|g/dL')),
            )
            .measurements
            .map((measurement) => measurement.resultId),
        [11, 12],
      );
      await _refresh(tester);
      expect(
        find.byKey(const Key('evolution-measurement-12'), skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('evolution-measurement-13'), skipOffstage: false),
        findsNothing,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _section(tester, 'documents');
      await _tap(tester, 'history-document-bloodAnalysis-1');
      expect(find.text('Análisis'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _section(tester, 'documents');
      expect(
        find.byKey(const Key('history-document-bloodAnalysis-3')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('history-document-otherStudy-7')),
        findsOneWidget,
      );
      await _tap(tester, 'history-filter-from');
      expect(find.byType(CiclaDatePicker), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(_dateValue('from', 1), findsOneWidget);
      expect(_dateValue('to', 14), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'incomplete or reversed dates do not apply, and inclusive same-day filtering works',
    (tester) async {
      final api = _Api();
      await _show(tester, api);
      await _pick(tester, 'from', 20);
      await _tap(tester, 'history-apply-filters');
      expect(
        find.text('Elegí ambas fechas para filtrar por intervalo.'),
        findsOneWidget,
      );
      await _pick(tester, 'to', 10);
      await _tap(tester, 'history-apply-filters');
      expect(
        find.text('La fecha Desde debe ser anterior o igual a Hasta.'),
        findsOneWidget,
      );
      await _pick(tester, 'to', 20);
      await _tap(tester, 'history-apply-filters');
      expect(find.byKey(const Key('history-filter-error')), findsNothing);
      await _section(tester, 'biomarkers');
      expect(_hemoglobinCount(tester), 1);
      await _section(tester, 'documents');
      expect(
        find.byKey(const Key('history-document-bloodAnalysis-3')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('history-document-bloodAnalysis-1')),
        findsNothing,
      );
      expect(api.periodCalls, 2);
    },
  );

  testWidgets(
    'empty filter results are distinguished from missing registrations and can be cleared',
    (tester) async {
      final api = _Api();
      await _show(tester, api);
      await _pick(tester, 'from', 25);
      await _pick(tester, 'to', 26);
      await _tap(tester, 'history-apply-filters');
      await _section(tester, 'contraceptive');
      expect(find.text('Pastillas'), findsOneWidget);
      await _section(tester, 'menstruations');
      expect(
        find.text('No hay períodos para el intervalo elegido.'),
        findsOneWidget,
      );
      await _section(tester, 'documents');
      expect(
        find.text('No hay estudios para los filtros elegidos.'),
        findsOneWidget,
      );
      expect(
        find.text('Todavía no tenés estudios en tu historia médica.'),
        findsNothing,
      );
      await _tap(tester, 'history-clear-filters');
      expect(find.byKey(const Key('history-active-filters')), findsNothing);
      await _tap(tester, 'history-open-filters');
      expect(find.text('Desde'), findsOneWidget);
      expect(find.text('Hasta'), findsOneWidget);
      expect(find.byKey(const Key('history-filter-all-types')), findsOneWidget);
      await Scrollable.ensureVisible(
        tester.element(find.byTooltip('Cerrar filtros')),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Cerrar filtros'));
      await tester.pumpAndSettle();
      await _section(tester, 'menstruations');
      expect(_periodIds(tester), [4, 3, 2]);
      await _section(tester, 'documents');
      await _tap(tester, 'history-all-documents');
      expect(
        find.byKey(const Key('history-document-otherStudy-8')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('history-document-bloodAnalysis-1')),
        findsOneWidget,
      );
      // Load, filter and clear share a single controller.
      expect(api.periodCalls, 4);
    },
  );

  testWidgets('filter controls fit with enlarged text', (tester) async {
    await _show(tester, _Api(), scale: 2);
    expect(find.text('Filtrar historia'), findsNothing);
    await _tap(tester, 'history-open-filters');
    expect(find.text('Filtrar historia'), findsOneWidget);
    await _tap(tester, 'history-filter-preset-3m');
    await _tap(tester, 'history-apply-filters');
    await _section(tester, 'contraceptive');
    expect(find.text('Pastillas'), findsOneWidget);
    expect(find.byType(Scrollable), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _Api extends CiclaApiClient {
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
    return pageProjection(
      await getMedicalHistory(from: from, to: to, categories: categories),
      limit: limit,
      cursor: cursor,
      pendingCount: 0,
    );
  }

  _Api() : super(config: const AppConfig(apiBaseUrl: 'http://localhost:8080'));
  int periodCalls = 0;
  final periodRanges = <(DateTime, DateTime)>[];

  @override
  Future<List<PeriodRegistration>> getPeriodsBetween(
    DateTime from,
    DateTime to,
  ) async {
    periodRanges.add((from, to));
    return (await getPeriods())
        .where(
          (period) => !period.end.isBefore(from) && !period.start.isAfter(to),
        )
        .toList();
  }

  @override
  Future<MedicalHistoryData> getMedicalHistory({
    DateTime? from,
    DateTime? to,
    Iterable<String> categories = const [],
  }) =>
      assembleMedicalHistory(this, from: from, to: to, categories: categories);

  @override
  Future<ContraceptiveSelection?> getCurrentContraceptive() async =>
      ContraceptiveSelection(
        id: 1,
        patientId: 1,
        methodCode: 'PILL',
        methodDisplayName: 'Pastillas',
        methodName: 'Marca A',
        methodActive: true,
        selectedAt: _day(28),
        endedAt: null,
        current: true,
      );

  @override
  Future<List<PeriodRegistration>> getPeriods() async {
    periodCalls++;
    return [
      for (final (index, day) in [2, 8, 14, 20].indexed)
        PeriodRegistration(id: index + 1, patientId: 1, startDate: _date(day)),
    ];
  }

  @override
  Future<List<SymptomRegistration>> getSymptoms([DateTime? date]) async => [
    SymptomRegistration(
      id: 1,
      patientId: 1,
      date: _date(14),
      symptom: 'Cansancio',
    ),
    SymptomRegistration(
      id: 2,
      patientId: 1,
      date: _date(18),
      symptom: 'Cansancio',
    ),
  ];

  @override
  Future<List<BloodAnalysis>> getBloodAnalyses() async => [
    for (var id = 1; id <= 3; id++) _analysis(id),
  ];

  @override
  Future<BloodAnalysis> getBloodAnalysis(int id) async => _analysis(id);

  @override
  Future<List<OtherStudy>> getOtherStudies() async => [
    OtherStudy(
      id: 7,
      name: 'Ecografía',
      document: _document(7),
      createdAt: _day(28),
      studyDate: _day(12),
      category: OtherStudyCategory.ultrasound,
    ),
    OtherStudy(
      id: 8,
      name: 'PAP',
      document: _document(8),
      createdAt: _day(28),
      studyDate: _day(22),
      category: OtherStudyCategory.papSmear,
    ),
  ];

  @override
  Future<BiomarkerEvolution> getBiomarkerEvolution(
    String code, {
    DateTime? from,
    DateTime? to,
  }) async => filterTestEvolution(
    BiomarkerEvolution.fromJson({
      'biomarker': {'code': 'HGB', 'displayName': 'Hemoglobina'},
      'measurements': [
        for (var id = 1; id <= 3; id++)
          {
            'resultId': id + 10,
            'analysisId': id,
            'analysisDate': _analysis(id).analysisDate,
            'originalName': 'Hemoglobina',
            'value': '12',
            'valueType': 'NUMERIC',
            'unit': 'g/dL',
            'classification': 'UNCLASSIFIED',
            'classificationReason': 'MISSING_REFERENCE_RANGE',
            'document': {'fileName': 'blood-$id.pdf'},
            'plot': {
              'eligibility': 'ELIGIBLE',
              'seriesKey': 'HGB|g/dL',
              'exclusionReason': null,
            },
          },
      ],
      'series': [
        {
          'key': 'HGB|g/dL',
          'unit': 'g/dL',
          'points': [
            for (var id = 1; id <= 3; id++)
              {
                'resultId': id + 10,
                'analysisDate': _analysis(id).analysisDate,
                'numericValue': 12,
              },
          ],
        },
      ],
    }),
    from,
    to,
  );
}

BloodAnalysisDocument _document(int id) => BloodAnalysisDocument(
  id: id,
  fileName: 'study-$id.pdf',
  contentType: 'application/pdf',
  sizeBytes: 100,
);

BloodAnalysis _analysis(int id) => BloodAnalysis(
  id: id,
  status: 'CONFIRMED',
  extractionStatus: 'COMPLETED',
  analysisDate: _date([1, 10, 20][id - 1]),
  document: _document(id),
  results: [
    BloodAnalysisResult(
      id: id + 10,
      originalName: 'Hemoglobina',
      value: '12',
      valueType: 'NUMERIC',
      unit: 'g/dL',
      referenceRange: null,
      classification: 'UNCLASSIFIED',
      association: const BloodAnalysisAssociation(
        status: 'MATCHED',
        reason: 'EXACT_MATCH',
        biomarkerCode: 'HGB',
      ),
    ),
  ],
);

List<String> _visibleCodes(WidgetTester tester) => tester
    .widgetList<MedicalHistoryBiomarkerRow>(
      find.byType(MedicalHistoryBiomarkerRow),
    )
    .map((row) => row.biomarker.code)
    .toList();

class _ManyApi extends _Api {
  // Only analyses, so the lists count blood studies.
  @override
  Future<List<OtherStudy>> getOtherStudies() async => [];

  @override
  Future<List<BloodAnalysis>> getBloodAnalyses() async => [
    for (var id = 1; id <= 5; id++) _manyAnalysis(id),
  ];

  @override
  Future<BloodAnalysis> getBloodAnalysis(int id) async => _manyAnalysis(id);

  @override
  Future<BiomarkerEvolution> getBiomarkerEvolution(
    String code, {
    DateTime? from,
    DateTime? to,
  }) async {
    final id = code.codeUnitAt(0) - 'A'.codeUnitAt(0) + 1;
    final analysis = _manyAnalysis(id);
    return BiomarkerEvolution.fromJson({
      'biomarker': {'code': code, 'displayName': code},
      'measurements': [
        {
          'resultId': 100 + id,
          'analysisId': id,
          'analysisDate': analysis.analysisDate,
          'originalName': code,
          'value': '12',
          'valueType': 'NUMERIC',
          'unit': 'g/dL',
          'classification': 'UNCLASSIFIED',
          'classificationReason': 'MISSING_REFERENCE_RANGE',
          'document': {'fileName': analysis.document.fileName},
          'plot': {
            'eligibility': 'ELIGIBLE',
            'seriesKey': '$code|g/dL',
            'exclusionReason': null,
          },
        },
      ],
      'series': [
        {
          'key': '$code|g/dL',
          'unit': 'g/dL',
          'points': [
            {
              'resultId': 100 + id,
              'analysisDate': analysis.analysisDate,
              'numericValue': 12,
            },
          ],
        },
      ],
    });
  }
}

BloodAnalysis _manyAnalysis(int id) => BloodAnalysis(
  id: id,
  status: 'CONFIRMED',
  extractionStatus: 'COMPLETED',
  analysisDate: _date([1, 10, 20, 22, 24][id - 1]),
  document: _document(id),
  results: [
    BloodAnalysisResult(
      id: 100 + id,
      originalName: String.fromCharCode('A'.codeUnitAt(0) + id - 1),
      value: '12',
      valueType: 'NUMERIC',
      unit: 'g/dL',
      referenceRange: null,
      classification: 'UNCLASSIFIED',
      association: BloodAnalysisAssociation(
        status: 'MATCHED',
        reason: 'EXACT_MATCH',
        biomarkerCode: String.fromCharCode('A'.codeUnitAt(0) + id - 1),
      ),
    ),
  ],
);
