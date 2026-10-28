import '../api/cicla_api_client.dart';
import '../api/clinical_date.dart';

enum MedicalHistoryRecordType { period, bloodAnalysis, otherStudy }

typedef MedicalHistoryRecordId = ({MedicalHistoryRecordType type, int id});

enum MedicalHistoryStudyCategory {
  bloodAnalysis(null),
  ultrasound(OtherStudyCategory.ultrasound),
  mammography(OtherStudyCategory.mammography),
  papSmear(OtherStudyCategory.papSmear),
  colposcopy(OtherStudyCategory.colposcopy),
  mri(OtherStudyCategory.mri),
  ctScan(OtherStudyCategory.ctScan),
  xRay(OtherStudyCategory.xRay),
  other(OtherStudyCategory.other);

  const MedicalHistoryStudyCategory(this.otherStudyCategory);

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

  bool contains(DateTime date) => overlaps(date, date);

  bool overlaps(DateTime start, DateTime end) =>
      !_dateOnly(end).isBefore(from) && !_dateOnly(start).isAfter(to);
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

  /// Empty means all PDF categories. This filter never excludes menstruations.
  final Set<MedicalHistoryStudyCategory> studyCategories;

  bool get isActive => dateRange != null || studyCategories.isNotEmpty;

  bool includesStudy(MedicalHistoryStudy study) =>
      (dateRange == null || dateRange!.contains(study.date)) &&
      (studyCategories.isEmpty || studyCategories.contains(study.category));
}

sealed class MedicalHistoryStudy {
  const MedicalHistoryStudy();

  MedicalHistoryRecordId get identity;
  DateTime get date;
  MedicalHistoryStudyCategory? get category;
  BloodAnalysisDocument get document;
}

class MedicalHistoryBloodAnalysis extends MedicalHistoryStudy {
  MedicalHistoryBloodAnalysis(this.analysis)
    : date = parseClinicalDate(
        analysis.analysisDate ??
            (throw const FormatException(
              'El análisis confirmado no tiene fecha.',
            )),
      );

  final BloodAnalysis analysis;

  @override
  final DateTime date;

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
  MedicalHistoryOtherStudy(this.study)
    : date =
          study.studyDate ??
          (throw const FormatException('El estudio no tiene fecha.'));

  final OtherStudy study;

  @override
  final DateTime date;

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

class MedicalHistoryMenstruation {
  MedicalHistoryMenstruation({
    required this.period,
    required List<SymptomRegistration> symptoms,
  }) : symptoms = List.unmodifiable(symptoms);

  final PeriodRegistration period;
  final List<SymptomRegistration> symptoms;

  MedicalHistoryRecordId get identity =>
      (type: MedicalHistoryRecordType.period, id: period.id);

  List<SymptomFrequency> get frequencies {
    final days = <String, Set<String>>{};
    final labels = <String, String>{};
    for (final symptom in symptoms) {
      final label = symptom.symptom.trim().replaceAll(
        RegExp(r'\s+', unicode: true),
        ' ',
      );
      final key = label.toLowerCase();
      labels.putIfAbsent(key, () => label);
      (days[key] ??= {}).add(symptom.date);
    }
    final frequencies =
        [
          for (final entry in days.entries)
            SymptomFrequency(
              symptom: labels[entry.key]!,
              days: entry.value.length,
            ),
        ]..sort((a, b) {
          final byDays = b.days.compareTo(a.days);
          return byDays != 0
              ? byDays
              : a.symptom.toLowerCase().compareTo(b.symptom.toLowerCase());
        });
    return List.unmodifiable(frequencies);
  }
}

/// A complete set of source data for the authenticated patient.
class MedicalHistorySnapshot {
  MedicalHistorySnapshot({
    required this.currentContraceptive,
    required List<PeriodRegistration> periods,
    required List<SymptomRegistration> symptoms,
    required List<BloodAnalysis> analyses,
    required List<OtherStudy> otherStudies,
  }) : periods = List.unmodifiable(periods),
       symptoms = List.unmodifiable(symptoms),
       studies = List.unmodifiable([
         for (final analysis in analyses)
           if (analysis.status == 'CONFIRMED')
             MedicalHistoryBloodAnalysis(analysis),
         for (final study in otherStudies) MedicalHistoryOtherStudy(study),
       ]) {
    // Validate lazy date fields before a complete snapshot reaches the UI.
    for (final period in this.periods) {
      parseClinicalDate(period.startDate);
    }
    for (final symptom in this.symptoms) {
      parseClinicalDate(symptom.date);
    }
  }

  final ContraceptiveSelection? currentContraceptive;
  final List<PeriodRegistration> periods;
  final List<SymptomRegistration> symptoms;
  final List<MedicalHistoryStudy> studies;

