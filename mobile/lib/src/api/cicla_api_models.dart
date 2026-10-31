part of 'cicla_api_client.dart';

class BackendHealth {
  const BackendHealth({
    required this.status,
    required this.application,
    required this.database,
  });

  final String status;
  final String application;
  final String database;

  factory BackendHealth.fromJson(Map<String, dynamic> json) {
    return BackendHealth(
      status: json['status'] as String? ?? 'UNKNOWN',
      application: json['application'] as String? ?? 'UNKNOWN',
      database: json['database'] as String? ?? 'UNKNOWN',
    );
  }
}

class SymptomFrequency {
  const SymptomFrequency({required this.symptom, required this.days});
  final String symptom;
  final int days;

  factory SymptomFrequency.fromJson(Map<String, dynamic> json) =>
      SymptomFrequency(
        symptom: json['symptom'] as String,
        days: json['days'] as int,
      );
}

class CompletedCycle {
  const CompletedCycle({required this.startDate, required this.endDate});

  final String startDate;
  final String endDate;
  DateTime get start => DateTime.parse(startDate);
  DateTime get end => DateTime.parse(endDate);

  factory CompletedCycle.fromJson(Map<String, dynamic> json) => CompletedCycle(
    startDate: json['startDate'] as String,
    endDate: json['endDate'] as String,
  );
}

class CycleSummary {
  const CycleSummary({
    required this.phase,
    this.currentCycleStartDate,
    this.currentPeriodEndDate,
    this.currentCycleDay,
    this.averageCycleDays,
    this.lastCycleDays,
  });

  final String phase;
  final String? currentCycleStartDate;
  final String? currentPeriodEndDate;
  final int? currentCycleDay;
  final int? averageCycleDays;
  final int? lastCycleDays;

  DateTime? get currentCycleStart => currentCycleStartDate == null
      ? null
      : DateTime.parse(currentCycleStartDate!);
  DateTime? get currentPeriodEnd => currentPeriodEndDate == null
      ? null
      : DateTime.parse(currentPeriodEndDate!);

  factory CycleSummary.fromJson(Map<String, dynamic> json) => CycleSummary(
    phase: json['phase'] as String,
    currentCycleStartDate: json['currentCycleStartDate'] as String?,
    currentPeriodEndDate: json['currentPeriodEndDate'] as String?,
    currentCycleDay: json['currentCycleDay'] as int?,
    averageCycleDays: json['averageCycleDays'] as int?,
    lastCycleDays: json['lastCycleDays'] as int?,
  );
}

class PeriodRegistration {
  const PeriodRegistration({
    required this.id,
    required this.patientId,
    required this.startDate,
    this.durationDays = 5,
  });

  final int id;
  final int patientId;
  final String startDate;
  final int durationDays;

  DateTime get start => DateTime.parse(startDate);

  DateTime get end =>
      DateTime(start.year, start.month, start.day + durationDays - 1);

  Iterable<DateTime> get menstruationDates sync* {
    final first = start;
    for (var offset = 0; offset < durationDays; offset++) {
      yield DateTime(first.year, first.month, first.day + offset);
    }
  }

  factory PeriodRegistration.fromJson(Map<String, dynamic> json) {
    return PeriodRegistration(
      id: json['id'] as int,
      patientId: json['patientId'] as int,
      startDate: json['startDate'] as String,
      durationDays: json['durationDays'] as int? ?? 5,
    );
  }
}

class PeriodDateRange {
  const PeriodDateRange({required this.start, required this.end});

  final DateTime start;
  final DateTime end;
}

class StudySummaryData {
  const StudySummaryData({
    required this.type,
    required this.id,
    required this.date,
    required this.document,
    required this.resultCount,
    this.otherStudy,
  });
  final String type;
  final int id;
  final DateTime? date;
  final BloodAnalysisDocument document;
  final int resultCount;
  final OtherStudy? otherStudy;
  bool get isAnalysis => type == 'BLOOD_ANALYSIS';
  factory StudySummaryData.fromJson(Map<String, dynamic> json) {
    if (!{'BLOOD_ANALYSIS', 'OTHER_STUDY'}.contains(json['type'])) {
      throw const FormatException('Tipo de estudio inválido.');
    }
    return StudySummaryData(
      type: json['type'] as String,
      id: json['id'] as int,
      date: json['date'] == null
          ? null
          : parseClinicalDate(json['date'] as String),
      document: BloodAnalysisDocument.fromJson(
        json['document'] as Map<String, dynamic>,
      ),
      resultCount: json['resultCount'] as int,
      otherStudy: json['otherStudy'] == null
          ? null
          : OtherStudy.fromJson(json['otherStudy'] as Map<String, dynamic>),
    );
  }
}

