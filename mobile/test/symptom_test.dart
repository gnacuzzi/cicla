import 'dart:async';
import 'dart:convert';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/symptoms/symptom_screen.dart';
import 'package:cicla_mobile/src/symptoms/symptom_options.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const config = AppConfig(apiBaseUrl: 'http://localhost:8080');

Future<void> showSymptoms(WidgetTester tester, CiclaApiClient api) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildCiclaTheme(),
      home: SymptomScreen(apiClient: api, date: DateTime(2026, 9, 28)),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> selectSymptom(WidgetTester tester, String symptom) async {
  await tester.ensureVisible(find.byKey(const Key('symptom-selection')));
  await tester.tap(find.byKey(const Key('symptom-selection')));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    find.text(symptom).hitTestable(),
    120,
    scrollable: find.byType(Scrollable).last,
  );
  await tester.tap(find.text(symptom).hitTestable());
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'same-day symptoms cannot be repeated through selection or custom text',
    (tester) async {
      final api = _SymptomApi()
        ..records = [
          const SymptomRegistration(
            id: 12,
            patientId: 1,
            date: '2026-09-28',
            symptom: 'Dolor de cabeza',
          ),
        ];
      await showSymptoms(tester, api);
      await selectSymptom(tester, 'Dolor de cabeza');
      await tester.ensureVisible(find.text('Guardar síntoma'));
      await tester.tap(find.text('Guardar síntoma'));
      await tester.pumpAndSettle();
      expect(
        find.text('Ya registraste este síntoma para ese día.'),
        findsOneWidget,
      );
      expect(api.saves, 0);
      await selectSymptom(tester, 'Otro');
      await tester.enterText(
        find.byKey(const Key('symptom-input')),
        ' DOLOR   de cabeza ',
      );
      await tester.ensureVisible(find.text('Guardar síntoma'));
      await tester.tap(find.text('Guardar síntoma'));
      await tester.pumpAndSettle();
      expect(
        find.text('Ya registraste este síntoma para ese día.'),
        findsOneWidget,
      );
      expect(api.saves, 0);
      expect(api.records.length, 1);
    },
  );

  test('ranks saved symptoms by frequency, combines spelling case and keeps Other last', () {
    final history = [
      const SymptomRegistration(
        id: 1,
        patientId: 1,
        date: '2026-01-02',
        symptom: 'Cansancio',
      ),
      const SymptomRegistration(
        id: 2,
        patientId: 1,
        date: '2026-02-03',
        symptom: ' cansancio ',
      ),
      const SymptomRegistration(
        id: 3,
        patientId: 1,
        date: '2026-03-04',
        symptom: 'Migraña',
      ),
    ];
    final options = orderedSymptomOptions(history);
    expect(options.take(2), ['Cansancio', 'Migraña']);
    expect(
      options.where((option) => option.toLowerCase() == 'cansancio').length,
      1,
    );
    expect(options.last, 'Otro');
    expect(orderedSymptomOptions([]), [...predefinedSymptoms, 'Otro']);
  });

  test('API can retrieve the complete saved history for usage order', () async {
    final api = CiclaApiClient(
      config: config,
      httpClient: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/symptoms');
        expect(request.url.queryParameters, isEmpty);
        return http.Response('[]', 200);
      }),
    );
    expect(await api.getSymptoms(), isEmpty);
  });

  testWidgets(
    'uses all dates for ranking, updates after save and keeps order on reopening',
    (tester) async {
      final api = _SymptomApi()
        ..records = [
          const SymptomRegistration(
            id: 10,
            patientId: 1,
            date: '2026-01-02',
            symptom: 'Cansancio',
          ),
          const SymptomRegistration(
            id: 11,
            patientId: 1,
            date: '2026-02-03',
            symptom: 'Cansancio',
          ),
          const SymptomRegistration(
            id: 12,
            patientId: 1,
            date: '2026-09-28',
            symptom: 'Dolor de cabeza',
          ),
        ];
      List<String?> choices() => tester
          .widget<DropdownButton<String>>(
            find.descendant(
              of: find.byKey(const Key('symptom-selection')),
              matching: find.byWidgetPredicate(
                (widget) => widget is DropdownButton<String>,
              ),
            ),
          )
          .items!
          .map((item) => item.value)
          .toList();
      await showSymptoms(tester, api);
      expect(choices().first, 'Cansancio');
      expect(find.byKey(const Key('symptom-10')), findsNothing);
      expect(find.byKey(const Key('symptom-12')), findsOneWidget);
      await tester.tap(find.byKey(const Key('symptom-date')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('picker-day-2026-09-29')));
      await tester.tap(find.text('Aceptar'));
      await tester.pumpAndSettle();
      await selectSymptom(tester, 'Dolor de cabeza');
      await tester.tap(find.text('Guardar síntoma'));
      await tester.pumpAndSettle();
      expect(choices().take(2), ['Dolor de cabeza', 'Cansancio']);
      await tester.pumpWidget(const SizedBox());
      await showSymptoms(tester, api);
      expect(choices().take(2), ['Dolor de cabeza', 'Cansancio']);
    },
  );

  testWidgets(
    'requires a choice and saves the selected option without typing',
    (tester) async {
      final api = _SymptomApi();
      await showSymptoms(tester, api);
      await tester.tap(find.text('Guardar síntoma'));
      await tester.pumpAndSettle();
      expect(
        find.text('Elegí el síntoma que querés registrar.'),
        findsOneWidget,
      );
      expect(api.saves, 0);
      await selectSymptom(tester, 'Dolor de cabeza');
      await selectSymptom(tester, 'Cansancio');
      expect(find.byKey(const Key('symptom-input')), findsNothing);
      await tester.ensureVisible(find.text('Guardar síntoma'));
      await tester.tap(find.text('Guardar síntoma'));
      await tester.pumpAndSettle();
      expect(api.records.single.symptom, 'Cansancio');
      expect(api.savedDate, DateTime(2026, 9, 28));
      expect(api.saves, 1);
      expect(find.text('Elegí un síntoma'), findsOneWidget);
    },
  );

  testWidgets(
    'preserves the predefined choice after failure and disables changes while saving',
    (tester) async {
      final api = _SymptomApi()..saveFails = true;
      await showSymptoms(tester, api);
      await selectSymptom(tester, 'Dolor abdominal');
      await tester.tap(find.text('Guardar síntoma'));
      await tester.pumpAndSettle();
      expect(find.text('Dolor abdominal'), findsOneWidget);
      api.saveFails = false;
      api.pending = Completer<void>();
      await tester.tap(find.text('Guardar síntoma'));
      await tester.pump();
      expect(
        tester
            .widget<DropdownButtonFormField<String>>(
              find.byKey(const Key('symptom-selection')),
            )
            .onChanged,
        isNull,
      );
      api.pending!.complete();
      await tester.pumpAndSettle();
      expect(api.records.single.symptom, 'Dolor abdominal');
      expect(api.saves, 2);
    },
  );

  test('API sends exact date and trimmed text and loads date-filtered history', () async {
    final api = CiclaApiClient(
      config: config,
      httpClient: MockClient((request) async {
        expect(request.url.path, '/api/symptoms');
        if (request.method == 'POST') {
          expect(jsonDecode(request.body), {
            'date': '2024-02-29',
            'symptom': 'Cansancio',
          });
          return http.Response(
            '{"id":1,"patientId":1,"date":"2024-02-29","symptom":"Cansancio"}',
            201,
          );
        }
        expect(request.url.queryParameters, {'date': '2024-02-29'});
        return http.Response(
          '[{"id":1,"patientId":1,"date":"2024-02-29","symptom":"Cansancio"}]',
          200,
        );
      }),
    );
    final saved = await api.createSymptom(DateTime(2024, 2, 29), ' Cansancio ');
    expect(saved.date, '2024-02-29');
    expect(
      (await api.getSymptoms(DateTime(2024, 2, 29))).single.symptom,
      'Cansancio',
    );
  });

  test('API surfaces unsuccessful reads and writes', () async {
    final api = CiclaApiClient(
      config: config,
      httpClient: MockClient((_) async => http.Response('', 503)),
    );
    await expectLater(
      api.getSymptoms(DateTime(2026, 10, 8)),
      throwsA(isA<CiclaApiException>()),
    );
    await expectLater(
      api.createSymptom(DateTime(2026, 10, 8), 'Dolor'),
      throwsA(isA<CiclaApiException>()),
    );
  });

  testWidgets(
    'validates blank symptoms then saves once and displays persisted record',
    (tester) async {
      final api = _SymptomApi();
      await showSymptoms(tester, api);
      await selectSymptom(tester, 'Otro');
      await tester.enterText(find.byKey(const Key('symptom-input')), '  ');
      await tester.tap(find.text('Guardar síntoma'));
      await tester.pumpAndSettle();
      expect(api.saves, 0);
      expect(
        find.text('Escribí el síntoma que querés registrar.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('symptom-input')),
        'Dolor de cabeza',
      );
      await tester.tap(find.text('Guardar síntoma'));
      await tester.pumpAndSettle();
      expect(api.saves, 1);
      expect(api.savedDate, DateTime(2026, 9, 28));
      expect(find.text('Dolor de cabeza'), findsOneWidget);
      expect(
        tester.widget<SnackBar>(find.byType(SnackBar)).backgroundColor,
        CiclaColors.blush,
      );
      expect(find.byKey(const Key('symptom-input')), findsNothing);
      expect(find.text('Elegí un síntoma'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await showSymptoms(tester, api);
      expect(find.text('Dolor de cabeza'), findsOneWidget);
    },
  );

  testWidgets(
    'failed save preserves text and retry does not duplicate a pending request',
    (tester) async {
      final api = _SymptomApi()..saveFails = true;
      await showSymptoms(tester, api);
      await selectSymptom(tester, 'Otro');
      await tester.enterText(
        find.byKey(const Key('symptom-input')),
        'Cansancio',
      );
      await tester.tap(find.text('Guardar síntoma'));
      await tester.pumpAndSettle();
      expect(
        find.text('No pudimos guardar el síntoma. Intentá de nuevo.'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('symptom-input')))
            .controller!
            .text,
        'Cansancio',
      );
      api.saveFails = false;
      api.pending = Completer<void>();
      await tester.tap(find.text('Guardar síntoma'));
      await tester.pump();
      await tester.tap(find.text('Guardando…'));
      await tester.pump();
      expect(api.saves, 2);
      api.pending!.complete();
      await tester.pumpAndSettle();
      expect(api.records.length, 1);
    },
  );

  testWidgets(
    'history load can retry and selecting another date filters the records',
    (tester) async {
      final api = _SymptomApi()..loadFails = true;
      await showSymptoms(tester, api);
      await tester.ensureVisible(find.text('Reintentar'));
      api.loadFails = false;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(
        find.text('Todavía no registraste síntomas en esta fecha.'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.byKey(const Key('symptom-date')));
      await tester.tap(find.byKey(const Key('symptom-date')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('29').last);
      await tester.tap(find.text('Aceptar'));
      await tester.pumpAndSettle();
      expect(api.loadedDates.last, isNull);
      expect(find.text('29 de septiembre de 2026'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

class _SymptomApi extends CiclaApiClient {
  _SymptomApi() : super(config: config);
  List<SymptomRegistration> records = [];
  List<DateTime?> loadedDates = [];
  bool loadFails = false;
  bool saveFails = false;
  int saves = 0;
  DateTime? savedDate;
  Completer<void>? pending;

  @override
  Future<List<SymptomRegistration>> getSymptoms([DateTime? date]) async {
    loadedDates.add(date);
    if (loadFails) throw const CiclaApiException('Offline');
    return records
        .where((record) => date == null || DateTime.parse(record.date) == date)
        .toList();
  }

  @override
  Future<SymptomRegistration> createSymptom(
    DateTime date,
    String symptom,
  ) async {
    saves++;
    savedDate = date;
    if (saveFails) throw const CiclaApiException('Offline');
    if (pending != null) await pending!.future;
    final record = SymptomRegistration(
      id: saves,
      patientId: 1,
      date: date.toIso8601String().substring(0, 10),
      symptom: symptom.trim(),
    );
    records = [record, ...records];
    return record;
  }
}
