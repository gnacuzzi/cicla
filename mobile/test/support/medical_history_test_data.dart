import 'package:cicla_mobile/src/api/cicla_api_client.dart';

Future<MedicalHistoryData> assembleMedicalHistory(
  CiclaApiClient source, {
  DateTime? from,
  DateTime? to,
  Iterable<String> categories = const [],
}) async {
  final current = await source.getCurrentContraceptive();
  final periods = await source.getPeriods();
  final symptoms = await source.getSymptoms();
  final analyses = await source.getBloodAnalyses();
  final otherStudies = await source.getOtherStudies();
  final selected = categories.toSet();
  bool dateIncluded(DateTime? date) => date == null
      ? from == null && to == null
      : (from == null || !date.isBefore(_dateOnly(from))) &&
            (to == null || !date.isAfter(_dateOnly(to)));
  bool categoryIncluded(String category) =>
      selected.isEmpty || selected.contains(category);

  final menstruations =
      periods
          .where(
            (period) =>
                (from == null || !period.end.isBefore(_dateOnly(from))) &&
                (to == null || !period.start.isAfter(_dateOnly(to))),
          )
          .toList()
        ..sort((a, b) => b.start.compareTo(a.start));
  final filteredAnalyses = analyses
      .where(
        (analysis) =>
            analysis.status == 'CONFIRMED' &&
            analysis.date != null &&
            dateIncluded(analysis.date!),
      )
      .toList();
  final studies = <MedicalHistoryStudyData>[
    for (final analysis in filteredAnalyses)
      if (categoryIncluded('BLOOD_ANALYSIS'))
        MedicalHistoryStudyData(
          type: 'BLOOD_ANALYSIS',
          date: analysis.date!,
          analysis: analysis,
        ),
    for (final study in otherStudies)
      if (dateIncluded(study.studyDate) &&
          (selected.isEmpty ||
              study.category != null && categoryIncluded(study.category!.code)))
        MedicalHistoryStudyData(
          type: 'OTHER_STUDY',
          date: study.studyDate,
          otherStudy: study,
        ),
  ]..sort((a, b) => _newestNullableFirst(a.date, b.date));

  final grouped = <String, List<(DateTime, BloodAnalysisResult)>>{};
  for (final analysis
      in filteredAnalyses..sort((a, b) => a.date!.compareTo(b.date!))) {
    for (final result in analysis.results) {
      final code = result.association?.biomarkerCode;
      if (result.association?.status == 'MATCHED' && code != null) {
        grouped.putIfAbsent(code, () => []).add((analysis.date!, result));
      }
    }
  }
  final biomarkers = [
    for (final entry in grouped.entries) _biomarker(entry.key, entry.value),
  ]..sort((a, b) => b.latestDate.compareTo(a.latestDate));

  return MedicalHistoryData(
    currentContraceptive: current,
    menstruations: [
      for (final period in menstruations.take(3))
        _menstruation(period, symptoms),
    ],
    studies: studies,
    biomarkers: biomarkers,
  );
}