class StudyPageData {
  const StudyPageData({
    required this.items,
    required this.total,
    required this.nextCursor,
    required this.pendingCount,
  });
  final List<StudySummaryData> items;
  final int total;
  final String? nextCursor;
  final int pendingCount;
  factory StudyPageData.fromJson(Map<String, dynamic> json) => StudyPageData(
    items: (json['items'] as List<dynamic>)
        .map((v) => StudySummaryData.fromJson(v as Map<String, dynamic>))
        .toList(),
    total: json['total'] as int,
    nextCursor: json['nextCursor'] as String?,
    pendingCount: json['pendingCount'] as int,
  );
}

class MedicalHistoryData {
  const MedicalHistoryData({
    required this.currentContraceptive,
    required this.menstruations,
    required this.studies,
    required this.biomarkers,
    this.studySummaries = const [],
    this.studyCount,
    this.pendingCount = 0,
  });

  final List<StudySummaryData> studySummaries;
  final int? studyCount;
  final int pendingCount;
  final ContraceptiveSelection? currentContraceptive;
  final List<MedicalHistoryMenstruationData> menstruations;
  final List<MedicalHistoryStudyData> studies;
  final List<MedicalHistoryBiomarkerData> biomarkers;

  factory MedicalHistoryData.fromJson(Map<String, dynamic> json) =>
      MedicalHistoryData(
        studySummaries: (json['studySummaries'] as List<dynamic>? ?? const [])
            .map((v) => StudySummaryData.fromJson(v as Map<String, dynamic>))
            .toList(),
        studyCount: json['studyCount'] as int?,
        pendingCount: json['pendingCount'] as int? ?? 0,
        currentContraceptive: json['currentContraceptive'] == null
            ? null
            : ContraceptiveSelection.fromJson(
                json['currentContraceptive'] as Map<String, dynamic>,
              ),
        menstruations: (json['menstruations'] as List<dynamic>)
            .map(
              (item) => MedicalHistoryMenstruationData.fromJson(
                item as Map<String, dynamic>,
              ),
            )
            .toList(),
        studies: (json['studies'] as List<dynamic>? ?? const [])
            .map(
              (item) => MedicalHistoryStudyData.fromJson(
                item as Map<String, dynamic>,
              ),
            )
            .toList(),
        biomarkers: (json['biomarkers'] as List<dynamic>)
            .map(
              (item) => MedicalHistoryBiomarkerData.fromJson(
                item as Map<String, dynamic>,
              ),
            )
            .toList(),
      );
}

class MedicalHistoryMenstruationData {
  const MedicalHistoryMenstruationData({
    required this.period,
    required this.symptoms,
    required this.frequencies,
  });

  final PeriodRegistration period;
  final List<SymptomRegistration> symptoms;
  final List<SymptomFrequency> frequencies;

  factory MedicalHistoryMenstruationData.fromJson(
    Map<String, dynamic> json,
  ) => MedicalHistoryMenstruationData(
    period: PeriodRegistration.fromJson(json['period'] as Map<String, dynamic>),
    symptoms: (json['symptoms'] as List<dynamic>)
        .map(
          (item) => SymptomRegistration.fromJson(item as Map<String, dynamic>),
        )
        .toList(),
    frequencies: (json['frequencies'] as List<dynamic>)
        .map((item) => SymptomFrequency.fromJson(item as Map<String, dynamic>))
        .toList(),
  );
}

class MedicalHistoryStudyData {
  const MedicalHistoryStudyData({
    required this.type,
    required this.date,
    this.analysis,
    this.otherStudy,
  });

  final String type;
  final DateTime? date;
  final BloodAnalysis? analysis;
  final OtherStudy? otherStudy;

