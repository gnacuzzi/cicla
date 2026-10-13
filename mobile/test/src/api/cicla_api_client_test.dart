import 'dart:convert';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('updates authenticated profile and reads recalculated age', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((request) async {
        expect(request.method, 'PATCH');
        expect(request.url.path, '/api/auth/me');
        expect(request.headers['Authorization'], 'Bearer test-token');
        expect(jsonDecode(request.body), {
          'firstName': 'Pilar',
          'lastName': 'Frutos',
          'birthDate': '1999-10-11',
        });
        return http.Response(
          jsonEncode({
            'id': 42,
            'firstName': 'Pilar',
            'lastName': 'Frutos',
            'email': 'ana@example.com',
            'birthDate': '1999-10-11',
            'status': 'VERIFIED',
            'age': 26,
          }),
          200,
        );
      }),
    )..setAccessToken('test-token');
    final patient = await client.updateProfile(
      firstName: ' Pilar ',
      lastName: ' Frutos ',
      birthDate: DateTime(1999, 10, 11),
    );
    expect(patient.firstName, 'Pilar');
    expect(patient.age, 26);
  });

  test('profile update surfaces server field errors', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'code': 'VALIDATION_ERROR',
            'message': 'Revisá los datos.',
            'fieldErrors': {'birthDate': 'Fecha inválida'},
          }),
          400,
        ),
      ),
    )..setAccessToken('test-token');
    expect(
      client.updateProfile(
        firstName: 'Ana',
        lastName: 'Pérez',
        birthDate: DateTime(2000),
      ),
      throwsA(
        isA<RegistrationApiException>().having(
          (e) => e.fieldErrors['birthDate'],
          'birthDate',
          'Fecha inválida',
        ),
      ),
    );
  });

  test('parses patient age and accepts unavailable or omitted age', () {
    final json = <String, dynamic>{
      'id': 42,
      'firstName': 'Ana',
      'lastName': 'Pérez',
      'email': 'ana@example.com',
      'birthDate': '2000-03-15',
      'status': 'VERIFIED',
      'age': 26,
    };
    expect(PatientAccount.fromJson(json).age, 26);
    json['age'] = null;
    json['birthDate'] = null;
    final patient = PatientAccount.fromJson(json);
    expect(patient.age, isNull);
    expect(patient.birthDate, isNull);
    json.remove('age');
    expect(PatientAccount.fromJson(json).age, isNull);
  });

  test('updates only the end date of the existing period', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((request) async {
        expect(request.method, 'PATCH');
        expect(request.url.path, '/api/periods/12');
        expect(request.body, '{"endDate":"2027-01-01"}');
        return http.Response(
          '{"id":12,"patientId":1,"startDate":"2026-12-30","durationDays":3}',
          200,
        );
      }),
    );
    final updated = await client.updatePeriodEnd(12, DateTime(2027, 1, 1));
    expect(updated.durationDays, 3);
    expect(updated.end, DateTime(2027, 1, 1));
  });

  test('reports failed updates', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((_) async => http.Response('', 400)),
    );
    expect(
      client.updatePeriodEnd(12, DateTime(2026, 1, 1)),
      throwsA(isA<CiclaApiException>()),
    );
  });

  test('loads previously saved period starts', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/periods');
        return http.Response(
          '[{"id":12,"patientId":1,"startDate":"2026-10-07","durationDays":7,"endDate":"2026-10-13"}]',
          200,
        );
      }),
    );
    final periods = await client.getPeriods();
    expect(periods.single.startDate, '2026-10-07');
    expect(periods.single.durationDays, 7);
    expect(periods.single.end, DateTime(2026, 10, 13));
  });

  test('reports a failed history load instead of an empty calendar', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((_) async => http.Response('Unavailable', 503)),
    );
    expect(client.getPeriods(), throwsA(isA<CiclaApiException>()));
  });

  test('loads authenticated confirmed blood analysis history', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/analyses');
        expect(request.headers['Authorization'], 'Bearer test-token');
        return http.Response(
          jsonEncode([
            {
              'id': 47,
              'status': 'CONFIRMED',
              'extractionStatus': 'COMPLETED',
              'analysisDate': '2026-10-10',
              'document': {
                'id': 81,
                'fileName': 'laboratorio.pdf',
                'contentType': 'application/pdf',
                'sizeBytes': 3148,
              },
              'results': [
                {
                  'id': 501,
                  'originalName': 'Glucosa en sangre',
                  'value': '92',
                  'valueType': 'NUMERIC',
                  'unit': 'mg/dL',
                  'referenceRange': {
                    'minimum': '70',
                    'maximum': '100',
                    'originalText': '70 - 100',
                  },
                  'classification': 'WITHIN_RANGE',
                },
              ],
              'extractionIssues': [],
            },
          ]),
          200,
        );
      }),
    )..setAccessToken('test-token');

    final analyses = await client.getBloodAnalyses();

    expect(analyses.single.id, 47);
    expect(analyses.single.date, DateTime(2026, 10, 10));
    expect(analyses.single.document.fileName, 'laboratorio.pdf');
    expect(analyses.single.results.single.originalName, 'Glucosa en sangre');
    expect(analyses.single.results.single.referenceRange?.minimum, '70');
  });

  test('reports a failed blood analysis history load', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((_) async => http.Response('Unavailable', 503)),
    );

    expect(client.getBloodAnalyses(), throwsA(isA<CiclaApiException>()));
  });

  test('loads one authenticated blood analysis by id', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/analyses/47');
        expect(request.headers['Authorization'], 'Bearer test-token');
        return http.Response(
          jsonEncode({
            'id': 47,
            'status': 'CONFIRMED',
            'extractionStatus': 'COMPLETED',
            'analysisDate': '2026-10-10',
            'document': {
              'id': 81,
              'fileName': 'laboratorio.pdf',
              'contentType': 'application/pdf',
              'sizeBytes': 3148,
            },
            'results': <Object>[],
            'extractionIssues': <Object>[],
          }),
          200,
        );
      }),
    )..setAccessToken('test-token');

    final analysis = await client.getBloodAnalysis(47);

    expect(analysis.id, 47);
    expect(analysis.document.fileName, 'laboratorio.pdf');
  });

  test('downloads the authenticated original analysis document', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/analyses/47/document');
        expect(request.headers['Authorization'], 'Bearer test-token');
        return http.Response.bytes(
          const [0x25, 0x50, 0x44, 0x46],
          200,
          headers: {'Content-Type': 'application/pdf'},
        );
      }),
    )..setAccessToken('test-token');

    final document = await client.getBloodAnalysisDocument(47);

    expect(document, const [0x25, 0x50, 0x44, 0x46]);
  });

  test('reports failed analysis detail and document requests', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((_) async => http.Response('Not found', 404)),
    );

    expect(client.getBloodAnalysis(99), throwsA(isA<CiclaApiException>()));
    expect(
      client.getBloodAnalysisDocument(99),
      throwsA(isA<CiclaApiException>()),
    );
  });

  test('parses health response when backend and database are up', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient(
        (_) async => http.Response(
          '{"status":"UP","application":"UP","database":"UP"}',
          200,
        ),
      ),
    );

    final health = await client.getHealth();

    expect(health.status, 'UP');
    expect(health.application, 'UP');
    expect(health.database, 'UP');
  });

  test('parses health response when database is down', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient(
        (_) async => http.Response(
          '{"status":"DOWN","application":"UP","database":"DOWN"}',
          503,
        ),
      ),
    );

    final health = await client.getHealth();

    expect(health.status, 'DOWN');
    expect(health.application, 'UP');
    expect(health.database, 'DOWN');
  });

  test('throws when backend returns an unexpected status', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((_) async => http.Response('Server error', 500)),
    );

    expect(client.getHealth(), throwsA(isA<CiclaApiException>()));
  });

  test('creates period with selected start date', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/periods');
        expect(request.body, '{"startDate":"2026-10-07"}');

        return http.Response(
          '{"id":12,"patientId":1,"startDate":"2026-10-07","durationDays":5,"endDate":"2026-10-11"}',
          201,
        );
      }),
    );

    final period = await client.createPeriod(DateTime(2026, 10, 7));

    expect(period.id, 12);
    expect(period.patientId, 1);
    expect(period.startDate, '2026-10-07');
    expect(period.durationDays, 5);
    expect(period.end, DateTime(2026, 10, 11));
  });

  test('throws when period creation fails', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((_) async => http.Response('Bad request', 400)),
    );

    expect(
      client.createPeriod(DateTime(2026, 10, 7)),
      throwsA(isA<CiclaApiException>()),
    );
  });
}
