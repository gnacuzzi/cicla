import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cicla_mobile/src/analysis/blood_analysis_document_screen.dart';
import 'package:cicla_mobile/src/analysis/blood_analysis_history_screen.dart';
import 'package:cicla_mobile/src/analysis/biomarker_evolution_chart.dart';
import 'package:cicla_mobile/src/analysis/other_study_detail_screen.dart';
import 'package:cicla_mobile/src/analysis/other_study_edit_screen.dart';
import 'package:cicla_mobile/src/calendar/calendar_dates.dart';
import 'package:cicla_mobile/src/history/medical_history_summary.dart';
import 'package:cicla_mobile/src/history/period_detail_screen.dart';
import 'package:cicla_mobile/src/analysis/blood_analysis_detail_screen.dart';
import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/contraception/contraceptive_editor.dart';
import 'package:cicla_mobile/src/history/medical_history_biomarker_row.dart';
import 'package:cicla_mobile/src/history/medical_history_screen.dart';
import 'package:cicla_mobile/src/history/medical_history_filters.dart';
import 'package:cicla_mobile/src/history/medical_history_state.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:cicla_mobile/src/symptoms/symptom_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pdfrx/pdfrx.dart';

import 'support/medical_history_test_data.dart';

Future<void> _show(
  WidgetTester tester,
  _Backend backend, {
  double scale = 1,
  bool fromStudies = false,
}) async {
  final refresh = ValueNotifier(0);
  addTearDown(refresh.dispose);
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
      home: fromStudies
          ? BloodAnalysisHistoryScreen(apiClient: backend.api, refresh: refresh)
          : MedicalHistoryScreen(apiClient: backend.api),
    ),
  );
  await tester.pumpAndSettle();
  if (fromStudies) {
    // Like the shell, coming back from Historia refreshes Estudios.
    unawaited(
      Navigator.of(tester.element(find.byType(BloodAnalysisHistoryScreen)))
          .push(
            MaterialPageRoute<void>(
              builder: (_) => MedicalHistoryScreen(apiClient: backend.api),
            ),
          )
          .then((_) => refresh.value++),
    );
    await tester.pumpAndSettle();
  }
  await tester.scrollUntilVisible(
    find.byKey(const Key('medical-history-documents')),
    200,
  );
  await tester.pumpAndSettle();
}

Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(finder, findsOneWidget);
}

Future<void> _tapVisible(
  WidgetTester tester,
  Finder target, {
  bool settle = true,
}) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(target, 200);
  }
  await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(target);
  if (settle) await tester.pumpAndSettle();
}

/// Opens the original PDF from the other study's detail.
Future<void> _openOtherDocument(WidgetTester tester) async {
  await _tapVisible(
    tester,
    find.byKey(const Key('open-other-study-document')),
    settle: false,
  );
  await _waitFor(tester, find.text('Página 1 de 1'));
  await tester.pumpAndSettle();
}

/// Pull to refresh on the screen on top.
Future<void> _pullToRefresh(WidgetTester tester) async {
  unawaited(
    tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator).last)
        .onRefresh(),
  );
  await tester.pumpAndSettle();
}