  factory MedicalHistoryStudyData.fromJson(Map<String, dynamic> json) =>
      MedicalHistoryStudyData(
        type: json['type'] as String,
        date: json['date'] == null
            ? null
            : parseClinicalDate(json['date'] as String),
        analysis: json['analysis'] == null
            ? null
            : BloodAnalysis.fromJson(json['analysis'] as Map<String, dynamic>),
        otherStudy: json['otherStudy'] == null
            ? null
            : OtherStudy.fromJson(json['otherStudy'] as Map<String, dynamic>),
      );
}

class MedicalHistoryBiomarkerData {
  const MedicalHistoryBiomarkerData({
    required this.code,
    required this.name,
    required this.count,
    required this.latestDate,
    required this.latest,
    required this.trend,
  });

  final String code;
  final String name;
  final int count;
  final DateTime latestDate;
  final BloodAnalysisResult latest;
  final List<double> trend;

  factory MedicalHistoryBiomarkerData.fromJson(Map<String, dynamic> json) =>
      MedicalHistoryBiomarkerData(
        code: json['code'] as String,
        name: json['name'] as String,
        count: json['count'] as int,
        latestDate: parseClinicalDate(json['latestDate'] as String),
        latest: BloodAnalysisResult.fromJson(
          json['latest'] as Map<String, dynamic>,
        ),
        trend: (json['trend'] as List<dynamic>)
            .map((value) => (value as num).toDouble())
            .toList(),
      );
}

class SymptomRegistration {
  const SymptomRegistration({
    required this.id,
    required this.patientId,
    required this.date,
    required this.symptom,
  });

  final int id;
  final int patientId;
  final String date;
  final String symptom;

  factory SymptomRegistration.fromJson(Map<String, dynamic> json) =>
      SymptomRegistration(
        id: json['id'] as int,
        patientId: json['patientId'] as int,
        date: json['date'] as String,
        symptom: json['symptom'] as String,
      );
}

enum OtherStudyCategory {
  ultrasound('ULTRASOUND', 'Ecografía'),
  mammography('MAMMOGRAPHY', 'Mamografía'),
  papSmear('PAP_SMEAR', 'Papanicolaou (PAP)'),
  colposcopy('COLPOSCOPY', 'Colposcopía'),
  mri('MRI', 'Resonancia magnética'),
  ctScan('CT_SCAN', 'Tomografía'),
  xRay('X_RAY', 'Radiografía'),
  other('OTHER', 'Otro');

  const OtherStudyCategory(this.code, this.label);
  final String code;
  final String label;
}

/// PDF guardado sin extracción de resultados. createdAt es la fecha de carga.
class OtherStudy {
  const OtherStudy({
    required this.id,
    required this.name,
    required this.document,
    required this.createdAt,
    this.studyDate,
    this.category,
  });

  final int id;
  final String name;
  final BloodAnalysisDocument document;
  final DateTime createdAt;
  final DateTime? studyDate;
  final OtherStudyCategory? category;

  factory OtherStudy.fromJson(Map<String, dynamic> json) => OtherStudy(
    id: json['id'] as int,
    name: json['name'] as String,
    document: BloodAnalysisDocument.fromJson(
      json['document'] as Map<String, dynamic>,
    ),
    createdAt: DateTime.parse(json['createdAt'] as String),
    studyDate: json['studyDate'] == null
        ? null
        : parseClinicalDate(json['studyDate'] as String),
    category: json['category'] == null
        ? null
        : OtherStudyCategory.values.firstWhere(
            (category) => category.code == json['category'],
          ),
  );
}

class BloodAnalysis {
  const BloodAnalysis({
    required this.id,
    this.version = 0,
    required this.status,
    required this.extractionStatus,
    required this.analysisDate,
    required this.document,
    required this.results,
    this.extractionIssues = const [],
  });

  final int id;
  final int version;
  final String status;
  final String extractionStatus;
  final String? analysisDate;
  final BloodAnalysisDocument document;
  final List<BloodAnalysisResult> results;
  final List<BloodAnalysisExtractionIssue> extractionIssues;

  DateTime? get date =>
      analysisDate == null ? null : DateTime.tryParse(analysisDate!);

