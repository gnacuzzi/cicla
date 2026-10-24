import 'dart:async';
import 'dart:convert';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/history/medical_history_controller.dart';
import 'package:cicla_mobile/src/history/medical_history_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _paths = {
  '/api/contraception/current',
  '/api/periods',
  '/api/symptoms',
  '/api/analyses',
  '/api/other-studies',
};

void main() {
  test(
    'combines filters locally and retains them across source reloads',
    () async {
      var calls = 0;
      final controller = MedicalHistoryController(
        apiClient: _api((request) {
          calls++;
          return _response(request.url.path);
        }),
      );
      addTearDown(controller.dispose);
      await controller.load();
      final filters = MedicalHistoryFilters(
        dateRange: MedicalHistoryDateRange(
          from: DateTime(2026, 9, 1),
          to: DateTime(2026, 9, 30),
        ),
        studyCategories: {MedicalHistoryStudyCategory.ultrasound},
      );
      controller.setFilters(filters);
      expect(calls, 5);
      expect(
        controller.state.view!.studies.single,
        isA<MedicalHistoryOtherStudy>(),
      );
      expect(controller.state.view!.biomarkers, isEmpty);
      expect(controller.state.view!.menstruations.single.period.id, 7);
      expect(controller.state.view!.currentContraceptive, isNotNull);

      await controller.load();
      expect(controller.state.filters, same(filters));
      expect(
        controller.state.view!.studies.single,
        isA<MedicalHistoryOtherStudy>(),
      );
      controller.setFilters(const MedicalHistoryFilters.none());
      expect(controller.state.view!.studies, hasLength(2));
      expect(controller.state.view!.biomarkers.keys, ['HGB']);
      expect(calls, 10);
    },
  );

  for (final failing in [false, true]) {
    test(
      'keeps filters changed during a pending ${failing ? 'failed' : 'successful'} load',
      () async {
        final pending = <String, Completer<http.Response>>{};
        final controller = MedicalHistoryController(
          apiClient: _api((request) {
            final response = Completer<http.Response>();
            pending[request.url.path] = response;
            return response.future;
          }),
        );
        addTearDown(controller.dispose);
        final loading = controller.load();
        await _flush();
        final filters = MedicalHistoryFilters(
          studyCategories: {MedicalHistoryStudyCategory.papSmear},
        );
        controller.setFilters(filters);
        for (final entry in pending.entries) {
          entry.value.complete(
            failing && entry.key == '/api/symptoms'
                ? http.Response('', 500)
                : _response(entry.key),
          );
        }
        await loading;
        expect(controller.state.filters, same(filters));
        expect(
          controller.state.status,
          failing
              ? MedicalHistoryLoadStatus.failure
              : MedicalHistoryLoadStatus.ready,
        );
        if (!failing) expect(controller.state.view!.studies, isEmpty);
      },
    );
  }

  test('loads all five authenticated sources before publishing a complete snapshot', () async {
    final pending = <String, Completer<http.Response>>{};
    final requests = <http.Request>[];
    final controller = MedicalHistoryController(
      apiClient: _api((request) {
        requests.add(request);
        final response = Completer<http.Response>();
        pending[request.url.path] = response;
        return response.future;
      }),
    );
    addTearDown(controller.dispose);

    final loading = controller.load();
    await _flush();
    expect(pending.keys.toSet(), _paths);
    for (final request in requests) {
      expect(request.method, 'GET');
      expect(request.headers['Authorization'], 'Bearer history-session');
      expect(request.url.queryParameters, isEmpty);
    }
    for (final path in _paths.where((path) => path != '/api/symptoms')) {
      pending[path]!.complete(_response(path));
    }
    await _flush();
    expect(controller.state.status, MedicalHistoryLoadStatus.loading);
    expect(controller.state.snapshot, isNull);

    pending['/api/symptoms']!.complete(_response('/api/symptoms'));
    await loading;
    final snapshot = controller.state.snapshot!;
    expect(controller.state.status, MedicalHistoryLoadStatus.ready);
    expect(snapshot.currentContraceptive!.methodName, 'Marca A');
    expect(snapshot.periods.single.id, 7);
    expect(snapshot.symptoms.single.symptom, 'Cansancio');
    expect(snapshot.studies, hasLength(2));
    expect(
      snapshot.studies
          .whereType<MedicalHistoryBloodAnalysis>()
          .single
          .analysis
          .id,
      7,
    );
    expect(
      snapshot.studies.whereType<MedicalHistoryOtherStudy>().single.study.name,
      'Ecografía de control',
    );
    expect(controller.state.view!.biomarkers.keys, ['HGB']);
    expect(
      controller.state.view!.menstruations.single.frequencies.single.days,
      1,
    );
  });

  test('no current registration remains distinct from explicit NONE', () async {
    var noRegistration = true;
    final controller = MedicalHistoryController(
      apiClient: _api((request) {
        if (request.url.path == '/api/contraception/current') {
          return noRegistration
              ? http.Response('', 204)
              : http.Response(
                  jsonEncode({
                    ..._current,
                    'methodCode': 'NONE',
                    'methodDisplayName': 'Sin método anticonceptivo',
                    'methodName': null,
                  }),
                  200,
                );
        }
        return _response(request.url.path);
      }),
    );
    addTearDown(controller.dispose);

    await controller.load();
    expect(controller.state.status, MedicalHistoryLoadStatus.ready);
    expect(controller.state.snapshot!.currentContraceptive, isNull);

    noRegistration = false;
    await controller.load();
    expect(controller.state.snapshot!.currentContraceptive!.methodCode, 'NONE');
  });

  for (final failingPath in _paths) {
    test(
      'does not publish a partial snapshot if $failingPath fails and can retry',
      () async {
        var failing = true;
        final calls = <String, int>{};
        final controller = MedicalHistoryController(
          apiClient: _api((request) {
            final path = request.url.path;
            calls.update(path, (count) => count + 1, ifAbsent: () => 1);
            return failing && path == failingPath
                ? http.Response('', 500)
                : _response(path);
          }),
        );
        addTearDown(controller.dispose);

        await controller.load();
        expect(controller.state.status, MedicalHistoryLoadStatus.failure);
        expect(controller.state.snapshot, isNull);
        expect(controller.state.view, isNull);

        failing = false;
        await controller.load();
        expect(controller.state.status, MedicalHistoryLoadStatus.ready);
        expect(calls, {for (final path in _paths) path: 2});
      },
    );
  }

  for (final staleFails in [false, true]) {
    test(
      'a late ${staleFails ? 'failure' : 'success'} cannot replace a newer load',
      () async {
        final pending = <String, Completer<http.Response>>{};
        final controller = MedicalHistoryController(
          apiClient: _api((request) {
            final path = request.url.path;
            if (pending.containsKey(path)) return _response(path, periodId: 8);
            final response = Completer<http.Response>();
            pending[path] = response;
            return response.future;
          }),
        );
        addTearDown(controller.dispose);

        final stale = controller.load();
        await _flush();
        await controller.load();
        expect(controller.state.snapshot!.periods.single.id, 8);

        for (final entry in pending.entries) {
          entry.value.complete(
            staleFails && entry.key == '/api/symptoms'
                ? http.Response('', 500)
                : _response(entry.key),
          );
        }
        await stale;
        expect(controller.state.status, MedicalHistoryLoadStatus.ready);
        expect(controller.state.snapshot!.periods.single.id, 8);
      },
    );
  }

  test('disposed controllers ignore pending responses and do not start new requests', () async {
    final pending = <String, Completer<http.Response>>{};
    final controller = MedicalHistoryController(
      apiClient: _api((request) {
        final response = Completer<http.Response>();
        pending[request.url.path] = response;
        return response.future;
      }),
    );
    var notifications = 0;
    controller.addListener(() => notifications++);
    final loading = controller.load();
    await _flush();
    controller.dispose();
    for (final entry in pending.entries) {
      entry.value.complete(_response(entry.key));
    }
    await loading;
    await controller.load();
    expect(notifications, 1);
    expect(pending, hasLength(5));
    expect(controller.state.snapshot, isNull);
  });

  test('an expired session uses the shared expiry callback without publishing data', () async {
    var expired = false;
    final api = _api(
      (request) => request.url.path == '/api/symptoms'
          ? http.Response('', 401)
          : _response(request.url.path),
    );
    api.onSessionExpired = () {
      expired = true;
      api.setAccessToken(null);
    };
    final controller = MedicalHistoryController(apiClient: api);
    addTearDown(controller.dispose);

    await controller.load();
    expect(expired, isTrue);
    expect(controller.state.status, MedicalHistoryLoadStatus.failure);
    expect(controller.state.snapshot, isNull);
  });

  test(
    'responses from a previous session cannot populate the history',
    () async {
      final pending = <String, Completer<http.Response>>{};
      final api = _api((request) {
        final response = Completer<http.Response>();
        pending[request.url.path] = response;
        return response.future;
      });
      final controller = MedicalHistoryController(apiClient: api);
      addTearDown(controller.dispose);
      final loading = controller.load();
      await _flush();

      api.setAccessToken('another-session');
      for (final entry in pending.entries) {
        entry.value.complete(_response(entry.key));
      }
      await loading;
      expect(controller.state.status, MedicalHistoryLoadStatus.failure);
      expect(controller.state.snapshot, isNull);
    },
  );

  for (final hasStudyDate in [false, true]) {
    test(
      'legacy study without category ${hasStudyDate ? 'retains its clinical date' : 'cannot borrow its upload date'}',
      () async {
        final controller = MedicalHistoryController(
          apiClient: _api((request) {
            final response = _response(request.url.path);
            if (request.url.path != '/api/other-studies') return response;
            final records = jsonDecode(response.body) as List<dynamic>;
            final legacy = records.single as Map<String, dynamic>;
            legacy.remove('category');
            if (!hasStudyDate) legacy.remove('studyDate');
            return http.Response(
              jsonEncode(records),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        );
        addTearDown(controller.dispose);
        await controller.load();
        if (!hasStudyDate) {
          expect(controller.state.status, MedicalHistoryLoadStatus.failure);
          expect(controller.state.snapshot, isNull);
          return;
        }
        expect(controller.state.status, MedicalHistoryLoadStatus.ready);
        final legacy = controller.state.view!.studies
            .whereType<MedicalHistoryOtherStudy>()
            .single;
        expect(legacy.category, isNull);
        expect(legacy.study.category, isNull);
        expect(legacy.date, DateTime(2026, 9, 21));
        expect(legacy.study.createdAt, DateTime.utc(2026, 10, 1, 10));
        controller.setFilters(
          MedicalHistoryFilters(
            studyCategories: {MedicalHistoryStudyCategory.other},
          ),
        );
        expect(controller.state.view!.studies, isEmpty);
        controller.setFilters(const MedicalHistoryFilters.none());
        expect(controller.state.view!.studies, hasLength(2));
      },
    );
  }

  for (final path in [
    '/api/periods',
    '/api/symptoms',
    '/api/analyses',
    '/api/other-studies',
  ]) {
    for (final invalidDate in ['', 'sin-fecha', '2026-02-30']) {
      test(
        'rejects invalid clinical date "$invalidDate" from $path before publishing',
        () async {
          final controller = MedicalHistoryController(
            apiClient: _api((request) {
              final response = _response(request.url.path);
              if (request.url.path != path) return response;
              final records = jsonDecode(response.body) as List<dynamic>;
              final field = switch (path) {
                '/api/periods' => 'startDate',
                '/api/symptoms' => 'date',
                '/api/other-studies' => 'studyDate',
                _ => 'analysisDate',
              };
              (records.first as Map<String, dynamic>)[field] = invalidDate;
              return http.Response(
                jsonEncode(records),
                200,
                headers: {'content-type': 'application/json; charset=utf-8'},
              );
            }),
          );
          addTearDown(controller.dispose);
          await controller.load();
          expect(controller.state.status, MedicalHistoryLoadStatus.failure);
          expect(controller.state.view, isNull);
        },
      );
    }
  }

  test(
    'a confirmed PDF without a study date fails instead of inventing one',
    () async {
      final controller = MedicalHistoryController(
        apiClient: _api(
          (request) => _response(request.url.path, missingDate: true),
        ),
      );
      addTearDown(controller.dispose);

      await controller.load();
      expect(controller.state.status, MedicalHistoryLoadStatus.failure);
      expect(controller.state.snapshot, isNull);
    },
  );
}

Future<void> _flush() => Future<void>.delayed(Duration.zero);

CiclaApiClient _api(FutureOr<http.Response> Function(http.Request) respond) =>
    CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((request) async => respond(request)),
    )..setAccessToken('history-session');

const _current = {
  'id': 1,
  'patientId': 1,
  'methodCode': 'PILL',
  'methodDisplayName': 'Pastillas',
  'methodName': 'Marca A',
  'methodActive': true,
  'selectedAt': '2026-10-01T10:00:00Z',
  'endedAt': null,
  'current': true,
};

const _document = {
  'id': 7,
  'fileName': 'estudio.pdf',
  'contentType': 'application/pdf',
  'sizeBytes': 100,
};

http.Response _response(
  String path, {
  int periodId = 7,
  bool missingDate = false,
}) {
  final Object body = switch (path) {
    '/api/contraception/current' => _current,
    '/api/periods' => [
      {
        'id': periodId,
        'patientId': 1,
        'startDate': '2026-09-01',
        'durationDays': 5,
      },
    ],
    '/api/symptoms' => [
      {'id': 3, 'patientId': 1, 'date': '2026-09-01', 'symptom': 'Cansancio'},
    ],
    '/api/analyses' => [
      {
        'id': 7,
        'status': 'CONFIRMED',
        'extractionStatus': 'COMPLETED',
        'analysisDate': missingDate ? null : '2026-09-20',
        'document': _document,
        'results': [
          {
            'id': 70,
            'originalName': 'Hemoglobina',
            'value': '12',
            'valueType': 'NUMERIC',
            'unit': 'g/dL',
            'classification': 'UNCLASSIFIED',
            'association': {
              'status': 'MATCHED',
              'reason': 'EXACT_MATCH',
              'biomarkerCode': 'HGB',
            },
          },
        ],
      },
      {
        'id': 8,
        'status': 'PENDING_REVIEW',
        'extractionStatus': 'FAILED',
        'analysisDate': null,
        'document': _document,
        'results': [],
      },
    ],
    '/api/other-studies' => [
      {
        'id': 7,
        'name': 'Ecografía de control',
        'document': _document,
        'createdAt': '2026-10-01T10:00:00Z',
        'studyDate': '2026-09-21',
        'category': 'ULTRASOUND',
      },
    ],
    _ => throw StateError('Unexpected request: $path'),
  };
  return http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}