  MedicalHistoryView filter(MedicalHistoryFilters filters) {
    final range = filters.dateRange;
    final matchingPeriods =
        periods
            .where(
              (period) =>
                  range == null || range.overlaps(period.start, period.end),
            )
            .toList()
          ..sort((a, b) {
            final byDate = b.start.compareTo(a.start);
            return byDate != 0 ? byDate : b.id.compareTo(a.id);
          });
    final matchingStudies = studies.where(filters.includesStudy).toList()
      ..sort((a, b) {
        final byDate = b.date.compareTo(a.date);
        if (byDate != 0) return byDate;
        final byType = a.identity.type.index.compareTo(b.identity.type.index);
        return byType != 0 ? byType : b.identity.id.compareTo(a.identity.id);
      });
    return MedicalHistoryView._(
      currentContraceptive: currentContraceptive,
      menstruations: [
        for (final period in matchingPeriods.take(3))
          MedicalHistoryMenstruation(
            period: period,
            symptoms: symptoms.where((symptom) {
              final date = DateTime.parse(symptom.date);
              return symptom.patientId == period.patientId &&
                  !date.isBefore(period.start) &&
                  !date.isAfter(period.end);
            }).toList(),
          ),
      ],
      studies: matchingStudies,
    );
  }
}

class MedicalHistoryView {
  MedicalHistoryView._({
    required this.currentContraceptive,
    required List<MedicalHistoryMenstruation> menstruations,
    required List<MedicalHistoryStudy> studies,
  }) : menstruations = List.unmodifiable(menstruations),
       studies = List.unmodifiable(studies);

  final ContraceptiveSelection? currentContraceptive;
  final List<MedicalHistoryMenstruation> menstruations;
  final List<MedicalHistoryStudy> studies;

  Map<String, String> get biomarkers {
    final names = <String, String>{};
    final latest = <String, DateTime>{};
    for (final study in studies.whereType<MedicalHistoryBloodAnalysis>()) {
      for (final result in study.analysis.results) {
        final code = _matchedCode(result);
        if (code == null) continue;
        if (latest[code] == null || study.date.isAfter(latest[code]!)) {
          latest[code] = study.date;
        }
        names.putIfAbsent(code, () {
          final name = result.originalName?.trim();
          return name == null || name.isEmpty ? code : name;
        });
      }
    }
    final sorted = names.entries.toList()
      ..sort((a, b) {
        final byDate = latest[b.key]!.compareTo(latest[a.key]!);
        if (byDate != 0) return byDate;
        final byName = a.value.toLowerCase().compareTo(b.value.toLowerCase());
        return byName != 0 ? byName : a.key.compareTo(b.key);
      });
    return Map.unmodifiable(Map.fromEntries(sorted));
  }

  /// The latest result of each biomarker, in the same order as [biomarkers].
  List<MedicalHistoryBiomarker> get biomarkerSummaries {
    final analyses = studies.whereType<MedicalHistoryBloodAnalysis>().toList()
      ..sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        return byDate != 0 ? byDate : a.analysis.id.compareTo(b.analysis.id);
      });
    final measurements = <String, List<(DateTime, BloodAnalysisResult)>>{};
    for (final study in analyses) {
      for (final result in study.analysis.results) {
        final code = _matchedCode(result);
        if (code != null) (measurements[code] ??= []).add((study.date, result));
      }
    }
    return [
      for (final MapEntry(key: code, value: name) in biomarkers.entries)
        MedicalHistoryBiomarker._(code, name, measurements[code]!),
    ];
  }

  /// Keep the server's units, ranges and series; only restrict their source PDFs.
  BiomarkerEvolution restrictEvolution(BiomarkerEvolution evolution) {
    final allowed = <({int analysisId, int resultId})>{
      for (final study in studies.whereType<MedicalHistoryBloodAnalysis>())
        for (final result in study.analysis.results)
          if (_matchedCode(result) == evolution.code)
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

  MedicalHistoryView? get view => snapshot?.filter(filters);
}

/// A biomarker as the history summarizes it, from its confirmed results.
class MedicalHistoryBiomarker {
  MedicalHistoryBiomarker._(
    this.code,
    this.name,
    List<(DateTime, BloodAnalysisResult)> chronological,
  ) : count = chronological.length,
      latestDate = chronological.last.$1,
      latest = chronological.last.$2,
      trend = List.unmodifiable([
        // Only values in the latest unit are comparable with it.
        for (final (_, result) in chronological)
          if (result.unit == chronological.last.$2.unit) ?_numericValue(result),
      ]);

  final String code;
  final String name;
  final int count;
  final DateTime latestDate;
  final BloodAnalysisResult latest;

  /// Numeric values in the latest unit, oldest first.
  final List<double> trend;
}

double? _numericValue(BloodAnalysisResult result) {
  if (result.valueType != 'NUMERIC') return null;
  return double.tryParse((result.value ?? '').trim().replaceAll(',', '.'));
}

String? _matchedCode(BloodAnalysisResult result) {
  final association = result.association;
  final code = association?.biomarkerCode;
  return association?.status == 'MATCHED' && code != null && code.isNotEmpty
      ? code
      : null;
}

DateTime _dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);