  factory BloodAnalysis.fromJson(Map<String, dynamic> json) => BloodAnalysis(
    id: json['id'] as int,
    version: json['version'] as int? ?? 0,
    status: json['status'] as String,
    extractionStatus: json['extractionStatus'] as String,
    analysisDate: json['analysisDate'] as String?,
    document: BloodAnalysisDocument.fromJson(
      json['document'] as Map<String, dynamic>,
    ),
    results: (json['results'] as List<dynamic>? ?? const [])
        .map(
          (result) =>
              BloodAnalysisResult.fromJson(result as Map<String, dynamic>),
        )
        .toList(),
    extractionIssues: (json['extractionIssues'] as List<dynamic>? ?? const [])
        .map(
          (issue) => BloodAnalysisExtractionIssue.fromJson(
            issue as Map<String, dynamic>,
          ),
        )
        .toList(),
  );
}

class BloodAnalysisExtractionIssue {
  const BloodAnalysisExtractionIssue({
    required this.resultId,
    required this.field,
    required this.code,
    required this.message,
  });

  final int? resultId;
  final String field;
  final String code;
  final String message;

  factory BloodAnalysisExtractionIssue.fromJson(Map<String, dynamic> json) =>
      BloodAnalysisExtractionIssue(
        resultId: json['resultId'] as int?,
        field: json['field'] as String,
        code: json['code'] as String,
        message: json['message'] as String,
      );
}

class BloodAnalysisDocument {
  const BloodAnalysisDocument({
    required this.id,
    required this.fileName,
    required this.contentType,
    required this.sizeBytes,
  });

  final int id;
  final String fileName;
  final String contentType;
  final int sizeBytes;

  factory BloodAnalysisDocument.fromJson(Map<String, dynamic> json) =>
      BloodAnalysisDocument(
        id: json['id'] as int,
        fileName: json['fileName'] as String,
        contentType: json['contentType'] as String,
        sizeBytes: json['sizeBytes'] as int,
      );
}

class BloodAnalysisResult {
  const BloodAnalysisResult({
    required this.id,
    required this.originalName,
    required this.value,
    required this.valueType,
    required this.unit,
    required this.referenceRange,
    required this.classification,
    this.classificationReason,
    this.association,
  });

  final int id;
  final String? originalName;
  final String? value;
  final String valueType;
  final String? unit;
  final BloodAnalysisReferenceRange? referenceRange;
  final String classification;
  final String? classificationReason;
  final BloodAnalysisAssociation? association;

  factory BloodAnalysisResult.fromJson(Map<String, dynamic> json) =>
      BloodAnalysisResult(
        id: json['id'] as int,
        originalName: json['originalName'] as String?,
        value: json['value'] as String?,
        valueType: json['valueType'] as String,
        unit: json['unit'] as String?,
        referenceRange: json['referenceRange'] == null
            ? null
            : BloodAnalysisReferenceRange.fromJson(
                json['referenceRange'] as Map<String, dynamic>,
              ),
        classification: json['classification'] as String,
        classificationReason: json['classificationReason'] as String?,
        association: json['association'] == null
            ? null
            : BloodAnalysisAssociation.fromJson(
                json['association'] as Map<String, dynamic>,
              ),
      );
}

class BloodAnalysisAssociation {
  const BloodAnalysisAssociation({
    required this.status,
    required this.reason,
    required this.biomarkerCode,
    this.candidateCodes = const [],
  });

  final String status;
  final String reason;
  final String? biomarkerCode;
  final List<String> candidateCodes;

  factory BloodAnalysisAssociation.fromJson(Map<String, dynamic> json) =>
      BloodAnalysisAssociation(
        status: json['status'] as String,
        reason: json['reason'] as String,
        biomarkerCode: json['biomarkerCode'] as String?,
        candidateCodes: List<String>.from(
          json['candidateCodes'] as List? ?? [],
        ),
      );
}

class BiomarkerEvolution {
  const BiomarkerEvolution({
    required this.code,
    required this.displayName,
    required this.measurements,
    required this.series,
  });

  final String code;
  final String displayName;
  final List<BiomarkerMeasurement> measurements;
  final List<BiomarkerSeries> series;