/// Historia is a tab without a back button; this is the system back.
Future<void> _leaveHistory(WidgetTester tester) async {
  Navigator.of(tester.element(find.byType(MedicalHistoryScreen))).pop();
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final library = File('build/native_assets/macos/libpdfium.dylib');
    if (Platform.isMacOS && library.existsSync()) {
      Pdfrx.pdfiumModulePath = library.absolute.path;
    }
    await pdfrxInitialize();
  });

  registerCombinedMedicalHistoryFlowTest();
  registerMedicalHistoryRefreshPositionTests();

  testWidgets(
    'deleted other study disappears from the existing studies screen on return from history',
    (tester) async {
      final backend = _Backend();
      await _show(tester, backend, fromStudies: true);
      await _tapVisible(
        tester,
        find.byKey(const Key('history-document-otherStudy-7')),
      );
      expect(find.byType(OtherStudyDetailScreen), findsOneWidget);
      await _tapVisible(tester, find.byKey(const Key('delete-other-study')));
      await _tapVisible(
        tester,
        find.byKey(const Key('confirm-delete-other-study')),
      );
      expect(find.text('Eliminamos el estudio.'), findsOneWidget);
      expect(
        find.byKey(const Key('history-document-otherStudy-7')),
        findsNothing,
      );
      await _leaveHistory(tester);
      expect(find.text('Estudios'), findsOneWidget);
      expect(find.byKey(const Key('other-study-7')), findsNothing);
      expect(find.byKey(const Key('blood-analysis-7')), findsOneWidget);
      expect(backend.studyDeleteRequests, [7]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'returning from a missing PDF refreshes the history with a valid offset',
    (tester) async {
      final backend = _Backend();
      await _show(tester, backend);
      final tile = find.byKey(const Key('history-document-otherStudy-7'));
      await Scrollable.ensureVisible(tester.element(tile), alignment: 0.5);
      await tester.pumpAndSettle();
      final position = Scrollable.of(tester.element(tile)).position;
      final before = position.pixels;
      await tester.tap(tile);
      await tester.pumpAndSettle();
      backend.deletedStudies.add(7);
      await _tapVisible(
        tester,
        find.byKey(const Key('open-other-study-document')),
      );
      expect(find.text('Este estudio ya no está disponible.'), findsOneWidget);
      await _tapVisible(tester, find.text('Volver a estudios'));
      expect(find.byType(OtherStudyDetailScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(tile, findsNothing);
      expect(
        position.pixels,
        closeTo(
          before.clamp(position.minScrollExtent, position.maxScrollExtent),
          0.1,
        ),
      );
      final blood = find.byKey(const Key('history-document-bloodAnalysis-7'));
      if (blood.evaluate().isEmpty) {
        await tester.scrollUntilVisible(blood, 200);
      }
      expect(blood, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final fullList in [false, true]) {
    testWidgets(
      'other study metadata, original PDF and actions work from ${fullList ? 'all documents' : 'the summary'}',
      (tester) async {
        final backend = _Backend();
        await _show(tester, backend);
        if (fullList) {
          await _tapVisible(
            tester,
            find.byKey(const Key('history-all-documents')),
          );
        }
        final tile = find.byKey(const Key('history-document-otherStudy-7'));
        await _tapVisible(tester, tile);
        final original = tester
            .widget<OtherStudyDetailScreen>(find.byType(OtherStudyDetailScreen))
            .study;
        expect(original.id, 7);
        expect(original.name, 'Ecografía de control');
        expect(original.studyDate, DateTime(2026, 10, 10));
        expect(original.category, OtherStudyCategory.ultrasound);
        expect(original.document.fileName, 'ecografia_original.pdf');
        expect(
          backend.requests.where((path) => path.endsWith('/document')),
          isEmpty,
        );
        final edit = find.byKey(const Key('edit-other-study'));
        await _tapVisible(tester, edit);
        await _tapVisible(tester, find.byKey(const Key('study-type-OTHER')));
        await tester.enterText(
          find.byKey(const Key('edit-study-name')),
          'Borrador',
        );
        await _tapVisible(tester, find.text('Cancelar'));
        expect(backend.studyEditRequests, isEmpty);
        await _tapVisible(tester, edit);
        // Only "Otro" studies carry a name of their own.
        await _tapVisible(tester, find.byKey(const Key('study-type-OTHER')));
        await tester.enterText(
          find.byKey(const Key('edit-study-name')),
          'Control actualizado',
        );
        await _tapVisible(tester, find.byKey(const Key('edit-study-date')));
        await _tapVisible(
          tester,
          find.byKey(const Key('picker-day-2026-10-08')),
        );
        await _tapVisible(tester, find.byKey(const Key('confirm-date')));
        if (!fullList) backend.editFailures = 1;
        await _tapVisible(tester, find.byKey(const Key('save-study-changes')));
        if (!fullList) {
          expect(find.byKey(const Key('edit-study-error')), findsOneWidget);
          expect(find.text('Control actualizado'), findsOneWidget);
          await _tapVisible(
            tester,
            find.byKey(const Key('save-study-changes')),
          );
        }
        expect(backend.studyEditRequests, everyElement(7));
        // The detail shows the saved study, and so does the history after it.
        expect(find.byType(OtherStudyDetailScreen), findsOneWidget);
        expect(find.text('Control actualizado'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        if (tile.evaluate().isEmpty) await tester.scrollUntilVisible(tile, 200);
        await tester.ensureVisible(tile);
        await tester.pumpAndSettle();
        for (final text in ['Control actualizado', '8 de octubre']) {
          expect(
            find.descendant(of: tile, matching: find.text(text)),
            findsOneWidget,
          );
        }
        expect(
          backend.studyUpdates[7]!['document'],
          _study(7, '2026-10-10')['document'],
        );
        await _tapVisible(tester, tile);
        await _openOtherDocument(tester);
        final viewer = tester.widget<BloodAnalysisDocumentScreen>(
          find.byType(BloodAnalysisDocumentScreen),
        );
        expect(viewer.isOtherStudy, isTrue);
        expect(viewer.analysisId, 7);
        expect(viewer.displayName, 'Control actualizado');
        expect(viewer.fileName, 'ecografia_original.pdf');
        expect(
          tester.widget<StudyPdfViewer>(find.byType(StudyPdfViewer)).bytes,
          orderedEquals(backend.pdfs['/api/other-studies/7/document']!),
        );
        await tester.pageBack();
        await tester.pumpAndSettle();
        await _tapVisible(tester, find.byKey(const Key('delete-other-study')));
        expect(find.textContaining('«Control actualizado»'), findsOneWidget);
        await _tapVisible(
          tester,
          find.byKey(const Key('cancel-delete-other-study')),
        );
        expect(backend.studyDeleteRequests, isEmpty);
        if (!fullList) backend.deleteFailures = 1;
        await _tapVisible(tester, find.byKey(const Key('delete-other-study')));
        await _tapVisible(
          tester,
          find.byKey(const Key('confirm-delete-other-study')),
        );
        if (!fullList) {
          expect(find.byType(OtherStudyDetailScreen), findsOneWidget);
          expect(
            find.text('No pudimos eliminar el estudio. Intentá de nuevo.'),
            findsOneWidget,
          );
          await _tapVisible(
            tester,
            find.byKey(const Key('delete-other-study')),
          );
          await _tapVisible(
            tester,
            find.byKey(const Key('confirm-delete-other-study')),
          );
        }
        expect(backend.studyDeleteRequests, everyElement(7));
        expect(find.byType(OtherStudyDetailScreen), findsNothing);
        expect(find.text('Eliminamos el estudio.'), findsOneWidget);
        expect(tile, findsNothing);
        final blood = find.byKey(const Key('history-document-bloodAnalysis-7'));
        if (blood.evaluate().isEmpty) {
          await tester.scrollUntilVisible(blood, 200);
        }
        expect(blood, findsOneWidget);
        if (fullList) {
          await tester.pageBack();
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(
            find.byKey(const Key('medical-history-documents')),
            200,
          );
          expect(tile, findsNothing);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'lists confirmed PDFs by clinical date with readable metadata at scale $scale',
      (tester) async {
        final backend = _Backend();
        await _show(tester, backend, scale: scale);
        expect(
          find.byKey(const Key('history-document-bloodAnalysis-9')),
          findsNothing,
        );
        final all = find.byKey(const Key('history-all-documents'));
        await tester.ensureVisible(all);
        await tester.pumpAndSettle();
        await tester.tap(all);
        await tester.pumpAndSettle();
        const keys = [
          'history-document-otherStudy-7',
          'history-document-bloodAnalysis-7',
          'history-document-otherStudy-8',
          'history-document-bloodAnalysis-9',
        ];
        final positions = [
          for (final key in keys) tester.getTopLeft(find.byKey(Key(key))).dy,
        ];
        expect(positions, orderedEquals([...positions]..sort()));
        expect(find.text('borrador.pdf'), findsNothing);
        expect(find.text('1 nov 2026'), findsNothing);
        final ultrasound = find.byKey(
          const Key('history-document-otherStudy-7'),
        );
        // Typed studies are titled by their type.
        for (final label in ['Ecografía', '10 de octubre']) {
          expect(
            find.descendant(of: ultrasound, matching: find.text(label)),
            findsOneWidget,
          );
        }
        final blood = find.byKey(const Key('history-document-bloodAnalysis-7'));
        expect(
          find.descendant(of: blood, matching: find.text('Análisis de sangre')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: blood,
            matching: find.textContaining('1 de octubre · '),
          ),
          findsOneWidget,
        );
        expect(find.text('Ecografía de control'), findsNothing);
        // Without a type, the study keeps the name it was given.
        expect(
          find.descendant(
            of: find.byKey(const Key('history-document-otherStudy-8')),
            matching: find.text('Estudio anterior'),
          ),
          findsOneWidget,
        );
        for (final key in keys) {
          await tester.ensureVisible(find.byKey(Key(key)));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        expect(find.byType(Scrollable), findsOneWidget);
        expect(
          backend.requests.where((path) => path.endsWith('/document')),
          isEmpty,
        );
      },
    );
  }

  testWidgets(
    'blood study opens its full detail before the original PDF and preserves source identity',
    (tester) async {
      final backend = _Backend();
      await _show(tester, backend);
      for (final source in [
        (
          key: 'history-document-otherStudy-7',
          path: '/api/other-studies/7/document',
          other: true,
          file: 'ecografia_original.pdf',
          marker: 'ULTRASOUND ORIGINAL',
        ),
        (
          key: 'history-document-bloodAnalysis-7',
          path: '/api/analyses/7/document',
          other: false,
          file: 'sangre.pdf',
          marker: 'BLOOD ORIGINAL',
        ),
      ]) {
        final tile = find.byKey(Key(source.key));
        await tester.ensureVisible(tile);
        await tester.tap(tile);
        if (source.other) {
          await tester.pumpAndSettle();
          expect(find.byType(OtherStudyDetailScreen), findsOneWidget);
          expect(
            backend.requests.where((path) => path == source.path),
            isEmpty,
          );
          await _tapVisible(
            tester,
            find.byKey(const Key('open-other-study-document')),
            settle: false,
          );
        } else {
          await tester.pumpAndSettle();
          expect(find.byType(BloodAnalysisDetailScreen), findsOneWidget);
          expect(find.text('Análisis'), findsOneWidget);
          expect(backend.requests.last, '/api/analyses/7');
          expect(
            backend.requests.where((path) => path == source.path),
            isEmpty,
          );
          for (final label in [
            'Resultado sin asociación',
            'Resultado con rango ambiguo',
            'Resultado con límite',
          ]) {
            await tester.scrollUntilVisible(find.text(label), 200);
            expect(find.text(label), findsOneWidget);
          }
          expect(find.text('< 5 mg/dL'), findsOneWidget);
          final original = find.byKey(const Key('open-analysis-document'));
          await tester.scrollUntilVisible(original, -200);
          await tester.ensureVisible(original);
          await tester.tap(original);
        }
        await _waitFor(tester, find.text('Página 1 de 1'));
        final screen = tester.widget<BloodAnalysisDocumentScreen>(
          find.byType(BloodAnalysisDocumentScreen),
        );
        expect(screen.analysisId, 7);
        expect(screen.isOtherStudy, source.other);
        // Deleting belongs to the study's detail, not to its PDF.
        expect(screen.allowDeletion, isFalse);
        expect(find.byKey(const Key('delete-other-study')), findsNothing);
        expect(find.byKey(const Key('delete-analysis')), findsNothing);
        expect(find.byKey(const Key('edit-confirmed-analysis')), findsNothing);
        expect(screen.fileName, source.file);
        expect(backend.requests.last, source.path);
        final viewer = tester.widget<StudyPdfViewer>(
          find.byType(StudyPdfViewer),
        );
        expect(viewer.bytes, orderedEquals(backend.pdfs[source.path]!));
        final document = tester
            .widget<PdfViewer>(find.byType(PdfViewer))
            .documentRef
            .resolveListenable()
            .document;
        expect(document, isNotNull);
        final text = await tester.runAsync(
          () => document!.pages.single.loadText(),
        );
        expect(text?.fullText, contains(source.marker));

        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(
          find.byType(
            source.other ? OtherStudyDetailScreen : BloodAnalysisDetailScreen,
          ),
          findsOneWidget,
        );
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const Key('medical-history-documents')),
          200,
        );
        await tester.ensureVisible(tile);
        expect(find.byType(MedicalHistoryScreen), findsOneWidget);
        expect(tile.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('download failure retries the same original document', (
    tester,
  ) async {
    final backend = _Backend()..failDownload = true;
    await _show(tester, backend);
    final tile = find.byKey(const Key('history-document-otherStudy-7'));
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    await _tapVisible(
      tester,
      find.byKey(const Key('open-other-study-document')),
    );
    expect(
      find.text('No pudimos abrir el documento original.'),
      findsOneWidget,
    );
    backend.failDownload = false;
    await tester.tap(find.text('Reintentar'));
    await _waitFor(tester, find.text('Página 1 de 1'));
    expect(
      backend.requests.where((path) => path == '/api/other-studies/7/document'),
      hasLength(2),
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'empty account explains the absence of PDFs without offering drafts',
    (tester) async {
      final backend = _Backend()..empty = true;
      await _show(tester, backend);
      expect(
        find.text('Todavía no tenés estudios en tu historia médica.'),
        findsOneWidget,
      );
      expect(find.text('borrador.pdf'), findsNothing);
      expect(
        backend.requests.where((path) => path.endsWith('/document')),
        isEmpty,
      );
    },
  );
}

class _Backend {
  late final api = CiclaApiClient(
    config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
    httpClient: MockClient(_respond),
  )..setAccessToken('document-session');
  final requests = <String>[];
  final pdfs = {
    '/api/analyses/7/document': _pdf('BLOOD ORIGINAL'),
    '/api/other-studies/7/document': _pdf('ULTRASOUND ORIGINAL'),
  };
  bool completeHistory = false;
  bool empty = false;
  bool failDownload = false;
  int contraceptiveWrites = 0;
  String contraceptiveName = 'Marca de prueba';
  final studyUpdates = <int, Map<String, dynamic>>{};
  final deletedStudies = <int>{};
  final studyEditRequests = <int>[];
  final studyDeleteRequests = <int>[];
  final symptomUpdates = <int, String>{};
  final analysisUpdates = <int, Map<String, dynamic>>{};
  int editFailures = 0;
  int deleteFailures = 0;
  Completer<void>? reloadGate;
  int reloadFailures = 0;
  int extraStudyCount = 0;

  List<Map<String, dynamic>> get studies => [
    for (final study in [
      ...completeHistory
          ? [
              _study(7, _flowDate(12)),
              _study(8, _flowDate(22), category: 'PAP_SMEAR'),
            ]
          : empty
          ? <Map<String, dynamic>>[]
          : [_study(8, '2026-09-15', category: null), _study(7, '2026-10-10')],
      for (var id = 20; id < 20 + extraStudyCount; id++)
        _study(id, '2026-01-01'),
    ])
      if (!deletedStudies.contains(study['id']))
        studyUpdates[study['id']] ?? study,
  ];

  Map<String, dynamic> get currentContraceptive => {
    'id': 1 + contraceptiveWrites,
    'patientId': 1,
    'methodCode': 'PILL',
    'methodDisplayName': 'Pastillas',
    'methodName': contraceptiveName,
    'methodActive': true,
    'selectedAt': DateTime(
      _flowMonth.year,
      _flowMonth.month - 1,
      1,
    ).toUtc().toIso8601String(),
    'endedAt': null,
    'current': true,
  };

  Future<http.Response> _respond(http.Request request) async {
    expectSync(request.headers['Authorization'], 'Bearer document-session');
    final path = request.url.path;
    requests.add(path);
    // Swapping a symptom of the day is a delete plus a create.
    if (request.method == 'DELETE' && path == '/api/symptoms/2') {
      expectSync(completeHistory, isTrue);
      return http.Response('', 204);
    }
    if (request.method == 'POST' && path == '/api/symptoms') {
      expectSync(completeHistory, isTrue);
      expectSync(jsonDecode(request.body), {
        'date': _flowDate(18),
        'symptom': 'Náuseas',
      });
      symptomUpdates[2] = 'Náuseas';
      return http.Response(
        jsonEncode({
          'id': 2,
          'patientId': 1,
          'date': _flowDate(18),
          'symptom': 'Náuseas',
        }),
        201,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }
    if (request.method == 'PATCH' && path == '/api/symptoms/2') {
      expectSync(completeHistory, isTrue);
      expectSync(jsonDecode(request.body), {'symptom': 'Náuseas'});
      symptomUpdates[2] = 'Náuseas';
      return http.Response(
        jsonEncode({
          'id': 2,
          'patientId': 1,
          'date': _flowDate(18),
          'symptom': 'Náuseas',
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }
    if (request.method == 'PATCH' && path == '/api/analyses/9') {
      expectSync(completeHistory, isTrue);
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expectSync(body['analysisDate'], _flowDate(1));
      final correction =
          (body['results'] as List).single as Map<String, dynamic>;
      expectSync(correction['id'], 904);
      expectSync(correction['value'], '13');
      final original = _flowAnalysis(9);
      final originalResult =
          (original['results'] as List).single as Map<String, dynamic>;
      final updated = {
        ...original,
        'results': [
          {...originalResult, 'value': correction['value']},
        ],
      };
      analysisUpdates[9] = updated;
      return http.Response(
        jsonEncode(updated),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }
    if (request.method == 'PATCH' || request.method == 'DELETE') {
      expectSync(path, matches(r'^/api/other-studies/\d+$'));
      final id = int.parse(path.split('/').last);
      if (request.method == 'DELETE') {
        studyDeleteRequests.add(id);
        if (deleteFailures > 0) {
          deleteFailures--;
          return http.Response('', 500);
        }
        deletedStudies.add(id);
        return http.Response('', 204);
      }
      studyEditRequests.add(id);
      if (editFailures > 0) {
        editFailures--;
        return http.Response('', 500);
      }
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expectSync(body.keys, unorderedEquals(['name', 'studyDate', 'category']));
      final updated = {
        ...studies.singleWhere((study) => study['id'] == id),
        ...body,
      };
      studyUpdates[id] = updated;
      return http.Response(
        jsonEncode(updated),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }
    if (request.method == 'PUT') {
      expectSync(completeHistory, isTrue);
      expectSync(path, '/api/contraception/current');
      expectSync(jsonDecode(request.body), {
        'methodCode': 'PILL',
        'methodName': 'Marca actualizada',
      });
      contraceptiveWrites++;
      contraceptiveName = 'Marca actualizada';
      return http.Response(jsonEncode(currentContraceptive), 200);
    }
    expectSync(request.method, 'GET');
    if (path == '/api/analyses' &&
        request.url.queryParameters['status'] == 'PENDING_REVIEW') {
      return http.Response('[]', 200);
    }
    if (path == '/api/medical-history') {
      await reloadGate?.future;
      if (reloadFailures > 0) {
        reloadFailures--;
        return http.Response('', 500);
      }
      final periods = completeHistory
          ? <Map<String, dynamic>>[
              for (final (index, day) in [2, 8, 14, 20].indexed)
                {
                  'id': index + 1,
                  'patientId': 1,
                  'startDate': _flowDate(day),
                  'durationDays': 5,
                },
            ]
          : <Map<String, dynamic>>[];
      final symptoms = completeHistory
          ? <Map<String, dynamic>>[
              for (final (index, day) in [14, 18, 19].indexed)
                {
                  'id': index + 1,
                  'patientId': 1,
                  'date': _flowDate(day),
                  'symptom':
                      symptomUpdates[index + 1] ??
                      (day == 19
                          ? 'Síntoma fuera de menstruación'
                          : 'Cansancio'),
                },
              {
                'id': 4,
                'patientId': 1,
                'date': _flowDate(13),
                'symptom': 'Síntoma anterior a la menstruación',
              },
              {
                'id': 5,
                'patientId': 2,
                'date': _flowDate(14),
                'symptom': 'Síntoma de otra paciente',
              },
            ]
          : <Map<String, dynamic>>[];
      final analyses = completeHistory
          ? <Map<String, dynamic>>[
              for (final id in [9, 7, 8, 10])
                analysisUpdates[id] ?? _flowAnalysis(id),
            ]
          : <Map<String, dynamic>>[
              if (!empty) ...[
                _analysis(9, '2026-01-05', 'enero.pdf'),
                _analysis(7, '2026-10-01', 'sangre.pdf'),
              ],
              _analysis(8, null, 'borrador.pdf', confirmed: false),
            ];
      return http.Response(
        jsonEncode(
          medicalHistoryJson(
            currentContraceptive: completeHistory ? currentContraceptive : null,
            periods: periods,
            symptoms: symptoms,
            analyses: analyses,
            otherStudies: studies,
            requestUri: request.url,
          ),
        ),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }
    if (path == '/api/contraception/current' && !completeHistory) {
      return http.Response('', 204);
    }
    if (path.endsWith('/document')) {
      if (path.startsWith('/api/other-studies/') &&
          deletedStudies.contains(int.parse(path.split('/')[3]))) {
        return http.Response('', 404);
      }
      if (failDownload) return http.Response('', 500);
      return http.Response.bytes(
        pdfs[path]!,
        200,
        headers: {'content-type': 'application/pdf'},
      );
    }
    final Object body = switch (path) {
      '/api/contraception/current' => currentContraceptive,
      '/api/contraception/methods' => [
        {'code': 'PILL', 'displayName': 'Pastillas'},
        {'code': 'NONE', 'displayName': 'Sin método anticonceptivo'},
      ],
      '/api/analyses/7' =>
        completeHistory
            ? _flowAnalysis(7)
            : _analysis(7, '2026-10-01', 'sangre.pdf'),
      '/api/analyses/9' => analysisUpdates[9] ?? _flowAnalysis(9),
      '/api/biomarkers/HGB/evolution' => _flowEvolution(analysisUpdates),
      '/api/periods' =>
        completeHistory
            ? [
                for (final (index, day) in [2, 8, 14, 20].indexed)
                  {
                    'id': index + 1,
                    'patientId': 1,
                    'startDate': _flowDate(day),
                    'durationDays': 5,
                  },
              ]
            : [],
      '/api/symptoms' =>
        completeHistory
            ? [
                for (final (index, day) in [14, 18, 19].indexed)
                  {
                    'id': index + 1,
                    'patientId': 1,
                    'date': _flowDate(day),
                    'symptom':
                        symptomUpdates[index + 1] ??
                        (day == 19
                            ? 'Síntoma fuera de menstruación'
                            : 'Cansancio'),
                  },
                {
                  'id': 4,
                  'patientId': 1,
                  'date': _flowDate(13),
                  'symptom': 'Síntoma anterior a la menstruación',
                },
                {
                  'id': 5,
                  'patientId': 2,
                  'date': _flowDate(14),
                  'symptom': 'Síntoma de otra paciente',
                },
              ]
            : [],
      '/api/analyses' =>
        completeHistory
            ? [
                for (final id in [9, 7, 8, 10])
                  analysisUpdates[id] ?? _flowAnalysis(id),
              ]
            : [
                if (!empty) ...[
                  _analysis(9, '2026-01-05', 'enero.pdf'),
                  _analysis(7, '2026-10-01', 'sangre.pdf'),
                ],
                _analysis(8, null, 'borrador.pdf', confirmed: false),
              ],
      '/api/other-studies' => studies,
      _ => throw StateError('Unexpected request: $path'),
    };
    return http.Response(
      jsonEncode(body),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }
}

// Exercises real list shrinkage while waiting for a source after a saved edit.
void registerMedicalHistoryRefreshPositionTests() {
  for (final fullList in [false, true]) {
    testWidgets(
      'history refresh preserves filters and scroll in ${fullList ? 'all documents after retry' : 'the summary'}',
      (tester) async {
        final backend = _Backend()..extraStudyCount = fullList ? 10 : 0;
        await _show(tester, backend);
        await tester.scrollUntilVisible(
          find.byType(MedicalHistoryFilterButton),
          -200,
        );
        tester
            .widget<MedicalHistoryFilterButton>(
              find.byType(MedicalHistoryFilterButton),
            )
            .onApply(
              MedicalHistoryFilters(
                dateRange: MedicalHistoryDateRange(
                  from: DateTime(2026, 1, 1),
                  to: DateTime(2026, 12, 31),
                ),
              ),
            );
        await tester.pumpAndSettle();
        final applied = tester
            .widget<Text>(find.byKey(const Key('history-active-filters')))
            .data;
        if (fullList) {
          await _tapVisible(
            tester,
            find.byKey(const Key('history-all-documents')),
          );
        }
        final studyId = fullList ? 25 : 7;
        final tile = find.byKey(Key('history-document-otherStudy-$studyId'));
        if (tile.evaluate().isEmpty) await tester.scrollUntilVisible(tile, 200);
        await Scrollable.ensureVisible(tester.element(tile), alignment: 0.5);
        await tester.pumpAndSettle();
        final position = Scrollable.of(tester.element(tile)).position;
        final before = position.pixels;
        expect(before, greaterThan(0));
        await tester.tap(tile);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('edit-other-study')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('study-type-OTHER')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('edit-study-name')),
          'Control de octubre',
        );
        await tester.ensureVisible(find.byKey(const Key('save-study-changes')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('save-study-changes')));
        await tester.pumpAndSettle();
        expect(backend.studyEditRequests, [studyId]);
        expect(find.byType(OtherStudyEditScreen), findsNothing);
        // Returning from the detail reloads the history behind it.
        final gate = Completer<void>();
        backend.reloadGate = gate;
        if (fullList) backend.reloadFailures = 1;
        await tester.pageBack();
        for (
          var frame = 0;
          frame < 20 &&
              find.byType(OtherStudyDetailScreen).evaluate().isNotEmpty;
          frame++
        ) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.byType(OtherStudyDetailScreen), findsNothing);
        expect(
          find.byKey(Key('history-document-otherStudy-$studyId')),
          findsNothing,
        );
        gate.complete();
        await tester.pumpAndSettle();
        if (fullList) {
          expect(
            find.text('No pudimos cargar tu historia médica.'),
            findsOneWidget,
          );
          await _tapVisible(tester, find.text('Reintentar'));
        }
        expect(position.pixels, closeTo(before, 0.1));
        expect(find.text('Control de octubre').hitTestable(), findsOneWidget);
        await tester.scrollUntilVisible(
          find.byKey(const Key('history-active-filters')),
          -200,
        );
        expect(
          tester
              .widget<Text>(find.byKey(const Key('history-active-filters')))
              .data,
          applied,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}

Map<String, dynamic> _analysis(
  int id,
  String? date,
  String file, {
  bool confirmed = true,
}) => {
  'id': id,
  'status': confirmed ? 'CONFIRMED' : 'PENDING_REVIEW',
  'extractionStatus': 'COMPLETED',
  'analysisDate': date,
  'document': {
    'id': id,
    'fileName': file,
    'contentType': 'application/pdf',
    'sizeBytes': 1024,
  },
  'results': id == 7
      ? [
          {
            'id': 701,
            'originalName': 'Resultado sin asociación',
            'value': 'Negativo',
            'valueType': 'QUALITATIVE',
            'classification': 'UNCLASSIFIED',
            'classificationReason': 'NON_NUMERIC_VALUE',
          },
          {
            'id': 702,
            'originalName': 'Resultado con rango ambiguo',
            'value': '32',
            'valueType': 'NUMERIC',
            'unit': 'ng/mL',
            'referenceRange': {
              'originalText': 'Rango según condición informada en el PDF',
            },
            'classification': 'UNCLASSIFIED',
            'classificationReason': 'AMBIGUOUS_REFERENCE_RANGE',
            'association': {
              'status': 'AMBIGUOUS',
              'reason': 'MULTIPLE_MATCHES',
              'biomarkerCode': null,
            },
          },
          {
            'id': 703,
            'originalName': 'Resultado con límite',
            'value': '< 5',
            'valueType': 'NUMERIC_BOUND',
            'unit': 'mg/dL',
            'classification': 'UNCLASSIFIED',
            'classificationReason': 'BOUNDED_VALUE',
          },
        ]
      : [],
};

Map<String, dynamic> _study(
  int id,
  String date, {
  String? category = 'ULTRASOUND',
}) => {
  'id': id,
  'name': id == 7 ? 'Ecografía de control' : 'Estudio anterior',
  'studyDate': date,
  'category': category,
  'createdAt': '2026-11-01T12:00:00Z',
  'document': {
    'id': id,
    'fileName': 'ecografia_original.pdf',
    'contentType': 'application/pdf',
    'sizeBytes': 2048,
  },
};

Uint8List _pdf(String marker) {
  final stream = 'BT /F1 12 Tf 30 350 Td ($marker) Tj ET';
  final objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 400] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
    '<< /Length ${stream.length} >>\nstream\n$stream\nendstream',
  ];
  final pdf = StringBuffer('%PDF-1.4\n');
  final offsets = [0];
  for (var index = 0; index < objects.length; index++) {
    offsets.add(pdf.length);
    pdf.write('${index + 1} 0 obj\n${objects[index]}\nendobj\n');
  }
  final xref = pdf.length;
  pdf.write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n');
  for (final offset in offsets.skip(1)) {
    pdf.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
  }
  pdf.write(
    'trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n',
  );
  return Uint8List.fromList(ascii.encode(pdf.toString()));
}

final _flowMonth = DateTime(DateTime.now().year, DateTime.now().month);
String _flowDate(int day) =>
    dateKey(DateTime(_flowMonth.year, _flowMonth.month, day));

Map<String, dynamic> _flowAnalysis(int id) {
  final day = {9: 1, 7: 10, 8: 11, 10: 20}[id]!;
  final source = _analysis(
    id,
    id == 8 ? null : _flowDate(day),
    id == 7
        ? 'sangre.pdf'
        : id == 8
        ? 'borrador.pdf'
        : 'sangre-$id.pdf',
    confirmed: id != 8,
  );
  (source['results'] as List).add({
    'id': id * 100 + 4,
    'originalName': 'Hemoglobina',
    'value': '12',
    'valueType': 'NUMERIC',
    'unit': 'g/dL',
    'referenceRange': {
      'minimum': id == 9 ? '11' : '10',
      'maximum': '16',
      'originalText': id == 9 ? '11 - 16 g/dL' : '10 - 16 g/dL',
    },
    'classification': 'WITHIN_RANGE',
    'classificationReason': 'VALUE_WITHIN_RANGE',
    'association': {
      'status': 'MATCHED',
      'reason': 'EXACT_MATCH',
      'biomarkerCode': 'HGB',
    },
  });
  return source;
}

Map<String, dynamic> _flowEvolution(Map<int, Map<String, dynamic>> updates) {
  Map<String, dynamic> analysis(int id) => updates[id] ?? _flowAnalysis(id);
  return {
    'biomarker': {'code': 'HGB', 'displayName': 'Hemoglobina'},
    'measurements': [
      for (final id in [9, 7, 8, 10])
        {
          ...((analysis(id)['results'] as List).last as Map<String, dynamic>),
          'resultId': id * 100 + 4,
          'analysisId': id,
          'analysisDate': id == 8
              ? _flowDate(11)
              : analysis(id)['analysisDate'],
          'document': {
            'fileName': (analysis(id)['document'] as Map)['fileName'],
          },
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
          for (final id in [9, 7, 8, 10])
            {
              'resultId': id * 100 + 4,
              'analysisDate': id == 8
                  ? _flowDate(11)
                  : analysis(id)['analysisDate'],
              'numericValue': double.parse(
                (analysis(id)['results'] as List).last['value'] as String,
              ),
            },
        ],
      },
    ],
  };
}

// Shared by the widget suite and iOS integration runner; all data is synthetic.
void registerCombinedMedicalHistoryFlowTest() {
  testWidgets(
    'combined medical history flow applies filters, saves actions in all four sections and preserves original PDF sources',
    (tester) async {
      final backend = _Backend()..completeHistory = true;
      Future<void> tap(Finder target, {bool settle = true}) async {
        if (target.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            target,
            -200,
            scrollable: find.byType(Scrollable).first,
          );
        }
        await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
        await tester.pumpAndSettle();
        await tester.tap(target);
        if (settle) await tester.pumpAndSettle();
      }

      Future<void> section(String name, {bool upwards = false}) async {
        await tester.scrollUntilVisible(
          find.byKey(Key('medical-history-$name')),
          upwards ? -250 : 250,
        );
        await tester.pumpAndSettle();
      }

      Future<void> openFilters() async {
        final button = find.byKey(const Key('history-open-filters'));
        await tester.scrollUntilVisible(button, -250);
        await tap(button);
      }

      Future<void> pick(String field, int day) async {
        await tap(find.byKey(Key('history-filter-$field')));
        await tap(find.byKey(Key('picker-day-${_flowDate(day)}')));
        await tap(find.byKey(const Key('confirm-date')));
      }

      void checkMenstruations(List<int> ids) {
        expect(
          tester
              .widgetList<MedicalHistoryMenstruationSummary>(
                find.byType(MedicalHistoryMenstruationSummary),
              )
              .map((summary) => summary.menstruation.period.id),
          ids,
        );
        final summary = tester.widget<MedicalHistoryMenstruationSummary>(
          find.byKey(const Key('medical-history-menstruation-3')),
        );
        expect(
          summary.menstruation.frequencies.map(
            (item) => (item.symptom, item.days),
          ),
          backend.symptomUpdates.isEmpty
              ? [('Cansancio', 2)]
              : [('Cansancio', 1), ('Náuseas', 1)],
        );
        expect(find.text('Síntoma fuera de menstruación'), findsNothing);
      }

      void checkBiomarker(int count) {
        final row = tester.widget<MedicalHistoryBiomarkerRow>(
          find.byKey(const ValueKey('history-biomarker-HGB')),
        );
        expect(row.biomarker.count, count);
      }

      void checkChart(List<int> ids) {
        final chart = tester.widget<BiomarkerEvolutionChart>(
          find.byKey(const Key('evolution-chart-HGB-HGB|g/dL')),
        );
        expect(chart.measurements.map((item) => item.resultId), ids);
        expect(chart.series.points.map((item) => item.resultId), ids);
        expect(
          chart.measurements.first.value,
          backend.analysisUpdates.isEmpty ? '12' : '13',
        );
        expect(
          chart.series.points.first.value,
          backend.analysisUpdates.isEmpty ? 12 : 13,
        );
        expect(
          chart.measurements.first.referenceRange!.originalText,
          '11 - 16 g/dL',
        );
      }

      Future<void> checkPdf(
        String path,
        String marker, {
        required bool other,
      }) async {
        await _waitFor(tester, find.text('Página 1 de 1'));
        // Native PDF loading may finish before the route transition does.
        await tester.pumpAndSettle();
        final screen = tester.widget<BloodAnalysisDocumentScreen>(
          find.byType(BloodAnalysisDocumentScreen),
        );
        expect(screen.analysisId, 7);
        expect(screen.isOtherStudy, other);
        expect(screen.allowDeletion, isFalse);
        expect(backend.requests.last, path);
        expect(
          tester.widget<StudyPdfViewer>(find.byType(StudyPdfViewer)).bytes,
          orderedEquals(backend.pdfs[path]!),
        );
        final document = tester
            .widget<PdfViewer>(find.byType(PdfViewer))
            .documentRef
            .resolveListenable()
            .document;
        expect(document, isNotNull);
        await tester.runAsync(() async {
          expect(
            (await document!.pages.single.loadText())?.fullText,
            contains(marker),
          );
          final rendered = await document.pages.single.render(
            fullWidth: 300,
            fullHeight: 400,
          );
          expect(rendered, isNotNull);
          expect(rendered!.width, 300);
          rendered.dispose();
        });
      }

      await _show(tester, backend);
      expect(find.text('Otros resultados'), findsNothing);
      expect(find.text('borrador.pdf'), findsNothing);
      expect(find.text('Resultado sin asociación'), findsNothing);
      await openFilters();
      await pick('from', 1);
      await pick('to', 14);
      await tap(find.byKey(const Key('history-filter-type-bloodAnalysis')));
      await tap(find.byKey(const Key('history-filter-type-ultrasound')));
      await tap(find.byKey(const Key('history-apply-filters')));
      await section('contraceptive', upwards: true);
      expect(find.text('Pastillas'), findsOneWidget);
      expect(find.text('Marca de prueba'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('history-active-filters')),
        -250,
      );
      await tester.pumpAndSettle();
      final filterSummary = tester
          .widget<Text>(find.byKey(const Key('history-active-filters')))
          .data;
      expect(filterSummary, contains('Análisis de sangre'));
      expect(filterSummary, contains('Ecografía'));
      await tap(find.byKey(const Key('history-edit-contraceptive')));
      final editor = tester.widget<ContraceptiveEditor>(
        find.byType(ContraceptiveEditor),
      );
      expect(editor.current!.methodCode, 'PILL');
      expect(editor.current!.methodName, 'Marca de prueba');
      await tester.enterText(
        find.byKey(const Key('contraceptive-name')),
        'Marca actualizada',
      );
      await tap(find.text('Guardar'));
      expect(backend.contraceptiveWrites, 1);
      expect(find.byType(ContraceptiveEditor), findsNothing);
      await section('contraceptive', upwards: true);
      expect(find.text('Marca actualizada'), findsOneWidget);
      expect(find.text('Marca de prueba'), findsNothing);
      await tester.scrollUntilVisible(
        find.byKey(const Key('history-active-filters')),
        -250,
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const Key('history-active-filters')))
            .data,
        filterSummary,
      );
      await section('menstruations');
      checkMenstruations([3, 2, 1]);
      await tap(find.byKey(const Key('medical-history-menstruation-3')));
      expect(
        tester
            .widget<PeriodDetailScreen>(find.byType(PeriodDetailScreen))
            .period
            .id,
        3,
      );
      expect(find.text('Día a día'), findsOneWidget);
      for (final day in [14, 15, 16, 17, 18]) {
        expect(
          find.byKey(Key('period-detail-day-${_flowDate(day)}')),
          findsOneWidget,
        );
      }
      for (final day in [13, 19]) {
        expect(
          find.byKey(Key('period-detail-day-${_flowDate(day)}')),
          findsNothing,
        );
      }
      for (final (day, symptomId) in [(14, 1), (18, 2)]) {
        expect(
          find.descendant(
            of: find.byKey(Key('period-detail-day-${_flowDate(day)}')),
            matching: find.byKey(Key('period-detail-symptom-$symptomId')),
          ),
          findsOneWidget,
        );
      }
      expect(
        find.descendant(
          of: find.byKey(Key('period-detail-day-${_flowDate(15)}')),
          matching: find.text('No registraste síntomas este día.'),
        ),
        findsOneWidget,
      );
      for (final id in [3, 4, 5]) {
        expect(find.byKey(Key('period-detail-symptom-$id')), findsNothing);
      }
      // The last day remains available even though the history filter ends on 14.
      // An earlier confirmation snackbar may still cover the last card.
      ScaffoldMessenger.of(
        tester.element(find.byKey(Key('period-detail-day-${_flowDate(18)}'))),
      ).removeCurrentSnackBar();
      await tester.pumpAndSettle();
      await tap(find.byKey(Key('add-period-symptom-${_flowDate(18)}')));
      expect(find.byType(SymptomScreen), findsOneWidget);
      await tap(find.byKey(const Key('symptom-option-Cansancio')));
      await tap(find.byKey(const Key('symptom-option-Náuseas')));
      await tap(find.byKey(const Key('save-symptoms')));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(backend.symptomUpdates, {2: 'Náuseas'});
      expect(
        find.descendant(
          of: find.byKey(Key('period-detail-day-${_flowDate(18)}')),
          matching: find.text('Náuseas'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(Key('period-detail-day-${_flowDate(18)}')).hitTestable(),
        findsOneWidget,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await section('menstruations');
      checkMenstruations([3, 2, 1]);
      await section('biomarkers');
      checkBiomarker(2);
      expect(find.text('Otros resultados'), findsNothing);
      await tap(find.byKey(const ValueKey('history-biomarker-HGB')));
      checkChart([904, 704]);
      Finder row(int id) =>
          find.byKey(Key('evolution-measurement-$id'), skipOffstage: false);
      expect(row(904), findsOneWidget);
      expect(row(804), findsNothing);
      expect(row(1004), findsNothing);
      await tap(row(904));
      await tap(find.byKey(const Key('evolution-open-analysis')));
      await tap(find.byKey(const Key('edit-confirmed-analysis')));
      final value = find.byKey(const Key('result-value-904'));
      await tester.scrollUntilVisible(
        value,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(value, '13');
      await tap(find.byKey(const Key('save-analysis-corrections')));
      expect(find.text('13 g/dL'), findsOneWidget);
      expect(backend.analysisUpdates.keys, [9]);
      await tester.pageBack();
      await tester.pumpAndSettle();
      checkChart([904, 704]);
      await tap(row(704));
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('10 - 16 g/dL'),
        ),
        findsOneWidget,
      );
      await tap(find.byKey(const Key('evolution-open-analysis')));
      expect(find.text('Análisis'), findsOneWidget);
      for (final result in [
        'Resultado sin asociación',
        'Resultado con rango ambiguo',
        'Resultado con límite',
      ]) {
        await tester.scrollUntilVisible(find.text(result), 200);
        expect(find.text(result), findsOneWidget);
      }
      await tap(find.byKey(const Key('open-analysis-document')), settle: false);
      await checkPdf(
        '/api/analyses/7/document',
        'BLOOD ORIGINAL',
        other: false,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(row(1004), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await section('documents');
      expect(
        find.byKey(const Key('history-document-otherStudy-8')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('history-document-bloodAnalysis-10')),
        findsNothing,
      );
      expect(find.text('borrador.pdf'), findsNothing);
      await tap(find.byKey(const Key('history-document-bloodAnalysis-7')));
      expect(find.text('Análisis'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await section('documents');
      await tap(find.byKey(const Key('history-document-otherStudy-7')));
      await tap(
        find.byKey(const Key('open-other-study-document')),
        settle: false,
      );
      await checkPdf(
        '/api/other-studies/7/document',
        'ULTRASOUND ORIGINAL',
        other: true,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await section('contraceptive', upwards: true);
      await tester.scrollUntilVisible(
        find.byKey(const Key('history-active-filters')),
        -250,
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const Key('history-active-filters')))
            .data,
        filterSummary,
      );
      await _pullToRefresh(tester);
      expect(find.text('Pastillas'), findsOneWidget);
      await section('menstruations');
      checkMenstruations([3, 2, 1]);
      await section('biomarkers');
      checkBiomarker(2);
      await openFilters();
      await tap(find.byKey(const Key('history-filter-type-bloodAnalysis')));
      await tap(find.byKey(const Key('history-apply-filters')));
      await section('menstruations');
      checkMenstruations([3, 2, 1]);
      await section('biomarkers');
      expect(
        find.text(
          'No hay biomarcadores en los análisis de los filtros elegidos.',
        ),
        findsOneWidget,
      );
      await section('documents');
      expect(
        find.byKey(const Key('history-document-otherStudy-7')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('history-document-bloodAnalysis-7')),
        findsNothing,
      );
      await openFilters();
      await tap(find.byKey(const Key('history-clear-filters')));
      await section('menstruations');
      checkMenstruations([4, 3, 2]);
      await section('biomarkers');
      checkBiomarker(3);
      await section('documents');
      await tap(find.byKey(const Key('history-all-documents')));
      expect(
        find.byKey(const Key('history-document-bloodAnalysis-7')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('history-document-bloodAnalysis-9')),
        findsOneWidget,
      );
      expect(find.text('borrador.pdf'), findsNothing);
      expect(find.text('Otros resultados'), findsNothing);

      await openFilters();
      await pick('from', 1);
      await pick('to', 14);
      await tap(find.byKey(const Key('history-filter-type-ultrasound')));
      await tap(find.byKey(const Key('history-apply-filters')));
      final studyFilters = tester
          .widget<Text>(find.byKey(const Key('history-active-filters')))
          .data;
      await tap(find.byKey(const Key('history-document-otherStudy-7')));
      await tap(find.byKey(const Key('edit-other-study')));
      expect(find.byType(OtherStudyEditScreen), findsOneWidget);
      expect(find.byKey(const Key('edit-study-name')), findsNothing);
      await tap(find.byKey(const Key('save-study-changes')));
      expect(backend.studyEditRequests, [7]);
      await tap(
        find.byKey(const Key('open-other-study-document')),
        settle: false,
      );
      await checkPdf(
        '/api/other-studies/7/document',
        'ULTRASOUND ORIGINAL',
        other: true,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(find.byKey(const Key('delete-other-study')));
      expect(find.textContaining('«Ecografía»'), findsOneWidget);
      await tap(find.byKey(const Key('cancel-delete-other-study')));
      expect(backend.studyDeleteRequests, isEmpty);
      await tap(find.byKey(const Key('delete-other-study')));
      await tap(find.byKey(const Key('confirm-delete-other-study')));
      expect(backend.studyDeleteRequests, [7]);
      expect(find.byType(OtherStudyDetailScreen), findsNothing);
      expect(
        find.text('No hay estudios para los filtros elegidos.'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('history-active-filters')))
            .data,
        studyFilters,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await section('documents');
      expect(
        find.byKey(const Key('history-document-otherStudy-7')),
        findsNothing,
      );
      expect(
        find.text('No hay estudios para los filtros elegidos.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
