import '../api/cicla_api_client.dart';

enum MedicalHistoryRecordType { period, bloodAnalysis, otherStudy }

typedef MedicalHistoryRecordId = ({MedicalHistoryRecordType type, int id});

enum MedicalHistoryStudyCategory {
  bloodAnalysis('BLOOD_ANALYSIS', null),
  ultrasound('ULTRASOUND', OtherStudyCategory.ultrasound),
  mammography('MAMMOGRAPHY', OtherStudyCategory.mammography),
  papSmear('PAP_SMEAR', OtherStudyCategory.papSmear),
  colposcopy('COLPOSCOPY', OtherStudyCategory.colposcopy),
  mri('MRI', OtherStudyCategory.mri),
  ctScan('CT_SCAN', OtherStudyCategory.ctScan),
  xRay('X_RAY', OtherStudyCategory.xRay),
  other('OTHER', OtherStudyCategory.other);

  const MedicalHistoryStudyCategory(this.code, this.otherStudyCategory);

  final String code;
  final OtherStudyCategory? otherStudyCategory;
}

class MedicalHistoryDateRange {
  MedicalHistoryDateRange({required DateTime from, required DateTime to})
    : from = _dateOnly(from),
      to = _dateOnly(to) {
    if (this.from.isAfter(this.to)) {
      throw ArgumentError(
        'La fecha inicial debe ser anterior o igual a la final.',
      );
    }
  }

  final DateTime from;
  final DateTime to;
}

class MedicalHistoryFilters {
  MedicalHistoryFilters({
    this.dateRange,
    Set<MedicalHistoryStudyCategory> studyCategories = const {},
  }) : studyCategories = Set.unmodifiable(studyCategories);

  const MedicalHistoryFilters.none()
    : dateRange = null,
      studyCategories = const {};

  final MedicalHistoryDateRange? dateRange;
  final Set<MedicalHistoryStudyCategory> studyCategories;

  bool get isActive => dateRange != null || studyCategories.isNotEmpty;
}

sealed class MedicalHistoryStudy {
  const MedicalHistoryStudy();

  MedicalHistoryRecordId get identity;
  DateTime? get date;
  MedicalHistoryStudyCategory? get category;
  BloodAnalysisDocument get document;
}

class MedicalHistoryBloodAnalysis extends MedicalHistoryStudy {
  const MedicalHistoryBloodAnalysis(this.analysis, this.date);

  final BloodAnalysis analysis;

  @override
  final DateTime? date;

  @override
  MedicalHistoryRecordId get identity =>
      (type: MedicalHistoryRecordType.bloodAnalysis, id: analysis.id);

  @override
  MedicalHistoryStudyCategory get category =>
      MedicalHistoryStudyCategory.bloodAnalysis;

  @override
  BloodAnalysisDocument get document => analysis.document;
}

class MedicalHistoryOtherStudy extends MedicalHistoryStudy {
  const MedicalHistoryOtherStudy(this.study, this.date);

  final OtherStudy study;

  @override
  final DateTime? date;

  @override
  MedicalHistoryRecordId get identity =>
      (type: MedicalHistoryRecordType.otherStudy, id: study.id);

  @override
  MedicalHistoryStudyCategory? get category {
    if (study.category == null) return null;
    return MedicalHistoryStudyCategory.values.firstWhere(
      (category) => category.otherStudyCategory == study.category,
    );
  }

  @override
  BloodAnalysisDocument get document => study.document;
}

class MedicalHistoryProjectedStudy extends MedicalHistoryStudy {
  const MedicalHistoryProjectedStudy(this.summary);
  final StudySummaryData summary;
  @override
  MedicalHistoryRecordId get identity => (
    type: summary.isAnalysis
        ? MedicalHistoryRecordType.bloodAnalysis
        : MedicalHistoryRecordType.otherStudy,
    id: summary.id,
  );
  @override
  DateTime? get date => summary.date;
  @override
  BloodAnalysisDocument get document => summary.document;
  @override
  MedicalHistoryStudyCategory? get category => summary.isAnalysis
      ? MedicalHistoryStudyCategory.bloodAnalysis
      : summary.otherStudy?.category == null
      ? null
      : MedicalHistoryStudyCategory.values.firstWhere(
          (c) => c.otherStudyCategory == summary.otherStudy!.category,
        );
}

class MedicalHistoryMenstruation {
  MedicalHistoryMenstruation({
    required this.period,
    required List<SymptomRegistration> symptoms,
    required List<SymptomFrequency> frequencies,
  }) : symptoms = List.unmodifiable(symptoms),
       frequencies = List.unmodifiable(frequencies);

  final PeriodRegistration period;
  final List<SymptomRegistration> symptoms;
  final List<SymptomFrequency> frequencies;

  MedicalHistoryRecordId get identity =>
      (type: MedicalHistoryRecordType.period, id: period.id);
}

/// Read model returned already filtered and aggregated by the backend.
class MedicalHistorySnapshot {
  MedicalHistorySnapshot({
    required this.currentContraceptive,
    required List<MedicalHistoryMenstruation> menstruations,
    required List<MedicalHistoryStudy> studies,
    required List<MedicalHistoryBiomarker> biomarkers,
    int? studyCount,
  }) : studyCount = studyCount ?? studies.length,
       menstruations = List.unmodifiable(menstruations),
       studies = List.unmodifiable(studies),
       biomarkerSummaries = List.unmodifiable(biomarkers);

