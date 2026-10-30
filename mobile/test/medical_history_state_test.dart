import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/history/medical_history_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses a legacy study with unknown date and category', () {
    final data = MedicalHistoryData.fromJson({
      'currentContraceptive': null,
      'menstruations': <dynamic>[],
      'studies': [
        {
          'type': 'OTHER_STUDY',
          'date': null,
          'analysis': null,
          'otherStudy': {
            'id': 7,
            'name': 'Estudio legado',
            'document': {
              'id': 8,
              'fileName': 'estudio.pdf',
              'contentType': 'application/pdf',
              'sizeBytes': 100,
            },
            'createdAt': '2026-09-10T10:00:00Z',
            'studyDate': null,
            'category': null,
          },
        },
      ],
      'biomarkers': <dynamic>[],
    });

    final snapshot = MedicalHistorySnapshot.fromData(data);
    final study = snapshot.studies.single as MedicalHistoryOtherStudy;

    expect(study.date, isNull);
    expect(study.category, isNull);
    expect(study.document.fileName, 'estudio.pdf');
    expect(study.study.id, 7);
  });

  test('maps the backend read model without recalculating it in Dart', () {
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
    final data = MedicalHistoryData(
      currentContraceptive: current,
      menstruations: [
        MedicalHistoryMenstruationData(
          period: const PeriodRegistration(
            id: 1,
            patientId: 1,
            startDate: '2026-09-01',
          ),
          symptoms: const [
            SymptomRegistration(
              id: 2,
              patientId: 1,
              date: '2026-09-01',
              symptom: 'Cansancio',
            ),
          ],
          frequencies: const [SymptomFrequency(symptom: 'Cansancio', days: 3)],
        ),
      ],
      studies: [
        MedicalHistoryStudyData(
          type: 'BLOOD_ANALYSIS',
          date: DateTime(2026, 9, 10),
          analysis: _analysis(1),
        ),
        MedicalHistoryStudyData(
          type: 'OTHER_STUDY',
          date: null,
          otherStudy: _study(2, unknownMetadata: true),
        ),
      ],
      biomarkers: [
        MedicalHistoryBiomarkerData(
          code: 'HGB',
          name: 'Hemoglobina',
          count: 2,
          latestDate: DateTime(2026, 9, 10),
          latest: _analysis(1).results.single,
          trend: const [11.5, 12],
        ),
      ],
    );

    final snapshot = MedicalHistorySnapshot.fromData(data);

    expect(snapshot.currentContraceptive, same(current));
    expect(snapshot.menstruations.single.frequencies.single.days, 3);
    expect(snapshot.studies.first, isA<MedicalHistoryBloodAnalysis>());
    expect(snapshot.studies.last, isA<MedicalHistoryOtherStudy>());
    expect(snapshot.studies.last.date, isNull);
    expect(snapshot.studies.last.category, isNull);
    expect(snapshot.biomarkers, {'HGB': 'Hemoglobina'});
    expect(snapshot.biomarkerSummaries.single.trend, [11.5, 12]);
    expect(snapshot.filter(const MedicalHistoryFilters.none()), same(snapshot));
  });

  test('rejects invalid date ranges', () {
    expect(
      () => MedicalHistoryDateRange(
        from: DateTime(2026, 10, 1),
        to: DateTime(2026, 9, 1),
      ),
      throwsArgumentError,
    );
  });

  test(
    'restricts detailed evolution to analyses present in the server view',
    () {
      final analysis = _analysis(2);
      final snapshot = MedicalHistorySnapshot(
        currentContraceptive: null,
        menstruations: const [],
        studies: [MedicalHistoryBloodAnalysis(analysis, DateTime(2026, 9, 1))],
        biomarkers: const [],
      );
      final measurements = [
        _measurement(1, 1, '2026-08-01'),
        _measurement(2, 2, '2026-09-01'),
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

      final restricted = snapshot.restrictEvolution(evolution);

      expect(restricted.measurements.single.analysisId, 2);
      expect(restricted.series.single.points.single.resultId, 2);
      expect(evolution.measurements, hasLength(2));
    },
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
  analysisDate: '2026-09-01',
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

OtherStudy _study(int id, {bool unknownMetadata = false}) => OtherStudy(
  id: id,
  name: 'Ecografía',
  document: _document(id),
  createdAt: DateTime(2026, 9, 10),
  studyDate: unknownMetadata ? null : DateTime(2026, 9, 15),
  category: unknownMetadata ? null : OtherStudyCategory.ultrasound,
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
      referenceRange: null,
      classification: 'WITHIN_RANGE',
      classificationReason: 'WITHIN_RANGE',
      documentFileName: 'study-$analysisId.pdf',
      plotEligibility: 'ELIGIBLE',
      seriesKey: 'g/dL',
      exclusionReason: null,
    );