Map<String, dynamic> medicalHistoryJson({
  required Map<String, dynamic>? currentContraceptive,
  required List<Map<String, dynamic>> periods,
  required List<Map<String, dynamic>> symptoms,
  required List<Map<String, dynamic>> analyses,
  required List<Map<String, dynamic>> otherStudies,
  required Uri requestUri,
}) {
  final from = _optionalDate(requestUri.queryParameters['from']);
  final to = _optionalDate(requestUri.queryParameters['to']);
  final categories =
      requestUri.queryParameters['categories']
          ?.split(',')
          .where((value) => value.isNotEmpty)
          .toSet() ??
      <String>{};
  bool dateIncluded(DateTime? date) => date == null
      ? from == null && to == null
      : (from == null || !date.isBefore(from)) &&
            (to == null || !date.isAfter(to));
  bool categoryIncluded(String category) =>
      categories.isEmpty || categories.contains(category);

  final selectedPeriods =
      periods.where((period) {
        final start = DateTime.parse(period['startDate'] as String);
        final end = start.add(
          Duration(days: (period['durationDays'] as int? ?? 5) - 1),
        );
        return (from == null || !end.isBefore(from)) &&
            (to == null || !start.isAfter(to));
      }).toList()..sort(
        (a, b) =>
            (b['startDate'] as String).compareTo(a['startDate'] as String),
      );
  final confirmedAnalyses = analyses.where((analysis) {
    final value = analysis['analysisDate'] as String?;
    return analysis['status'] == 'CONFIRMED' &&
        value != null &&
        dateIncluded(DateTime.parse(value));
  }).toList();
  final studies =
      <Map<String, dynamic>>[
        for (final analysis in confirmedAnalyses)
          if (categoryIncluded('BLOOD_ANALYSIS'))
            {
              'type': 'BLOOD_ANALYSIS',
              'date': analysis['analysisDate'],
              'analysis': analysis,
              'otherStudy': null,
            },
        for (final study in otherStudies)
          if (dateIncluded(
                study['studyDate'] == null
                    ? null
                    : DateTime.parse(study['studyDate'] as String),
              ) &&
              (categories.isEmpty ||
                  study['category'] != null &&
                      categoryIncluded(study['category'] as String)))
            {
              'type': 'OTHER_STUDY',
              'date': study['studyDate'],
              'analysis': null,
              'otherStudy': study,
            },
      ]..sort(
        (a, b) => _newestNullableFirst(
          _optionalDate(a['date'] as String?),
          _optionalDate(b['date'] as String?),
        ),
      );

  final measurements = <String, List<(DateTime, Map<String, dynamic>)>>{};
  final chronological = [...confirmedAnalyses]
    ..sort(
      (a, b) =>
          (a['analysisDate'] as String).compareTo(b['analysisDate'] as String),
    );
  for (final analysis in chronological) {
    for (final value in analysis['results'] as List? ?? const []) {
      final result = value as Map<String, dynamic>;
      final association = result['association'] as Map<String, dynamic>?;
      final code = association?['biomarkerCode'] as String?;
      if (association?['status'] == 'MATCHED' && code != null) {
        measurements.putIfAbsent(code, () => []).add((
          DateTime.parse(analysis['analysisDate'] as String),
          result,
        ));
      }
    }
  }
  final biomarkers =
      [
        for (final entry in measurements.entries)
          _biomarkerJson(entry.key, entry.value),
      ]..sort(
        (a, b) =>
            (b['latestDate'] as String).compareTo(a['latestDate'] as String),
      );

  return historyContractJson(
    {
      'currentContraceptive': currentContraceptive,
      'menstruations': [
        for (final period in selectedPeriods.take(3))
          _menstruationJson(period, symptoms),
      ],
      'studies': studies,
      'biomarkers': biomarkers,
    },
    requestUri,
    pendingCount: analyses.where((a) => a['status'] == 'PENDING_REVIEW').length,
  );
}

int _newestNullableFirst(DateTime? a, DateTime? b) {
  if (a == null && b == null) return 0;
  if (a == null) return 1;
  if (b == null) return -1;
  return b.compareTo(a);
}

MedicalHistoryMenstruationData _menstruation(
  PeriodRegistration period,
  List<SymptomRegistration> symptoms,
) {
  final matching = symptoms
      .where(
        (symptom) =>
            symptom.patientId == period.patientId &&
            !DateTime.parse(symptom.date).isBefore(period.start) &&
            !DateTime.parse(symptom.date).isAfter(period.end),
      )
      .toList();
  final days = <String, Set<String>>{};
  final labels = <String, String>{};
  for (final symptom in matching) {
    final label = symptom.symptom.trim().replaceAll(RegExp(r'\s+'), ' ');
    final key = label.toLowerCase();
    labels.putIfAbsent(key, () => label);
    days.putIfAbsent(key, () => {}).add(symptom.date);
  }
  final frequencies = [
    for (final entry in days.entries)
      SymptomFrequency(symptom: labels[entry.key]!, days: entry.value.length),
  ]..sort((a, b) => b.days.compareTo(a.days));
  return MedicalHistoryMenstruationData(
    period: period,
    symptoms: matching,
    frequencies: frequencies,
  );
}

