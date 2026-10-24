import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/history/medical_history_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('filters before choosing three menstruations and includes overlap', () {
    final periods = [
      for (var month = 5; month <= 10; month++)
        PeriodRegistration(
          id: month,
          patientId: 1,
          startDate: '2026-${month.toString().padLeft(2, '0')}-28',
        ),
    ];
    final snapshot = _snapshot(periods: periods);

    expect(
      snapshot
          .filter(const MedicalHistoryFilters.none())
          .menstruations
          .map((item) => item.period.id),
      [10, 9, 8],
    );
    final view = snapshot.filter(
      MedicalHistoryFilters(
        dateRange: MedicalHistoryDateRange(
          from: DateTime(2026, 6, 1),
          to: DateTime(2026, 8, 1),
        ),
      ),
    );

    // May overlaps June 1, while the newest three globally are outside this view.
    expect(view.menstruations.map((item) => item.period.id), [7, 6, 5]);
    expect(periods.map((period) => period.id), [5, 6, 7, 8, 9, 10]);
  });

  test(
    'summarizes the entire menstruation, excluding other days and patients',
    () {
      final snapshot = _snapshot(
        periods: [
          const PeriodRegistration(
            id: 1,
            patientId: 1,
            startDate: '2026-08-30',
            durationDays: 5,
          ),
        ],
        symptoms: [
          _symptom(1, '2026-08-29', 'Fuera'),
          _symptom(2, '2026-08-30', 'Cansancio'),
          _symptom(3, '2026-08-30', ' cansancio '),
          _symptom(4, '2026-08-31', 'Cansancio'),
          _symptom(5, '2026-09-01', 'Dolor abdominal'),
          _symptom(6, '2026-09-03', 'Cansancio'),
          _symptom(7, '2026-09-04', 'Fuera'),
          _symptom(8, '2026-09-01', 'Otra paciente', patientId: 2),
        ],
      );
      final menstruation = snapshot
          .filter(
            MedicalHistoryFilters(
              dateRange: MedicalHistoryDateRange(
                from: DateTime(2026, 9, 1),
                to: DateTime(2026, 9, 1),
              ),
            ),
          )
          .menstruations
          .single;

      expect(menstruation.symptoms.map((symptom) => symptom.id), [
        2,
        3,
        4,
        5,
        6,
      ]);
      expect(
        menstruation.frequencies.map((item) => (item.symptom, item.days)),
        [('Cansancio', 3), ('Dolor abdominal', 1)],
      );
    },
  );

  test('study category affects PDFs and biomarkers, preserving menstruations and current method', () {
    final current = ContraceptiveSelection(
      id: 1,
      patientId: 1,
      methodCode: 'NONE',
      methodDisplayName: 'Sin método anticonceptivo',
      methodName: null,
      methodActive: true,
      selectedAt: DateTime(2026, 10, 1),
      endedAt: null,
      current: true,
    );
    final snapshot = _snapshot(
      current: current,
      periods: [
        const PeriodRegistration(id: 1, patientId: 1, startDate: '2026-09-01'),
      ],
      analyses: [_analysis(1, '2026-09-01')],
      otherStudies: [_study(1, '2026-09-01')],
    );
    final ultrasound = snapshot.filter(
      MedicalHistoryFilters(
        studyCategories: {MedicalHistoryStudyCategory.ultrasound},
      ),
    );

    expect(ultrasound.studies.single, isA<MedicalHistoryOtherStudy>());
    expect(ultrasound.biomarkers, isEmpty);
    expect(ultrasound.menstruations.single.period.id, 1);
    expect(ultrasound.currentContraceptive, same(current));

    final blood = snapshot.filter(
      MedicalHistoryFilters(
        studyCategories: {MedicalHistoryStudyCategory.bloodAnalysis},
      ),
    );
    expect(blood.studies.single, isA<MedicalHistoryBloodAnalysis>());
    expect(blood.biomarkers.keys, ['HGB']);
    expect(blood.menstruations.single.period.id, 1);
    expect(blood.currentContraceptive, same(current));

    final all = snapshot.filter(const MedicalHistoryFilters.none());
    expect(all.studies.map((study) => study.identity).toSet(), hasLength(2));
  });

  test(
    'uses inclusive study dates, excludes drafts, and never uses upload dates',
    () {
      final snapshot = _snapshot(
        analyses: [
          _analysis(1, '2026-09-01'),
          _analysis(2, '2026-09-30'),
          _analysis(3, '2026-08-31'),
          _analysis(4, null, status: 'PENDING_REVIEW'),
        ],
        otherStudies: [_study(1, '2026-09-30'), _study(2, '2026-08-31')],
      );
      final view = snapshot.filter(
        MedicalHistoryFilters(
          dateRange: MedicalHistoryDateRange(
            from: DateTime(2026, 9, 1, 12),
            to: DateTime(2026, 9, 30, 12),
          ),
        ),
      );

      expect(view.studies.map((study) => study.identity).toSet(), {
        (type: MedicalHistoryRecordType.bloodAnalysis, id: 1),
        (type: MedicalHistoryRecordType.bloodAnalysis, id: 2),
        (type: MedicalHistoryRecordType.otherStudy, id: 1),
      });
      expect(view.studies.first.date, DateTime(2026, 9, 30));
      expect(view.studies.last.date, DateTime(2026, 9, 1));
    },
  );

  test('restricts chart and table to selected PDFs without changing original context', () {
    final snapshot = _snapshot(
      analyses: [_analysis(1, '2026-08-01'), _analysis(2, '2026-09-01')],
    );
    final view = snapshot.filter(
      MedicalHistoryFilters(
        dateRange: MedicalHistoryDateRange(
          from: DateTime(2026, 9, 1),
          to: DateTime(2026, 9, 30),
        ),
      ),
    );
    final measurements = [
      _measurement(1, 1, '2026-08-01'),
      _measurement(2, 2, '2026-09-01'),
      // Same day, but belongs to a PDF outside the selected source set.
      _measurement(3, 3, '2026-09-01'),
    ];
    final evolution = BiomarkerEvolution(
      code: 'HGB',
      displayName: 'Hemoglobina',
      measurements: measurements,
      series: [
        BiomarkerSeries(
          key: 'g/dL',
          unit: 'g/dL',
          points: [
            for (final measurement in measurements)
              BiomarkerPoint(
                resultId: measurement.resultId,
                date: measurement.date!,
                value: 12,
              ),
          ],
        ),
      ],
    );
    final restricted = view.restrictEvolution(evolution);

    expect(restricted.measurements.single, same(measurements[1]));
    expect(
      restricted.measurements.single.referenceRange,
      same(measurements[1].referenceRange),
    );
    expect(restricted.series.single.key, 'g/dL');
    expect(restricted.series.single.unit, 'g/dL');
    expect(restricted.series.single.points.single.resultId, 2);
    expect(evolution.measurements, hasLength(3));
    expect(evolution.series.single.points, hasLength(3));

    final empty = snapshot
        .filter(
          MedicalHistoryFilters(
            studyCategories: {MedicalHistoryStudyCategory.papSmear},
          ),
        )
        .restrictEvolution(evolution);
    expect(empty.measurements, isEmpty);
    expect(empty.series, isEmpty);
  });

  test('legacy category stays absent and clinical dates remain distinct from upload and contraceptive registration', () {
    final registeredAt = DateTime.utc(2026, 10, 1, 10);
    final current = ContraceptiveSelection(
      id: 1,
      patientId: 1,
      methodCode: 'PILL',
      methodDisplayName: 'Pastillas',
      methodName: 'Marca A',
      methodActive: true,
      selectedAt: registeredAt,
      endedAt: null,
      current: true,
    );
    final legacy = OtherStudy(
      id: 1,
      name: 'Estudio anterior',
      document: _document(1),
      createdAt: DateTime.utc(2026, 10, 5, 12),
      studyDate: DateTime(2026, 9, 15),
      category: null,
    );
    final snapshot = _snapshot(
      current: current,
      analyses: [_analysis(3, '2026-09-10')],
      otherStudies: [legacy, _study(2, '2026-08-15')],
    );
    final september = MedicalHistoryDateRange(
      from: DateTime(2026, 9, 1),
      to: DateTime(2026, 9, 30),
    );
    final view = snapshot.filter(MedicalHistoryFilters(dateRange: september));
    expect(view.studies.map((study) => study.identity), [
      (type: MedicalHistoryRecordType.otherStudy, id: 1),
      (type: MedicalHistoryRecordType.bloodAnalysis, id: 3),
    ]);
    final preserved = view.studies.first as MedicalHistoryOtherStudy;
    expect(preserved.study, same(legacy));
    expect(preserved.document, same(legacy.document));
    expect(preserved.category, isNull);
    expect(preserved.date, DateTime(2026, 9, 15));
    expect(view.currentContraceptive, same(current));
    expect(view.currentContraceptive!.selectedAt, registeredAt);

    // Missing metadata must not become the real, selectable category "Otro".
    expect(
      snapshot
          .filter(
            MedicalHistoryFilters(
              dateRange: september,
              studyCategories: {MedicalHistoryStudyCategory.other},
            ),
          )
          .studies,
      isEmpty,
    );
    final october = snapshot.filter(
      MedicalHistoryFilters(
        dateRange: MedicalHistoryDateRange(
          from: DateTime(2026, 10, 1),
          to: DateTime(2026, 10, 31),
        ),
      ),
    );
    expect(october.studies, isEmpty);
    expect(october.currentContraceptive, same(current));
    expect(
      snapshot.filter(const MedicalHistoryFilters.none()).studies,
      hasLength(3),
    );
  });

  test('rejects invalid date ranges and published studies without dates', () {
    expect(
      () => MedicalHistoryDateRange(
        from: DateTime(2026, 10, 1),
        to: DateTime(2026, 9, 1),
      ),
      throwsArgumentError,
    );
    expect(
      () => _snapshot(analyses: [_analysis(1, null)]),
      throwsFormatException,
    );
    expect(
      () => _snapshot(otherStudies: [_study(1, null)]),
      throwsFormatException,
    );
  });
}

