import 'dart:convert';
import 'dart:typed_data';

import 'package:cicla_mobile/src/analysis/blood_analysis_history_screen.dart';
import 'package:cicla_mobile/src/analysis/blood_analysis_review_screen.dart';
import 'package:cicla_mobile/src/analysis/blood_analysis_upload_screen.dart';
import 'package:cicla_mobile/src/analysis/selected_pdf.dart';
import 'package:cicla_mobile/src/analysis/study_form_fields.dart';
import 'package:cicla_mobile/src/calendar/cicla_date_picker.dart';
import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _pdfBytes = Uint8List.fromList(utf8.encode('%PDF-1.7 contenido'));

SelectedPdf _pdf(String name, {int? sizeBytes}) => SelectedPdf(
  name: name,
  sizeBytes: sizeBytes ?? _pdfBytes.length,
  readBytes: () async => _pdfBytes,
);

Future<void> _showUpload(
  WidgetTester tester,
  _UploadApi api,
  List<SelectedPdf?> picks, {
  bool isOtherStudy = false,
  String otherType = 'ULTRASOUND',
  bool chooseType = true,
}) async {
  var keys = 0;
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildCiclaTheme(),
      home: BloodAnalysisUploadScreen(
        apiClient: api,
        pickPdf: () async => picks.removeAt(0),
        newKey: () => 'key-${++keys}',
      ),
    ),
  );
  if (chooseType) {
    await _chooseType(tester, isOtherStudy ? otherType : bloodAnalysisType);
  }
}

Future<void> _chooseType(WidgetTester tester, String type) async {
  final tile = find.byKey(Key('study-type-$type'));
  await tester.ensureVisible(tile);
  await tester.tap(tile);
  await tester.pumpAndSettle();
}

Future<void> _fillDate(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('other-study-date')));
  await tester.tap(find.byKey(const Key('other-study-date')));
  await tester.pumpAndSettle();
  final picker = tester.widget<CiclaDatePicker>(find.byType(CiclaDatePicker));
  expect(picker.lastDate, DateUtils.dateOnly(DateTime.now()));
  await tester.tap(find.byKey(const Key('confirm-date')));
  await tester.pumpAndSettle();
}

Future<void> _choose(
  WidgetTester tester, {
  bool another = false,
  bool fillMetadata = true,
}) async {
  final target = find.byKey(Key(another ? 'upload-change' : 'upload-choose'));
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
  if (fillMetadata && find.text('Elegir fecha').evaluate().isNotEmpty) {
    await _fillDate(tester);
  }
}