MedicalHistoryBiomarkerData _biomarker(
  String code,
  List<(DateTime, BloodAnalysisResult)> measurements,
) {
  final latest = measurements.last;
  return MedicalHistoryBiomarkerData(
    code: code,
    name: latest.$2.originalName?.trim().isNotEmpty == true
        ? latest.$2.originalName!
        : code,
    count: measurements.length,
    latestDate: latest.$1,
    latest: latest.$2,
    trend: _typedTrend(measurements, latest.$2.unit),
  );
}

Map<String, dynamic> _menstruationJson(
  Map<String, dynamic> period,
  List<Map<String, dynamic>> symptoms,
) {
  final start = DateTime.parse(period['startDate'] as String);
  final end = start.add(
    Duration(days: (period['durationDays'] as int? ?? 5) - 1),
  );
  final matching = symptoms.where((symptom) {
    final date = DateTime.parse(symptom['date'] as String);
    return symptom['patientId'] == period['patientId'] &&
        !date.isBefore(start) &&
        !date.isAfter(end);
  }).toList();
  final days = <String, Set<String>>{};
  final labels = <String, String>{};
  for (final symptom in matching) {
    final label = (symptom['symptom'] as String).trim().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
    final key = label.toLowerCase();
    labels.putIfAbsent(key, () => label);
    days.putIfAbsent(key, () => {}).add(symptom['date'] as String);
  }
  return {
    'period': period,
    'symptoms': matching,
    'frequencies': [
      for (final entry in days.entries)
        {'symptom': labels[entry.key], 'days': entry.value.length},
    ],
  };
}

Map<String, dynamic> _biomarkerJson(
  String code,
  List<(DateTime, Map<String, dynamic>)> measurements,
) {
  final latest = measurements.last;
  return {
    'code': code,
    'name': ((latest.$2['originalName'] as String?)?.trim().isNotEmpty ?? false)
        ? latest.$2['originalName']
        : code,
    'count': measurements.length,
    'latestDate': _key(latest.$1),
    'latest': latest.$2,
    'trend': _jsonTrend(measurements, latest.$2['unit'] as String?),
  };
}

List<double> _typedTrend(
  List<(DateTime, BloodAnalysisResult)> measurements,
  String? unit,
) {
  final trend = <double>[];
  for (final measurement in measurements) {
    if (measurement.$2.unit != unit || measurement.$2.value == null) continue;
    final value = double.tryParse(measurement.$2.value!.replaceAll(',', '.'));
    if (value != null) trend.add(value);
  }
  return trend;
}

List<double> _jsonTrend(
  List<(DateTime, Map<String, dynamic>)> measurements,
  String? unit,
) {
  final trend = <double>[];
  for (final measurement in measurements) {
    if (measurement.$2['unit'] != unit) continue;
    final raw = measurement.$2['value'] as String?;
    final value = raw == null
        ? null
        : double.tryParse(raw.replaceAll(',', '.'));
    if (value != null) trend.add(value);
  }
  return trend;
}

DateTime _dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);
DateTime? _optionalDate(String? value) =>
    value == null ? null : DateTime.parse(value);
