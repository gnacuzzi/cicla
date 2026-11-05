import 'dart:async';
import 'dart:convert';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/calendar/calendar_dates.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/symptoms/symptom_screen.dart';
import 'package:cicla_mobile/src/symptoms/symptom_options.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const config = AppConfig(apiBaseUrl: 'http://localhost:8080');

class _SymptomApi extends CiclaApiClient {
  _SymptomApi(this.records) : super(config: config);

  List<SymptomRegistration> records;
  List<PeriodRegistration> periods = [];
  final created = <String>[];
  final deleted = <int>[];
  bool failCreate = false, failHistory = false;
  Completer<void>? pending;
  int _nextId = 100;

  @override
  Future<List<PeriodRegistration>> getPeriods() async => periods;

  @override
  Future<List<SymptomRegistration>> getSymptoms([DateTime? date]) async {
    if (failHistory) throw const CiclaApiException('Unavailable');
    return [
      for (final record in records)
        if (date == null || DateTime.parse(record.date) == date) record,
    ];
  }

  @override
  Future<SymptomRegistration> createSymptom(
    DateTime date,
    String symptom,
  ) async {
    if (pending != null) await pending!.future;
    if (failCreate) throw const CiclaApiException('Unavailable');
    created.add(symptom);
    final saved = SymptomRegistration(
      id: _nextId++,
      patientId: 1,
      date:
          '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
      symptom: symptom,
    );
    records = [saved, ...records];
    return saved;
  }

  @override
  Future<void> deleteSymptom(int id) async {
    deleted.add(id);
    records = [
      for (final record in records)
        if (record.id != id) record,
    ];
  }
}

SymptomRegistration _record(int id, String date, String symptom) =>
    SymptomRegistration(id: id, patientId: 1, date: date, symptom: symptom);

Future<void> showSymptoms(
  WidgetTester tester,
  CiclaApiClient api, [
  DateTime? date,
]) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildCiclaTheme(),
      home: SymptomScreen(apiClient: api, date: date ?? DateTime(2026, 9, 28)),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder option(String symptom) => find.byKey(Key('symptom-option-$symptom'));

bool isTicked(WidgetTester tester, String symptom) =>
    tester
        .widget<Semantics>(
          find
              .ancestor(of: option(symptom), matching: find.byType(Semantics))
              .first,
        )
        .properties
        .selected ==
    true;

Future<void> save(WidgetTester tester) =>
    tapVisible(tester, find.byKey(const Key('save-symptoms')));

ButtonStyleButton saveButton(WidgetTester tester) =>
    tester.widget<ButtonStyleButton>(find.byKey(const Key('save-symptoms')));