Future<void> _submit(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('upload-submit')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('cannot upload without choosing a type and a date', (
    tester,
  ) async {
    final api = _UploadApi();
    await _showUpload(tester, api, [_pdf('ecografia.pdf')], chooseType: false);
    expect(find.byKey(const Key('other-study-date')), findsNothing);
    await _choose(tester, fillMetadata: false);
    await _submit(tester);
    expect(find.text('Elegí el tipo de estudio.'), findsOneWidget);
    await _chooseType(tester, 'ULTRASOUND');
    expect(find.textContaining('sin extraer ni interpretar'), findsOneWidget);
    await _submit(tester);
    expect(find.text('Elegí el tipo de estudio.'), findsNothing);
    expect(find.text('Elegí la fecha del estudio.'), findsOneWidget);
    expect(api.otherUploads, isEmpty);
    expect(api.uploads, isEmpty);
  });

  testWidgets('a typed study is named after its type, without asking', (
    tester,
  ) async {
    final api = _UploadApi();
    await _showUpload(tester, api, [_pdf('eco.pdf')], isOtherStudy: true);
    await _choose(tester);
    expect(find.byKey(const Key('other-study-name')), findsNothing);
    await _submit(tester);
    expect(api.otherUploads, hasLength(1));
    expect(api.renames, isEmpty);
    expect(find.text('Ecografía'), findsWidgets);
  });

  testWidgets('an Otro study takes the chosen name after the upload', (
    tester,
  ) async {
    final api = _UploadApi();
    await _showUpload(
      tester,
      api,
      [_pdf('eco.pdf')],
      isOtherStudy: true,
      otherType: 'OTHER',
    );
    await _choose(tester);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('other-study-name')))
          .controller!
          .text,
      isEmpty,
    );
    await _submit(tester);
    expect(find.text('Ingresá un nombre para el estudio.'), findsOneWidget);
    expect(api.otherUploads, isEmpty);
    await tester.enterText(
      find.byKey(const Key('other-study-name')),
      '  Densitometría ',
    );
    await _submit(tester);
    expect(api.renames, ['Densitometría']);
    expect(find.text('Densitometría'), findsOneWidget);
    expect(find.byKey(const Key('upload-rename-failed')), findsNothing);
  });

  testWidgets('a failed rename still keeps the uploaded study', (tester) async {
    final api = _UploadApi()..failRename = true;
    await _showUpload(
      tester,
      api,
      [_pdf('eco.pdf')],
      isOtherStudy: true,
      otherType: 'OTHER',
    );
    await _choose(tester);
    await tester.enterText(
      find.byKey(const Key('other-study-name')),
      'Densitometría',
    );
    await _submit(tester);
    expect(api.otherUploads, hasLength(1));
    expect(find.text('Guardamos tu estudio'), findsOneWidget);
    expect(find.text('eco.pdf'), findsOneWidget);
    expect(find.byKey(const Key('upload-rename-failed')), findsOneWidget);
  });

  testWidgets('other study saves PDF without review of results', (
    tester,
  ) async {
    final api = _UploadApi();
    await _showUpload(tester, api, [_pdf('ecografia.pdf')], isOtherStudy: true);
    await _choose(tester);
    expect(find.text('ecografia.pdf'), findsOneWidget);
    await _submit(tester);
    expect(api.otherUploads, hasLength(1));
    expect(api.otherUploads.single.category, OtherStudyCategory.ultrasound);
    expect(
      api.otherUploads.single.studyDate,
      DateUtils.dateOnly(DateTime.now()),
    );
    expect(api.uploads, isEmpty);
    expect(find.text('Guardamos tu estudio'), findsOneWidget);
    expect(find.text('El PDF quedó guardado en tu cuenta.'), findsOneWidget);
    expect(find.byKey(const Key('review-uploaded-analysis')), findsNothing);
    expect(find.textContaining('Todavía falta revisarlo'), findsNothing);
  });

  testWidgets(
    'uncertain upload locks its metadata and PDF until retry resolves',
    (tester) async {
      final api = _UploadApi()
        ..failures = [const AnalysisUploadException.connection()];
      await _showUpload(tester, api, [
        _pdf('ecografia.pdf'),
      ], isOtherStudy: true);
      await _choose(tester);
      await _submit(tester);
      expect(find.byKey(const Key('upload-unresolved')), findsOneWidget);
      expect(
        tester
            .widget<InkWell>(find.byKey(const Key('study-type-MAMMOGRAPHY')))
            .onTap,
        isNull,
      );
      expect(
        tester
            .widget<StudyDateField>(find.byKey(const Key('other-study-date')))
            .onTap,
        isNull,
      );
      expect(
        tester
            .widget<TextButton>(find.byKey(const Key('upload-change')))
            .onPressed,
        isNull,
      );
      await _submit(tester);
      expect(api.otherUploads.map((upload) => upload.key), ['key-1', 'key-1']);
      expect(api.otherUploads.last.category, OtherStudyCategory.ultrasound);
      expect(find.text('Guardamos tu estudio'), findsOneWidget);
    },
  );

  testWidgets('lost response after server save recovers exactly one study', (
    tester,
  ) async {
    final api = _UploadApi()..loseNextOtherResponse = true;
    await _showUpload(tester, api, [_pdf('ecografia.pdf')], isOtherStudy: true);
    await _choose(tester);
    await _submit(tester);
    expect(api.savedOtherStudies, hasLength(1));
    expect(find.byKey(const Key('upload-unresolved')), findsOneWidget);
    await _submit(tester);
    expect(api.savedOtherStudies, hasLength(1));
    expect(api.otherUploads.map((upload) => upload.key), ['key-1', 'key-1']);
    expect(find.text('Guardamos tu estudio'), findsOneWidget);
  });

  testWidgets(
    'definitive rejection clears uncertain attempt and allows another PDF',
    (tester) async {
      final api = _UploadApi()
        ..failures = [
          const AnalysisUploadException(
            'El PDF está dañado.',
            code: 'INVALID_PDF',
            retryable: false,
          ),
        ];
      await _showUpload(tester, api, [
        _pdf('corrupto.pdf'),
        _pdf('valido.pdf'),
      ], isOtherStudy: true);
      await _choose(tester);
      await _submit(tester);
      expect(find.byKey(const Key('upload-unresolved')), findsNothing);
      expect(find.byKey(const Key('upload-choose')), findsOneWidget);
      await _choose(tester);
      await _submit(tester);
      expect(api.otherUploads.map((upload) => upload.key), ['key-1', 'key-2']);
      expect(find.text('Guardamos tu estudio'), findsOneWidget);
    },
  );

  testWidgets('replacing PDF before submission renews its key', (tester) async {
    final api = _UploadApi();
    await _showUpload(tester, api, [
      _pdf('primero.pdf'),
      _pdf('segundo.pdf'),
    ], isOtherStudy: true);
    await _choose(tester);
    await _choose(tester, another: true);
    await _submit(tester);
    expect(api.otherUploads.single.key, 'key-2');
    expect(api.otherUploads.single.fileName, 'segundo.pdf');
    expect(api.uploads, isEmpty);
  });

  testWidgets(
    'PDF appears above metadata and field errors clear individually',
    (tester) async {
      final api = _UploadApi();
      await _showUpload(
        tester,
        api,
        [_pdf('ecografia.pdf')],
        isOtherStudy: true,
        otherType: 'OTHER',
      );
      await _choose(tester, fillMetadata: false);
      expect(
        tester.getTopLeft(find.byKey(const Key('upload-file'))).dy,
        lessThan(
          tester.getTopLeft(find.byKey(const Key('other-study-name'))).dy,
        ),
      );
      await tester.enterText(find.byKey(const Key('other-study-name')), ' ');
      await _submit(tester);
      expect(find.text('Elegí la fecha del estudio.'), findsOneWidget);
      expect(find.text('Ingresá un nombre para el estudio.'), findsOneWidget);
      await _fillDate(tester);
      expect(find.text('Elegí la fecha del estudio.'), findsNothing);
      expect(find.text('Ingresá un nombre para el estudio.'), findsOneWidget);
      expect(api.otherUploads, isEmpty);
    },
  );

  testWidgets('other study rejects oversized files before upload', (
    tester,
  ) async {
    final api = _UploadApi();
    await _showUpload(tester, api, [
      _pdf('grande.pdf', sizeBytes: maxAnalysisDocumentBytes + 1),
    ], isOtherStudy: true);
    await _choose(tester, fillMetadata: false);
    expect(find.text('El PDF no puede superar los 10 MB.'), findsOneWidget);
    expect(api.otherUploads, isEmpty);
  });

  testWidgets('uploads the chosen PDF and explains it still needs review', (
    tester,
  ) async {
    final api = _UploadApi();
    await _showUpload(tester, api, [_pdf('laboratorio.pdf')]);

    await _choose(tester);
    expect(find.text('laboratorio.pdf'), findsOneWidget);
    expect(find.text('18 B'), findsOneWidget);

    await _submit(tester);

    expect(find.byKey(const Key('upload-success')), findsOneWidget);
    expect(find.text('Guardamos tu estudio'), findsOneWidget);
    expect(api.uploads, hasLength(1));
    expect(api.uploads.single.fileName, 'laboratorio.pdf');
    expect(api.uploads.single.bytes, _pdfBytes);
    expect(api.uploads.single.key, 'key-1');

    await tester.tap(find.byKey(const Key('review-uploaded-analysis')));
    await tester.pumpAndSettle();
    expect(find.text('Revisar análisis'), findsOneWidget);
    expect(find.byKey(const Key('review-no-results')), findsOneWidget);
  });

  testWidgets('a review confirmed after uploading closes the upload with it', (
    tester,
  ) async {
    final api = _UploadApi();
    final popped = <Object?>[];
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final picks = <SelectedPdf?>[_pdf('laboratorio.pdf')];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCiclaTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async => popped.add(
                  await Navigator.of(context).push<Object>(
                    MaterialPageRoute(
                      builder: (_) => BloodAnalysisUploadScreen(
                        apiClient: api,
                        pickPdf: () async => picks.removeAt(0),
                        newKey: () => 'key-1',
                      ),
                    ),
                  ),
                ),
                child: const Text('Abrir carga'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir carga'));
    await tester.pumpAndSettle();
    await _chooseType(tester, bloodAnalysisType);
    await _choose(tester);
    await _submit(tester);
    await tester.tap(find.byKey(const Key('review-uploaded-analysis')));
    await tester.pumpAndSettle();
    // The review closes with the confirmed analysis (see its own tests).
    final confirmed = pendingAnalysis(resultId: 501, value: '92');
    Navigator.of(tester.element(find.byType(BloodAnalysisReviewScreen)))
        .pop(confirmed);
    await tester.pumpAndSettle();
    expect(find.byType(BloodAnalysisUploadScreen), findsNothing);
    expect(popped, [confirmed]);
    expect(api.requestedAnalysisIds, isEmpty);
  });

  testWidgets('reloads the uploaded analysis after returning from review', (
    tester,
  ) async {
    final api = _UploadApi();
    await _showUpload(tester, api, [_pdf('laboratorio.pdf')]);
    await _choose(tester);
    await _submit(tester);

    await tester.tap(find.byKey(const Key('review-uploaded-analysis')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('review-no-results')), findsOneWidget);

    api.latest = pendingAnalysis(resultId: 701, value: 'corregido');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(api.requestedAnalysisIds, [37]);

    await tester.tap(find.byKey(const Key('review-uploaded-analysis')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('review-result-701')), findsOneWidget);
  });

  testWidgets('retrying after a lost connection reuses the same key', (
    tester,
  ) async {
    final api = _UploadApi()
      ..failures = [const AnalysisUploadException.connection()];
    await _showUpload(tester, api, [_pdf('laboratorio.pdf')]);

    await _choose(tester);
    await _submit(tester);
    expect(
      find.text(
        'No pudimos conectarnos. Revisá tu conexión e intentá de nuevo.',
      ),
      findsOneWidget,
    );
    expect(find.text('Reintentar'), findsOneWidget);
    expect(find.text('laboratorio.pdf'), findsOneWidget);

    await _submit(tester);

    expect(find.text('Guardamos tu estudio'), findsOneWidget);
    expect(api.uploads.map((upload) => upload.key), ['key-1', 'key-1']);
  });

  for (final code in [
    'PDF_PROCESSING_BUSY',
    'PDF_PROCESSING_TIMEOUT',
    'PDF_PROCESSING_UNAVAILABLE',
  ]) {
    testWidgets('$code keeps the PDF and its key for explicit retry', (
      tester,
    ) async {
      final api = _UploadApi()
        ..failures = [
          AnalysisUploadException(
            'Reintentá esta carga.',
            code: code,
            retryable: true,
          ),
        ];
      await _showUpload(tester, api, [_pdf('sintetico.pdf')]);
      await _choose(tester);
      await _submit(tester);
      expect(find.text('Reintentá esta carga.'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
      expect(find.text('sintetico.pdf'), findsOneWidget);
      await _submit(tester);
      expect(find.text('Guardamos tu estudio'), findsOneWidget);
      expect(api.uploads.map((upload) => upload.key), ['key-1', 'key-1']);
      expect(api.uploads.first.bytes, orderedEquals(api.uploads.last.bytes));
    });
  }

  testWidgets('choosing another file uses a new key', (tester) async {
    final api = _UploadApi()
      ..failures = [const AnalysisUploadException.connection()];
    await _showUpload(tester, api, [_pdf('primero.pdf'), _pdf('segundo.pdf')]);

    await _choose(tester);
    await _submit(tester);
    await _choose(tester, another: true);
    await _submit(tester);

    expect(api.uploads.map((upload) => upload.key), ['key-1', 'key-2']);
    expect(api.uploads.last.fileName, 'segundo.pdf');
  });

  testWidgets('rejected documents ask for another file', (tester) async {
    final api = _UploadApi()
      ..failures = [
        const AnalysisUploadException(
          'El PDF está protegido con contraseña.',
          code: 'PASSWORD_PROTECTED_PDF',
          retryable: false,
        ),
      ];
    await _showUpload(tester, api, [_pdf('protegido.pdf')]);

    await _choose(tester);
    await _submit(tester);

    expect(find.text('El PDF está protegido con contraseña.'), findsOneWidget);
    expect(find.text('protegido.pdf'), findsNothing);
    expect(find.byKey(const Key('upload-choose')), findsOneWidget);
    expect(find.text('Reintentar'), findsNothing);
  });

  testWidgets('processing budget rejection allows selecting another document', (
    tester,
  ) async {
    const message = 'El PDF supera los límites de procesamiento.';
    final api = _UploadApi()
      ..failures = [
        const AnalysisUploadException(
          message,
          code: 'PDF_PROCESSING_LIMIT_EXCEEDED',
          retryable: false,
        ),
      ];
    await _showUpload(tester, api, [_pdf('extenso.pdf'), _pdf('corto.pdf')]);
    await _choose(tester);
    await _submit(tester);
    expect(find.text(message), findsOneWidget);
    expect(find.text('extenso.pdf'), findsNothing);
    expect(find.text('Reintentar'), findsNothing);
    await _choose(tester);
    await _submit(tester);
    expect(api.uploads.map((upload) => upload.key), ['key-1', 'key-2']);
    expect(api.uploads.last.fileName, 'corto.pdf');
  });

  testWidgets('files over 10 MB are rejected without uploading', (
    tester,
  ) async {
    final api = _UploadApi();
    await _showUpload(tester, api, [
      _pdf('grande.pdf', sizeBytes: maxAnalysisDocumentBytes + 1),
    ]);

    await _choose(tester);

    expect(find.text('El PDF no puede superar los 10 MB.'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('upload-submit')))
          .onPressed,
      isNull,
    );
    expect(api.uploads, isEmpty);
  });

  testWidgets('files that are not PDFs are rejected without uploading', (
    tester,
  ) async {
    final api = _UploadApi();
    await _showUpload(tester, api, [_pdf('foto.png')]);

    await _choose(tester);

    expect(find.text('El archivo debe ser un PDF.'), findsOneWidget);
    expect(api.uploads, isEmpty);
  });

  testWidgets('cancelling the picker keeps the screen as it was', (
    tester,
  ) async {
    final api = _UploadApi();
    await _showUpload(tester, api, [null]);

    await _choose(tester);

    expect(find.byKey(const Key('upload-choose')), findsOneWidget);
    expect(find.byKey(const Key('upload-error')), findsNothing);
  });

  testWidgets('history opens the upload screen from the plus button', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCiclaTheme(),
        home: BloodAnalysisHistoryScreen(apiClient: _UploadApi()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Cargar estudio'));
    await tester.pumpAndSettle();

    expect(find.text('Cargar estudio'), findsWidgets);
    expect(find.byKey(const Key('study-type-BLOOD_ANALYSIS')), findsOneWidget);
    expect(find.byKey(const Key('study-type-OTHER')), findsOneWidget);
    expect(find.byKey(const Key('upload-choose')), findsOneWidget);
  });
}

class _Upload {
  const _Upload(
    this.bytes,
    this.fileName,
    this.key, {
    this.studyDate,
    this.category,
  });

  final Uint8List bytes;
  final String fileName;
  final String key;
  final DateTime? studyDate;
  final OtherStudyCategory? category;
}

class _UploadApi extends CiclaApiClient {
  _UploadApi()
    : super(config: const AppConfig(apiBaseUrl: 'http://localhost:8080'));

  final List<_Upload> uploads = [];
  final List<_Upload> otherUploads = [];
  final Map<String, OtherStudy> savedOtherStudies = {};
  bool loseNextOtherResponse = false;
  final List<String> renames = [];
  bool failRename = false;

  @override
  Future<OtherStudy> updateOtherStudy({
    required int studyId,
    required String name,
    required DateTime studyDate,
    required OtherStudyCategory category,
  }) async {
    if (failRename) throw const DuplicateStudyNameException();
    renames.add(name);
    final saved = savedOtherStudies.values.single;
    return OtherStudy(
      id: studyId,
      name: name,
      document: saved.document,
      createdAt: saved.createdAt,
      studyDate: studyDate,
      category: category,
    );
  }

  @override
  Future<List<OtherStudy>> getOtherStudies() async => [];
  List<AnalysisUploadException> failures = [];
  BloodAnalysis? latest;
  final List<int> requestedAnalysisIds = [];

  @override
  Future<List<BloodAnalysis>> getBloodAnalyses() async => [];

  @override
  Future<BloodAnalysis> getBloodAnalysis(int analysisId) async {
    requestedAnalysisIds.add(analysisId);
    return latest ?? pendingAnalysis(resultId: 501, value: '92');
  }

  @override
  Future<OtherStudy> uploadOtherStudy({
    required Uint8List bytes,
    required String fileName,
    required String idempotencyKey,
    required DateTime studyDate,
    required OtherStudyCategory category,
  }) async {
    otherUploads.add(
      _Upload(
        bytes,
        fileName,
        idempotencyKey,
        studyDate: studyDate,
        category: category,
      ),
    );
    if (failures.isNotEmpty) throw failures.removeAt(0);
    final saved = savedOtherStudies.putIfAbsent(
      idempotencyKey,
      () => OtherStudy(
        id: 50,
        name: fileName,
        document: BloodAnalysisDocument(
          id: 90,
          fileName: fileName,
          contentType: 'application/pdf',
          sizeBytes: bytes.length,
        ),
        createdAt: DateTime.utc(2026, 10, 23),
        studyDate: studyDate,
        category: category,
      ),
    );
    if (loseNextOtherResponse) {
      loseNextOtherResponse = false;
      throw const AnalysisUploadException.connection();
    }
    return saved;
  }

  @override
  Future<BloodAnalysis> uploadBloodAnalysis({
    required Uint8List bytes,
    required String fileName,
    required String idempotencyKey,
  }) async {
    uploads.add(_Upload(bytes, fileName, idempotencyKey));
    if (failures.isNotEmpty) throw failures.removeAt(0);
    return BloodAnalysis(
      id: 37,
      status: 'PENDING_REVIEW',
      extractionStatus: 'FAILED',
      analysisDate: null,
      document: BloodAnalysisDocument(
        id: 81,
        fileName: fileName,
        contentType: 'application/pdf',
        sizeBytes: bytes.length,
      ),
      results: const [],
    );
  }
}

BloodAnalysis pendingAnalysis({required int resultId, required String value}) =>
    BloodAnalysis(
      id: 37,
      status: 'PENDING_REVIEW',
      extractionStatus: 'PARTIAL',
      analysisDate: '2026-10-10',
      document: const BloodAnalysisDocument(
        id: 81,
        fileName: 'laboratorio.pdf',
        contentType: 'application/pdf',
        sizeBytes: 18,
      ),
      results: [
        BloodAnalysisResult(
          id: resultId,
          originalName: 'Glucosa',
          value: value,
          valueType: 'QUALITATIVE',
          unit: null,
          referenceRange: null,
          classification: 'UNCLASSIFIED',
        ),
      ],
    );