  factory MedicalHistorySnapshot.fromData(MedicalHistoryData data) =>
      MedicalHistorySnapshot(
        studyCount: data.studyCount,
        currentContraceptive: data.currentContraceptive,
        menstruations: [
          for (final menstruation in data.menstruations)
            MedicalHistoryMenstruation(
              period: menstruation.period,
              symptoms: menstruation.symptoms,
              frequencies: menstruation.frequencies,
            ),
        ],
        studies: [
          for (final summary in data.studySummaries)
            MedicalHistoryProjectedStudy(summary),
          for (final study in data.studies)
            switch (study.type) {
              'BLOOD_ANALYSIS' => MedicalHistoryBloodAnalysis(
                study.analysis ??
                    (throw const FormatException(
                      'El estudio no contiene el análisis.',
                    )),
                study.date,
              ),
              'OTHER_STUDY' => MedicalHistoryOtherStudy(
                study.otherStudy ??
                    (throw const FormatException(
                      'El estudio no contiene el documento.',
                    )),
                study.date,
              ),
              _ => throw FormatException(
                'Tipo de estudio desconocido: ${study.type}',
              ),
            },
        ],
        biomarkers: [
          for (final biomarker in data.biomarkers)
            MedicalHistoryBiomarker.fromData(biomarker),
        ],
      );

  final ContraceptiveSelection? currentContraceptive;
  final List<MedicalHistoryMenstruation> menstruations;
  final List<MedicalHistoryStudy> studies;
  final int studyCount;
  final List<MedicalHistoryBiomarker> biomarkerSummaries;

  Map<String, String> get biomarkers => Map.unmodifiable({
    for (final biomarker in biomarkerSummaries) biomarker.code: biomarker.name,
  });

  // Kept as an identity operation for callers that receive an already filtered read model.
  MedicalHistorySnapshot filter(MedicalHistoryFilters _) => this;

  /// Restricts the detailed evolution to documents present in this server view.
  BiomarkerEvolution restrictEvolution(BiomarkerEvolution evolution) {
    if (studyCount != studies.length ||
        studies.any((s) => s is MedicalHistoryProjectedStudy)) {
      throw StateError(
        'La evolución requiere el filtro del servidor, no una página de estudios.',
      );
    }
    final allowed = <({int analysisId, int resultId})>{
      for (final study in studies.whereType<MedicalHistoryBloodAnalysis>())
        for (final result in study.analysis.results)
          if (result.association?.biomarkerCode == evolution.code)
            (analysisId: study.analysis.id, resultId: result.id),
    };
    final measurements = evolution.measurements
        .where(
          (measurement) => allowed.contains((
            analysisId: measurement.analysisId,
            resultId: measurement.resultId,
          )),
        )
        .toList();
    final resultIds = measurements
        .map((measurement) => measurement.resultId)
        .toSet();
    return BiomarkerEvolution(
      code: evolution.code,
      displayName: evolution.displayName,
      measurements: List.unmodifiable(measurements),
      series: List.unmodifiable([
        for (final series in evolution.series)
          if (series.points.any((point) => resultIds.contains(point.resultId)))
            BiomarkerSeries(
              key: series.key,
              unit: series.unit,
              points: List.unmodifiable(
                series.points.where(
                  (point) => resultIds.contains(point.resultId),
                ),
              ),
            ),
      ]),
    );
  }
}

typedef MedicalHistoryView = MedicalHistorySnapshot;

enum MedicalHistoryLoadStatus { initial, loading, ready, failure }

class MedicalHistoryState {
  const MedicalHistoryState.initial({
    this.filters = const MedicalHistoryFilters.none(),
  }) : status = MedicalHistoryLoadStatus.initial,
       snapshot = null;

  const MedicalHistoryState.loading({required this.filters})
    : status = MedicalHistoryLoadStatus.loading,
      snapshot = null;

  const MedicalHistoryState.ready({
    required this.filters,
    required MedicalHistorySnapshot data,
  }) : status = MedicalHistoryLoadStatus.ready,
       snapshot = data;

  const MedicalHistoryState.failure({required this.filters})
    : status = MedicalHistoryLoadStatus.failure,
      snapshot = null;

  final MedicalHistoryLoadStatus status;
  final MedicalHistoryFilters filters;
  final MedicalHistorySnapshot? snapshot;

  MedicalHistoryView? get view => snapshot;
}

class MedicalHistoryBiomarker {
  const MedicalHistoryBiomarker({
    required this.code,
    required this.name,
    required this.count,
    required this.latestDate,
    required this.latest,
    required this.trend,
  });

  factory MedicalHistoryBiomarker.fromData(MedicalHistoryBiomarkerData data) =>
      MedicalHistoryBiomarker(
        code: data.code,
        name: data.name,
        count: data.count,
        latestDate: data.latestDate,
        latest: data.latest,
        trend: List.unmodifiable(data.trend),
      );

  final String code;
  final String name;
  final int count;
  final DateTime latestDate;
  final BloodAnalysisResult latest;
  final List<double> trend;
}

DateTime _dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);