void main() {
  test(
    'offers only the predefined list, most used first, combining spelling case',
    () {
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
      expect(options.first, 'Cansancio');
      expect(options, unorderedEquals(predefinedSymptoms));
      expect(options, isNot(contains('Migraña')));
      expect(options, isNot(contains('Otro')));
      expect(orderedSymptomOptions([]), predefinedSymptoms);
    },
  );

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

  testWidgets('ticking adds and unticking removes symptoms of the chosen day', (
    tester,
  ) async {
    final api = _SymptomApi([
      _record(1, '2026-09-28', 'Cansancio'),
      _record(2, '2026-09-20', 'Migraña'),
    ]);
    await showSymptoms(tester, api);
    expect(find.text('Lunes 28 de septiembre'), findsOneWidget);
    expect(find.text('1 síntoma registrado'), findsOneWidget);
    expect(isTicked(tester, 'Cansancio'), isTrue);
    expect(isTicked(tester, 'Náuseas'), isFalse);
    // Free text from other days is not offered.
    expect(option('Migraña'), findsNothing);
    expect(option('Otro'), findsNothing);
    expect(saveButton(tester).onPressed, isNull);

    await tapVisible(tester, option('Náuseas'));
    await tapVisible(tester, option('Cansancio'));
    await save(tester);
    expect(api.created, ['Náuseas']);
    expect(api.deleted, [1]);
    expect(
      find.text('Síntomas guardados · 28 de septiembre de 2026'),
      findsOne,
    );
    expect(isTicked(tester, 'Náuseas'), isTrue);
    expect(isTicked(tester, 'Cansancio'), isFalse);
    expect(saveButton(tester).onPressed, isNull);
  });

  testWidgets('an older free-text symptom shows only on its day to remove it', (
    tester,
  ) async {
    final api = _SymptomApi([
      _record(1, '2026-09-28', 'Antojos'),
      _record(2, '2026-09-29', 'Migraña'),
    ]);
    await showSymptoms(tester, api);
    expect(option('Antojos'), findsOneWidget);
    expect(isTicked(tester, 'Antojos'), isTrue);
    expect(option('Migraña'), findsNothing);
    await tapVisible(tester, option('Antojos'));
    await save(tester);
    expect(api.deleted, [1]);
    expect(api.created, isEmpty);
    expect(option('Antojos'), findsNothing);
    expect(
      find.text('Todavía no registraste síntomas en esta fecha.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'a failed save keeps the choice, blocks changes and retries once',
    (tester) async {
      final api = _SymptomApi([])..failCreate = true;
      await showSymptoms(tester, api);
      await tapVisible(tester, option('Náuseas'));
      await save(tester);
      expect(
        find.text('No pudimos guardar todos los cambios. Intentá de nuevo.'),
        findsOneWidget,
      );
      expect(api.created, isEmpty);

      api
        ..failCreate = false
        ..pending = Completer<void>();
      await tester.tap(find.byKey(const Key('save-symptoms')));
      await tester.pump();
      expect(find.text('Guardando…'), findsOneWidget);
      expect(saveButton(tester).onPressed, isNull);
      await tester.tap(option('Cansancio'), warnIfMissed: false);
      api.pending!.complete();
      await tester.pumpAndSettle();
      expect(api.created, ['Náuseas']);
    },
  );

  testWidgets('the week strip changes day and asks before losing changes', (
    tester,
  ) async {
    final api = _SymptomApi([
      _record(1, '2026-09-28', 'Cansancio'),
      _record(2, '2026-09-29', 'Náuseas'),
    ]);
    await showSymptoms(tester, api);
    await tapVisible(tester, find.byKey(const Key('symptom-day-2026-09-29')));
    expect(find.text('Martes 29 de septiembre'), findsOneWidget);
    expect(isTicked(tester, 'Náuseas'), isTrue);
    expect(isTicked(tester, 'Cansancio'), isFalse);

    await tapVisible(tester, option('Hinchazón'));
    await tapVisible(tester, find.byKey(const Key('symptom-day-2026-09-28')));
    expect(find.text('Tenés cambios sin guardar'), findsOneWidget);
    await tapVisible(tester, find.text('Cancelar'));
    expect(find.text('Martes 29 de septiembre'), findsOneWidget);
    expect(isTicked(tester, 'Hinchazón'), isTrue);

    await tapVisible(tester, find.byKey(const Key('symptom-day-2026-09-28')));
    await tapVisible(tester, find.byKey(const Key('discard-symptom-changes')));
    expect(find.text('Lunes 28 de septiembre'), findsOneWidget);
    expect(isTicked(tester, 'Cansancio'), isTrue);
    expect(api.created, isEmpty);

    // Swiping the strip moves to the next week; no arrows.
    expect(find.byTooltip('Semana siguiente'), findsNothing);
    await tester.fling(
      find.byKey(const Key('symptom-week-strip')),
      const Offset(-300, 0),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('symptom-day-2026-10-05')), findsOneWidget);
    expect(find.text('Octubre 2026'), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('symptom-day-2026-10-05')));
    expect(find.text('Lunes 5 de octubre'), findsOneWidget);
    // Selecting a day must not apply the current page offset a second time.
    expect(find.byKey(const Key('symptom-day-2026-10-05')), findsOneWidget);
    expect(find.byKey(const Key('symptom-day-2026-10-12')), findsNothing);
  });

  testWidgets('a failed load can be retried', (tester) async {
    final api = _SymptomApi([_record(1, '2026-09-28', 'Cansancio')])
      ..failHistory = true;
    await showSymptoms(tester, api);
    expect(find.text('No pudimos cargar los síntomas de este día.'), findsOne);
    api.failHistory = false;
    await tapVisible(tester, find.text('Reintentar'));
    expect(find.text('1 síntoma registrado'), findsOneWidget);
  });

  testWidgets('the week strip dots period days before symptom days', (
    tester,
  ) async {
    final api = _SymptomApi([_record(1, '2026-09-30', 'Cansancio')])
      ..periods = [
        const PeriodRegistration(
          id: 1,
          patientId: 1,
          startDate: '2026-09-29',
          durationDays: 2,
        ),
      ];
    await showSymptoms(tester, api);
    Finder dots(String date, String kind) => find.descendant(
      of: find.byKey(Key('symptom-day-$date')),
      matching: find.byKey(Key(kind)),
    );
    expect(dots('2026-09-29', 'period-dot'), findsOneWidget);
    expect(dots('2026-09-29', 'symptom-dot'), findsNothing);
    expect(dots('2026-09-30', 'period-dot'), findsOneWidget);
    expect(dots('2026-09-30', 'symptom-dot'), findsOneWidget);
    expect(
      tester.getCenter(dots('2026-09-30', 'period-dot')).dx,
      lessThan(tester.getCenter(dots('2026-09-30', 'symptom-dot')).dx),
    );
    expect(dots('2026-10-01', 'period-dot'), findsNothing);
  });

  testWidgets('the week strip blocks future days and future weeks', (
    tester,
  ) async {
    final today = DateUtils.dateOnly(DateTime.now());
    await showSymptoms(tester, _SymptomApi([]), today);
    if (today.weekday < DateTime.sunday) {
      final tomorrow = today.add(const Duration(days: 1));
      final tomorrowButton = tester.widget<InkWell>(
        find.byKey(Key('symptom-day-${dateKey(tomorrow)}')),
      );
      expect(tomorrowButton.onTap, isNull);
    }

    await tester.fling(
      find.byKey(const Key('symptom-week-strip')),
      const Offset(-300, 0),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(Key('symptom-day-${dateKey(today)}')), findsOneWidget);
  });
}