MedicalHistorySnapshot _snapshot({
  ContraceptiveSelection? current,
  List<PeriodRegistration> periods = const [],
  List<SymptomRegistration> symptoms = const [],
  List<BloodAnalysis> analyses = const [],
  List<OtherStudy> otherStudies = const [],
}) => MedicalHistorySnapshot(
  currentContraceptive: current,
  periods: periods,
  symptoms: symptoms,
  analyses: analyses,
  otherStudies: otherStudies,
);

SymptomRegistration _symptom(
  int id,
  String date,
  String text, {
  int patientId = 1,
}) => SymptomRegistration(
  id: id,
  patientId: patientId,
  date: date,
  symptom: text,
);

BloodAnalysisDocument _document(int id) => BloodAnalysisDocument(
  id: id,
  fileName: 'study-$id.pdf',
  contentType: 'application/pdf',
  sizeBytes: 100,
);

BloodAnalysis _analysis(int id, String? date, {String status = 'CONFIRMED'}) =>
    BloodAnalysis(
      id: id,
      status: status,
      extractionStatus: 'COMPLETED',
      analysisDate: date,
      document: _document(id),
      results: [
        BloodAnalysisResult(
          id: id,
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

OtherStudy _study(int id, String? date) => OtherStudy(
  id: id,
  name: 'Ecografía',
  document: _document(id),
  createdAt: DateTime(2026, 9, 10),
  studyDate: date == null ? null : DateTime.parse(date),
  category: OtherStudyCategory.ultrasound,
);

BiomarkerMeasurement _measurement(int analysisId, int resultId, String date) =>
    BiomarkerMeasurement(
      resultId: resultId,
      analysisId: analysisId,
      analysisDate: date,
      originalName: 'Hemoglobina',
      value: '12',
      valueType: 'NUMERIC',
      unit: 'g/dL',
      referenceRange: BloodAnalysisReferenceRange.fromJson({
        'minimum': '11',
        'maximum': '16',
        'originalText': '11–16 g/dL',
      }),
      classification: 'WITHIN_RANGE',
      classificationReason: 'WITHIN_RANGE',
      documentFileName: 'study-$analysisId.pdf',
      plotEligibility: 'ELIGIBLE',
      seriesKey: 'g/dL',
      exclusionReason: null,
    );
