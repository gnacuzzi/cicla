import 'dart:async';

import 'package:cicla_mobile/src/analysis/other_study_edit_screen.dart';
import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/calendar/cicla_date_picker.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

OtherStudy study({
  bool legacy = false,
  OtherStudyCategory category = OtherStudyCategory.ultrasound,
}) => OtherStudy(
  id: 12,
  name: 'Original',
  document: const BloodAnalysisDocument(
    id: 99,
    fileName: 'original.pdf',
    contentType: 'application/pdf',
    sizeBytes: 2048,
  ),
  createdAt: DateTime.utc(2026, 10, 23),
  studyDate: legacy ? null : DateTime(2026, 10, 10),
  category: legacy ? null : category,
);

OtherStudy namedStudy() => study(category: OtherStudyCategory.other);

Future<void> _showEditor(
  WidgetTester tester,
  _EditApi api, {
  OtherStudy? original,
  ValueChanged<OtherStudy?>? onResult,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildCiclaTheme(),
      home: Scaffold(
        body: Builder(
          builder: (context) => FilledButton(
            onPressed: () async {
              final updated = await Navigator.of(context).push<OtherStudy>(
                MaterialPageRoute(
                  builder: (_) => OtherStudyEditScreen(
                    apiClient: api,
                    study: original ?? study(),
                  ),
                ),
              );
              onResult?.call(updated);
            },
            child: const Text('Abrir editor'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Abrir editor'));
  await tester.pumpAndSettle();
}

Future<void> save(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('save-study-changes')));
  await tester.tap(find.byKey(const Key('save-study-changes')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'prefills metadata and saves corrections without uploading another PDF',
    (tester) async {
      final api = _EditApi();
      OtherStudy? result;
      await _showEditor(tester, api, onResult: (value) => result = value);
      // Typed studies are named after their type, so there is no name field.
      expect(find.byKey(const Key('edit-study-name')), findsNothing);
      expect(find.text('10 de octubre de 2026'), findsOneWidget);
      await tester.tap(find.byKey(const Key('edit-study-date')));
      await tester.pumpAndSettle();
      final picker = tester.widget<CiclaDatePicker>(
        find.byType(CiclaDatePicker),
      );
      expect(picker.lastDate, DateUtils.dateOnly(DateTime.now()));
      await tester.tap(find.byKey(const Key('picker-day-2026-10-08')));
      await tester.tap(find.byKey(const Key('confirm-date')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('study-type-MAMMOGRAPHY')));
      await tester.pumpAndSettle();
      await save(tester);
      expect(api.calls, 1);
      expect(result!.name, 'Original');
      expect(result!.studyDate, DateTime(2026, 10, 8));
      expect(result!.category, OtherStudyCategory.mammography);
      expect(result!.document.fileName, 'original.pdf');
    },
  );

  testWidgets('choosing Otro asks what the study is', (tester) async {
    final api = _EditApi();
    OtherStudy? result;
    await _showEditor(tester, api, onResult: (value) => result = value);
    await tester.tap(find.byKey(const Key('study-type-OTHER')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('edit-study-name')))
          .controller!
          .text,
      isEmpty,
    );
    await save(tester);
    expect(find.text('Ingresá un nombre para el estudio.'), findsOneWidget);
    expect(api.calls, 0);
    await tester.enterText(
      find.byKey(const Key('edit-study-name')),
      '  Densitometría  ',
    );
    await save(tester);
    expect(api.calls, 1);
    expect(result!.name, 'Densitometría');
    expect(result!.category, OtherStudyCategory.other);
  });

  testWidgets('an Otro study keeps its name editable', (tester) async {
    final api = _EditApi();
    OtherStudy? result;
    await _showEditor(
      tester,
      api,
      original: namedStudy(),
      onResult: (value) => result = value,
    );
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('edit-study-name')))
          .controller!
          .text,
      'Original',
    );
    await tester.enterText(
      find.byKey(const Key('edit-study-name')),
      'Control de octubre',
    );
    await save(tester);
    expect(result!.name, 'Control de octubre');
  });

  testWidgets('duplicate name stays on the form and can be corrected', (
    tester,
  ) async {
    final api = _EditApi()..duplicateNames = 1;
    await _showEditor(tester, api, original: namedStudy());
    await tester.enterText(find.byKey(const Key('edit-study-name')), 'Mamo');
    await save(tester);
    expect(
      find.text('Ya tenés un estudio con ese nombre. Elegí otro nombre.'),
      findsOneWidget,
    );
    expect(find.textContaining('Revisá tu conexión'), findsNothing);
    expect(find.text('Editar estudio'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('edit-study-name')),
      'Mamo de control',
    );
    await save(tester);
    expect(api.calls, 2);
    expect(api.lastName, 'Mamo de control');
    expect(find.text('Abrir editor'), findsOneWidget);
  });

  testWidgets('shows backend validation next to the matching field', (
    tester,
  ) async {
    final api = _EditApi()..validationFailures = 1;
    await _showEditor(tester, api, original: namedStudy());
    await save(tester);

    expect(find.text('Revisá los datos del estudio.'), findsOneWidget);
    expect(
      find.text('El nombre fue rechazado por el backend.'),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const Key('edit-study-name')),
      'Nombre corregido',
    );
    await save(tester);
    expect(api.calls, 2);
    expect(find.text('Abrir editor'), findsOneWidget);
  });

  testWidgets('cancel leaves the study untouched', (tester) async {
    final api = _EditApi();
    await _showEditor(tester, api, original: namedStudy());
    await tester.enterText(
      find.byKey(const Key('edit-study-name')),
      'Sin guardar',
    );
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(api.calls, 0);
    expect(find.text('Abrir editor'), findsOneWidget);
  });

  testWidgets(
    'legacy records require completing date and category and validate name',
    (tester) async {
      final api = _EditApi();
      await _showEditor(tester, api, original: study(legacy: true));
      await tester.enterText(find.byKey(const Key('edit-study-name')), '   ');
      await save(tester);
      expect(find.text('Ingresá un nombre para el estudio.'), findsOneWidget);
      expect(find.text('Elegí la fecha del estudio.'), findsOneWidget);
      expect(find.text('Elegí el tipo de estudio.'), findsOneWidget);
      expect(api.calls, 0);
      await tester.enterText(
        find.byKey(const Key('edit-study-name')),
        'x' * 256,
      );
      await save(tester);
      expect(
        find.text('El nombre no puede superar los 255 caracteres.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('edit-study-name')),
        'Estudio anterior',
      );
      await tester.tap(find.byKey(const Key('edit-study-date')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-date')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('study-type-ULTRASOUND')),
      );
      await tester.tap(find.byKey(const Key('study-type-ULTRASOUND')));
      await tester.pumpAndSettle();
      await save(tester);
      expect(api.calls, 1);
    },
  );

  testWidgets('connection failure keeps the edited draft and permits retry', (
    tester,
  ) async {
    final api = _EditApi()..failures = 1;
    await _showEditor(tester, api, original: namedStudy());
    await tester.enterText(
      find.byKey(const Key('edit-study-name')),
      'Mi control',
    );
    await save(tester);
    expect(find.byKey(const Key('edit-study-error')), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('edit-study-name')))
          .controller!
          .text,
      'Mi control',
    );
    await save(tester);
    expect(api.calls, 2);
    expect(api.lastName, 'Mi control');
    expect(find.text('Abrir editor'), findsOneWidget);
  });

  testWidgets(
    'missing study has a clear return action instead of saving again',
    (tester) async {
      final api = _EditApi()..notFound = true;
      await _showEditor(tester, api);
      await save(tester);
      expect(find.textContaining('No se encontró el estudio.'), findsOneWidget);
      expect(find.byKey(const Key('save-study-changes')), findsNothing);
      await tester.tap(find.text('Volver a estudios'));
      await tester.pumpAndSettle();
      expect(find.text('Abrir editor'), findsOneWidget);
    },
  );

  testWidgets(
    'saving blocks duplicate submissions and leaving until completion',
    (tester) async {
      final api = _EditApi()..pending = Completer<OtherStudy>();
      await _showEditor(tester, api, original: namedStudy());
      await tester.tap(find.byKey(const Key('save-study-changes')));
      await tester.pump();
      expect(api.calls, 1);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('save-study-changes')))
            .onPressed,
        isNull,
      );
      expect(find.text('Guardando…'), findsOneWidget);
      expect(
        tester.widget<PopScope>(find.byType(PopScope).last).canPop,
        isFalse,
      );
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('edit-study-name')))
            .enabled,
        isFalse,
      );
      api.pending!.complete(study());
      await tester.pumpAndSettle();
      expect(find.text('Abrir editor'), findsOneWidget);
    },
  );
}

