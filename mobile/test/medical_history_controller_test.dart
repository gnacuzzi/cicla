import 'dart:async';
import 'dart:convert';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:cicla_mobile/src/history/medical_history_controller.dart';
import 'package:cicla_mobile/src/history/medical_history_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('loads the assembled history with one authenticated request', () async {
    final requests = <http.Request>[];
    final controller = MedicalHistoryController(
      apiClient: _api((request) {
        requests.add(request);
        return _response();
      }),
    );
    addTearDown(controller.dispose);

    await controller.load();

    expect(requests, hasLength(1));
    expect(requests.single.method, 'GET');
    expect(requests.single.url.path, '/api/medical-history/summary');
    expect(requests.single.headers['Authorization'], 'Bearer history-session');
    expect(requests.single.url.queryParameters, isEmpty);
    expect(controller.state.status, MedicalHistoryLoadStatus.ready);
    final view = controller.state.view!;
    expect(view.currentContraceptive!.methodName, 'Marca A');
    expect(view.menstruations.single.period.id, 7);
    expect(view.menstruations.single.symptoms.single.symptom, 'Cansancio');
    expect(view.menstruations.single.frequencies.single.days, 1);
    expect(view.studies, hasLength(2));
    expect(view.biomarkers, {'HGB': 'Hemoglobina'});
    expect(view.biomarkerSummaries.single.trend, [11.5, 12.0]);
  });

  test('sends date and category filters to the backend', () async {
    late http.Request captured;
    final controller = MedicalHistoryController(
      apiClient: _api((request) {
        captured = request;
        return _response();
      }),
    );
    addTearDown(controller.dispose);

    controller.setFilters(
      MedicalHistoryFilters(
        dateRange: MedicalHistoryDateRange(
          from: DateTime(2026, 9, 1, 18),
          to: DateTime(2026, 9, 30, 9),
        ),
        studyCategories: {
          MedicalHistoryStudyCategory.ultrasound,
          MedicalHistoryStudyCategory.bloodAnalysis,
        },
      ),
    );
    await _eventually(
      () => controller.state.status == MedicalHistoryLoadStatus.ready,
    );

    expect(captured.url.path, '/api/medical-history/summary');
    expect(captured.url.queryParameters['from'], '2026-09-01');
    expect(captured.url.queryParameters['to'], '2026-09-30');
    expect(captured.url.queryParameters['categories']!.split(',').toSet(), {
      'ULTRASOUND',
      'BLOOD_ANALYSIS',
    });
  });

  test(
    'does not publish a partial snapshot after an error and can retry',
    () async {
      var fails = true;
      var calls = 0;
      final controller = MedicalHistoryController(
        apiClient: _api((request) {
          calls++;
          return fails ? http.Response('', 500) : _response();
        }),
      );
      addTearDown(controller.dispose);

      await controller.load();
      expect(controller.state.status, MedicalHistoryLoadStatus.failure);
      expect(controller.state.snapshot, isNull);

      fails = false;
      await controller.load();
      expect(controller.state.status, MedicalHistoryLoadStatus.ready);
      expect(calls, 2);
    },
  );

  for (final staleFails in [false, true]) {
    test(
      'a late ${staleFails ? 'failure' : 'success'} cannot replace a newer filtered load',
      () async {
        final first = Completer<http.Response>();
        var calls = 0;
        final controller = MedicalHistoryController(
          apiClient: _api((request) {
            calls++;
            if (calls == 1) return first.future;
            return _response(periodId: 8);
          }),
        );
        addTearDown(controller.dispose);

        final stale = controller.load();
        await Future<void>.delayed(Duration.zero);
        controller.setFilters(
          MedicalHistoryFilters(
            studyCategories: {MedicalHistoryStudyCategory.papSmear},
          ),
        );
        await _eventually(
          () => controller.state.status == MedicalHistoryLoadStatus.ready,
        );
        expect(controller.state.view!.menstruations.single.period.id, 8);

        first.complete(staleFails ? http.Response('', 500) : _response());
        await stale;
        expect(controller.state.status, MedicalHistoryLoadStatus.ready);
        expect(controller.state.view!.menstruations.single.period.id, 8);
      },
    );
  }

  test('an expired session uses the shared expiry callback', () async {
    var expired = false;
    final api = _api((request) => http.Response('', 401));
    api.onSessionExpired = () {
      expired = true;
      api.setAccessToken(null);
    };
    final controller = MedicalHistoryController(apiClient: api);
    addTearDown(controller.dispose);

    await controller.load();

    expect(expired, isTrue);
    expect(controller.state.status, MedicalHistoryLoadStatus.initial);
    expect(controller.state.snapshot, isNull);
  });
}

Future<void> _eventually(bool Function() condition) async {
  for (var attempt = 0; attempt < 20 && !condition(); attempt++) {
    await Future<void>.delayed(Duration.zero);
  }
  expect(condition(), isTrue);
}

CiclaApiClient _api(FutureOr<http.Response> Function(http.Request) respond) =>
    CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((request) async => respond(request)),
    )..setAccessToken('history-session');

http.Response _response({int periodId = 7}) => http.Response(
  jsonEncode({
    'currentContraceptive': {
      'id': 1,
      'patientId': 1,
      'methodCode': 'PILL',
      'methodDisplayName': 'Pastillas',
      'methodName': 'Marca A',
      'methodActive': true,
      'selectedAt': '2026-10-01T10:00:00Z',
      'endedAt': null,
      'current': true,
    },
    'menstruations': [
      {
        'period': {
          'id': periodId,
          'patientId': 1,
          'startDate': '2026-09-01',
          'durationDays': 5,
        },
        'symptoms': [
          {
            'id': 3,
            'patientId': 1,
            'date': '2026-09-01',
            'symptom': 'Cansancio',
          },
        ],
        'frequencies': [
          {'symptom': 'Cansancio', 'days': 1},
        ],
      },
    ],
    'studies': [
      {
        'type': 'OTHER_STUDY',
        'date': '2026-09-21',
        'analysis': null,
        'otherStudy': _otherStudy,
      },
      {
        'type': 'BLOOD_ANALYSIS',
        'date': '2026-09-20',
        'analysis': _analysis,
        'otherStudy': null,
      },
    ],
    'biomarkers': [
      {
        'code': 'HGB',
        'name': 'Hemoglobina',
        'count': 2,
        'latestDate': '2026-09-20',
        'latest': (_analysis['results'] as List).single,
        'trend': [11.5, 12.0],
      },
    ],
  }),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

const _document = {
  'id': 7,
  'fileName': 'estudio.pdf',
  'contentType': 'application/pdf',
  'sizeBytes': 100,
};

const _analysis = {
  'id': 7,
  'status': 'CONFIRMED',
  'extractionStatus': 'COMPLETED',
  'analysisDate': '2026-09-20',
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
};

const _otherStudy = {
  'id': 7,
  'name': 'Ecografía de control',
  'document': _document,
  'createdAt': '2026-10-01T10:00:00Z',
  'studyDate': '2026-09-21',
  'category': 'ULTRASOUND',
};