  factory BiomarkerEvolution.fromJson(Map<String, dynamic> json) {
    final biomarker = json['biomarker'] as Map<String, dynamic>;
    return BiomarkerEvolution(
      code: biomarker['code'] as String,
      displayName: biomarker['displayName'] as String,
      measurements: (json['measurements'] as List)
          .map(
            (item) =>
                BiomarkerMeasurement.fromJson(item as Map<String, dynamic>),
          )
          .toList(),
      series: (json['series'] as List)
          .map((item) => BiomarkerSeries.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}

class BiomarkerMeasurement {
  const BiomarkerMeasurement({
    required this.resultId,
    required this.analysisId,
    required this.analysisDate,
    required this.originalName,
    required this.value,
    required this.valueType,
    required this.unit,
    required this.referenceRange,
    required this.classification,
    required this.classificationReason,
    required this.documentFileName,
    required this.plotEligibility,
    required this.seriesKey,
    required this.exclusionReason,
  });

  final int resultId;
  final int analysisId;
  final String? analysisDate;
  final String? originalName;
  final String? value;
  final String valueType;
  final String? unit;
  final BloodAnalysisReferenceRange? referenceRange;
  final String classification;
  final String classificationReason;
  final String documentFileName;
  final String plotEligibility;
  final String? seriesKey;
  final String? exclusionReason;

  DateTime? get date =>
      analysisDate == null ? null : DateTime.tryParse(analysisDate!);

  factory BiomarkerMeasurement.fromJson(Map<String, dynamic> json) {
    final plot = json['plot'] as Map<String, dynamic>;
    final document = json['document'] as Map<String, dynamic>;
    return BiomarkerMeasurement(
      resultId: json['resultId'] as int,
      analysisId: json['analysisId'] as int,
      analysisDate: json['analysisDate'] as String?,
      originalName: json['originalName'] as String?,
      value: json['value'] as String?,
      valueType: json['valueType'] as String,
      unit: json['unit'] as String?,
      referenceRange: json['referenceRange'] == null
          ? null
          : BloodAnalysisReferenceRange.fromJson(
              json['referenceRange'] as Map<String, dynamic>,
            ),
      classification: json['classification'] as String,
      classificationReason: json['classificationReason'] as String,
      documentFileName: document['fileName'] as String,
      plotEligibility: plot['eligibility'] as String,
      seriesKey: plot['seriesKey'] as String?,
      exclusionReason: plot['exclusionReason'] as String?,
    );
  }
}

class BiomarkerSeries {
  const BiomarkerSeries({
    required this.key,
    required this.unit,
    required this.points,
  });

  final String key;
  final String unit;
  final List<BiomarkerPoint> points;

  factory BiomarkerSeries.fromJson(Map<String, dynamic> json) =>
      BiomarkerSeries(
        key: json['key'] as String,
        unit: json['unit'] as String,
        points: (json['points'] as List)
            .map(
              (item) => BiomarkerPoint.fromJson(item as Map<String, dynamic>),
            )
            .toList(),
      );
}

class BiomarkerPoint {
  const BiomarkerPoint({
    required this.resultId,
    required this.date,
    required this.value,
  });

  final int resultId;
  final DateTime date;
  final double value;

  factory BiomarkerPoint.fromJson(Map<String, dynamic> json) => BiomarkerPoint(
    resultId: json['resultId'] as int,
    date: DateTime.parse(json['analysisDate'] as String),
    value: (json['numericValue'] as num).toDouble(),
  );
}

class BloodAnalysisResultUpdate {
  const BloodAnalysisResultUpdate({
    required this.id,
    required this.originalName,
    required this.value,
    required this.valueType,
    required this.unit,
    required this.referenceRange,
    required this.classification,
  });

  final int? id;
  final String? originalName;
  final String? value;
  final String? valueType;
  final String? unit;
  final BloodAnalysisReferenceRange? referenceRange;
  final String classification;

  Map<String, dynamic> toJson() => {
    'id': id,
    'originalName': originalName,
    'value': value,
    if (valueType != null) 'valueType': valueType,
    'unit': unit,
    'referenceRange': referenceRange == null
        ? null
        : {
            'minimum': referenceRange!.minimum,
            'maximum': referenceRange!.maximum,
            'originalText': referenceRange!.originalText,
            if (referenceRange!.minimumInclusive != null)
              'minimumInclusive': referenceRange!.minimumInclusive,
            if (referenceRange!.maximumInclusive != null)
              'maximumInclusive': referenceRange!.maximumInclusive,
          },
    'classification': classification,
  };
}

class BloodAnalysisReferenceRange {
  const BloodAnalysisReferenceRange({
    required this.minimum,
    required this.maximum,
    required this.originalText,
    this.minimumInclusive,
    this.maximumInclusive,
  });

  final String? minimum;
  final String? maximum;
  final String? originalText;
  final bool? minimumInclusive;
  final bool? maximumInclusive;

  factory BloodAnalysisReferenceRange.fromJson(Map<String, dynamic> json) =>
      BloodAnalysisReferenceRange(
        minimum: json['minimum'] as String?,
        maximum: json['maximum'] as String?,
        originalText: json['originalText'] as String?,
        minimumInclusive: json['minimumInclusive'] as bool?,
        maximumInclusive: json['maximumInclusive'] as bool?,
      );
}

class DuplicateStudyNameException extends CiclaApiException {
  const DuplicateStudyNameException()
    : super(
        'Ya tenés un estudio con ese nombre. Elegí otro nombre.',
        errorCode: 'STUDY_NAME_ALREADY_EXISTS',
        statusCode: 409,
      );
}

class OtherStudyValidationException extends CiclaApiException {
  const OtherStudyValidationException(
    super.message, {
    required this.code,
    required this.fieldErrors,
  });

  factory OtherStudyValidationException.fromResponse(String body) {
    try {
      final error = jsonDecode(body) as Map<String, dynamic>;
      return OtherStudyValidationException(
        error['message'] as String? ?? 'Revisá los datos del estudio.',
        code: error['code'] as String? ?? 'VALIDATION_ERROR',
        fieldErrors: error['fieldErrors'] is Map
            ? Map<String, String>.from(error['fieldErrors'] as Map)
            : const {},
      );
    } on FormatException {
      return const OtherStudyValidationException(
        'Revisá los datos del estudio.',
        code: 'VALIDATION_ERROR',
        fieldErrors: {},
      );
    } on TypeError {
      return const OtherStudyValidationException(
        'Revisá los datos del estudio.',
        code: 'VALIDATION_ERROR',
        fieldErrors: {},
      );
    }
  }

  final String code;
  final Map<String, String> fieldErrors;
}

class OtherStudyNotFoundException extends CiclaApiException {
  const OtherStudyNotFoundException()
    : super(
        'No se encontró el estudio. Volvé a tus estudios para actualizar la lista.',
        errorCode: 'STUDY_NOT_FOUND',
        statusCode: 404,
      );
}

/// Error al subir un análisis. [code] es el código del contrato, como `INVALID_PDF`.
class AnalysisUploadException extends CiclaApiException {
  const AnalysisUploadException(
    super.message, {
    this.code,
    required this.retryable,
  });

  const AnalysisUploadException.connection()
    : code = null,
      retryable = true,
      super('No pudimos conectarnos. Revisá tu conexión e intentá de nuevo.');

  final String? code;

  /// `true` si conviene reintentar con el mismo archivo; `false` si hay que elegir otro.
  final bool retryable;
}

class DuplicateSymptomException extends CiclaApiException {
  const DuplicateSymptomException()
    : super(
        'Este síntoma ya está registrado para ese día.',
        errorCode: 'DUPLICATE_SYMPTOM',
        statusCode: 409,
      );
}

class CiclaApiException implements Exception {
  const CiclaApiException(this.message, {this.errorCode, this.statusCode});

  factory CiclaApiException.fromResponse(
    http.Response response, {
    required String fallbackMessage,
  }) {
    final error = CiclaApiClient._errorBody(response);
    return CiclaApiException(
      error?['message'] as String? ?? fallbackMessage,
      errorCode: error?['code'] as String?,
      statusCode: response.statusCode,
    );
  }

  final String message;
  final String? errorCode;
  final int? statusCode;

  @override
  String toString() => message;
}

class BloodAnalysisApiException extends CiclaApiException {
  const BloodAnalysisApiException(
    super.message, {
    required this.code,
    required this.fieldErrors,
  });

  factory BloodAnalysisApiException.fromResponse(String body) {
    try {
      final error = jsonDecode(body) as Map<String, dynamic>;
      return BloodAnalysisApiException(
        error['message'] as String? ?? 'Revisá los datos del análisis.',
        code: error['code'] as String? ?? 'VALIDATION_ERROR',
        fieldErrors: error['fieldErrors'] is Map
            ? Map<String, String>.from(error['fieldErrors'] as Map)
            : const {},
      );
    } on FormatException {
      return const BloodAnalysisApiException(
        'Revisá los datos del análisis.',
        code: 'VALIDATION_ERROR',
        fieldErrors: {},
      );
    } on TypeError {
      return const BloodAnalysisApiException(
        'Revisá los datos del análisis.',
        code: 'VALIDATION_ERROR',
        fieldErrors: {},
      );
    }
  }

  final String code;
  final Map<String, String> fieldErrors;
}

class RegistrationApiException extends CiclaApiException {
  const RegistrationApiException(
    super.message, {
    required this.code,
    required this.fieldErrors,
  });

  final String code;
  final Map<String, String> fieldErrors;
}

class PatientAccount {
  const PatientAccount({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.birthDate,
    required this.status,
    this.age,
    this.verificationEmailSent = false,
  });

  final int id;
  final String firstName;
  final String lastName;
  final String email;
  final String? birthDate;
  final String status;
  final int? age;
  final bool verificationEmailSent;

  factory PatientAccount.fromJson(Map<String, dynamic> json) => PatientAccount(
    id: json['id'] as int,
    firstName: json['firstName'] as String,
    lastName: json['lastName'] as String,
    email: json['email'] as String,
    birthDate: json['birthDate'] as String?,
    status: json['status'] as String,
    age: json['age'] as int?,
    verificationEmailSent: json['verificationEmailSent'] as bool? ?? false,
  );
}

class AuthSession {
  const AuthSession({
    required this.token,
    required this.expiresAt,
    required this.patient,
  });
  final String token;
  final DateTime expiresAt;
  final PatientAccount patient;
  @override
  String toString() => 'AuthSession[redacted]';
}

class LoginApiException extends RegistrationApiException {
  const LoginApiException(
    super.message, {
    required super.code,
    required super.fieldErrors,
  });
}

class SessionExpiredException extends CiclaApiException {
  const SessionExpiredException()
    : super('Tu sesión venció. Volvé a iniciar sesión.');
}

class ContraceptiveMethod {
  const ContraceptiveMethod({required this.code, required this.displayName});
  final String code;
  final String displayName;

  factory ContraceptiveMethod.fromJson(Map<String, dynamic> json) =>
      ContraceptiveMethod(
        code: json['code'] as String,
        displayName: json['displayName'] as String,
      );
}

class ContraceptiveSelection {
  const ContraceptiveSelection({
    required this.id,
    required this.patientId,
    required this.methodCode,
    required this.methodDisplayName,
    required this.methodName,
    required this.methodActive,
    required this.selectedAt,
    required this.endedAt,
    required this.current,
  });
  final int id;
  final int patientId;
  final String methodCode;
  final String methodDisplayName;
  final String? methodName;
  final bool methodActive;
  final DateTime selectedAt;
  final DateTime? endedAt;
  final bool current;

  factory ContraceptiveSelection.fromJson(Map<String, dynamic> json) =>
      ContraceptiveSelection(
        id: json['id'] as int,
        patientId: json['patientId'] as int,
        methodCode: json['methodCode'] as String,
        methodDisplayName: json['methodDisplayName'] as String,
        methodName: json['methodName'] as String?,
        methodActive: json['methodActive'] as bool,
        selectedAt: DateTime.parse(json['selectedAt'] as String),
        endedAt: json['endedAt'] == null
            ? null
            : DateTime.parse(json['endedAt'] as String),
        current: json['current'] as bool,
      );
}

class ContraceptiveApiException extends CiclaApiException {
  const ContraceptiveApiException(
    super.message, {
    required this.code,
    required this.fieldErrors,
  });
  final String code;
  final Map<String, String> fieldErrors;
}