class _EditApi extends CiclaApiClient {
  _EditApi()
    : super(config: const AppConfig(apiBaseUrl: 'http://localhost:8080'));
  int calls = 0;
  int failures = 0;
  int duplicateNames = 0;
  int validationFailures = 0;
  bool notFound = false;
  String? lastName;
  Completer<OtherStudy>? pending;

  @override
  Future<OtherStudy> updateOtherStudy({
    required int studyId,
    required String name,
    required DateTime studyDate,
    required OtherStudyCategory category,
  }) async {
    calls++;
    lastName = name;
    if (pending != null) return pending!.future;
    if (notFound) throw const OtherStudyNotFoundException();
    if (duplicateNames > 0) {
      duplicateNames--;
      throw const DuplicateStudyNameException();
    }
    if (validationFailures > 0) {
      validationFailures--;
      throw const OtherStudyValidationException(
        'Revisá los datos del estudio.',
        code: 'VALIDATION_ERROR',
        fieldErrors: {'name': 'El nombre fue rechazado por el backend.'},
      );
    }
    if (failures > 0) {
      failures--;
      throw const CiclaApiException('Offline');
    }
    final original = study();
    return OtherStudy(
      id: studyId,
      name: name,
      document: original.document,
      createdAt: original.createdAt,
      studyDate: studyDate,
      category: category,
    );
  }
}