String _key(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

// Adapters for the additive summary/page contracts, derived only from synthetic fixtures.
StudySummaryData studyProjection(MedicalHistoryStudyData s) => StudySummaryData(
  type: s.type,
  id: s.analysis?.id ?? s.otherStudy!.id,
  date: s.date,
  document: s.analysis?.document ?? s.otherStudy!.document,
  resultCount: s.analysis?.results.length ?? 0,
  otherStudy: s.otherStudy,
);

MedicalHistoryData overviewProjection(MedicalHistoryData data) =>
    MedicalHistoryData(
      currentContraceptive: data.currentContraceptive,
      menstruations: data.menstruations,
      studies: const [],
      biomarkers: data.biomarkers,
      studySummaries: data.studies.take(3).map(studyProjection).toList(),
      studyCount: data.studies.length,
    );

StudyPageData pageProjection(
  MedicalHistoryData data, {
  int limit = 20,
  String? cursor,
  int pendingCount = 0,
}) {
  final rows = data.studies.map(studyProjection).toList()
    ..sort((a, b) {
      final date = _newestNullableFirst(a.date, b.date);
      if (date != 0) return date;
      final type = a.type.compareTo(b.type);
      return type != 0 ? type : b.id.compareTo(a.id);
    });
  final start = cursor == null ? 0 : int.parse(cursor);
  final end = (start + limit).clamp(0, rows.length);
  return StudyPageData(
    items: rows.sublist(start, end),
    total: rows.length,
    nextCursor: end < rows.length ? '$end' : null,
    pendingCount: pendingCount,
  );
}

Map<String, dynamic> historyContractJson(
  Map<String, dynamic> full,
  Uri uri, {
  int pendingCount = 0,
}) {
  if (uri.path == '/api/medical-history') return full;
  final rows =
      (full['studies'] as List).cast<Map<String, dynamic>>().map((s) {
        final analysis = s['analysis'] as Map<String, dynamic>?;
        final other = s['otherStudy'] as Map<String, dynamic>?;
        return <String, dynamic>{
          'type': s['type'],
          'id': analysis?['id'] ?? other!['id'],
          'date': s['date'],
          'document': analysis?['document'] ?? other!['document'],
          'resultCount': (analysis?['results'] as List? ?? const []).length,
          'otherStudy': other,
        };
      }).toList()..sort((a, b) {
        final date = _newestNullableFirst(
          _optionalDate(a['date'] as String?),
          _optionalDate(b['date'] as String?),
        );
        if (date != 0) return date;
        final type = (a['type'] as String).compareTo(b['type'] as String);
        return type != 0 ? type : (b['id'] as int).compareTo(a['id'] as int);
      });
  if (uri.path.endsWith('/summary')) {
    return {
      'currentContraceptive': full['currentContraceptive'],
      'menstruations': full['menstruations'],
      'biomarkers': full['biomarkers'],
      'studySummaries': rows.take(3).toList(),
      'studyCount': rows.length,
      'pendingCount': pendingCount,
    };
  }
  final start = int.parse(uri.queryParameters['cursor'] ?? '0');
  final end = (start + int.parse(uri.queryParameters['limit'] ?? '20')).clamp(
    0,
    rows.length,
  );
  return {
    'items': rows.sublist(start, end),
    'total': rows.length,
    'nextCursor': end < rows.length ? '$end' : null,
    'pendingCount': pendingCount,
  };
}

BiomarkerEvolution filterTestEvolution(
  BiomarkerEvolution e,
  DateTime? from,
  DateTime? to,
) {
  final rows = e.measurements
      .where(
        (m) => m.date == null
            ? from == null
            : (from == null || !m.date!.isBefore(from)) &&
                  (to == null || !m.date!.isAfter(to)),
      )
      .toList();
  final ids = rows.map((m) => m.resultId).toSet();
  return BiomarkerEvolution(
    code: e.code,
    displayName: e.displayName,
    measurements: rows,
    series: [
      for (final s in e.series)
        BiomarkerSeries(
          key: s.key,
          unit: s.unit,
          points: s.points.where((p) => ids.contains(p.resultId)).toList(),
        ),
    ],
  );
}

Map<String, dynamic> filterTestEvolutionJson(
  Map<String, dynamic> data,
  Uri uri,
) {
  final from = _optionalDate(uri.queryParameters['from']);
  final to = _optionalDate(uri.queryParameters['to']);
  final measurements = (data['measurements'] as List).where((value) {
    final date = _optionalDate((value as Map)['analysisDate'] as String?);
    return date == null
        ? from == null
        : (from == null || !date.isBefore(from)) &&
              (to == null || !date.isAfter(to));
  }).toList();
  final ids = {for (final row in measurements) (row as Map)['resultId']};
  return {
    ...data,
    'measurements': measurements,
    'series': [
      for (final s in data['series'] as List)
        {
          ...(s as Map<String, dynamic>),
          'points': (s['points'] as List)
              .where((p) => ids.contains((p as Map)['resultId']))
              .toList(),
        },
    ],
  };
}
