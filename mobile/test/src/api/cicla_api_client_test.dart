import 'dart:convert';
import 'dart:typed_data';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('preserves other study validation errors by field', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'code': 'VALIDATION_ERROR',
            'message': 'Revisá los datos del formulario.',
            'fieldErrors': {'name': 'El nombre es obligatorio.'},
          }),
          400,
        ),
      ),
    )..setAccessToken('test-token');

    await expectLater(
      client.updateOtherStudy(
        studyId: 7,
        name: '',
        studyDate: DateTime(2026, 10, 29),
        category: OtherStudyCategory.other,
      ),
      throwsA(
        isA<OtherStudyValidationException>().having(
          (error) => error.fieldErrors['name'],
          'name error',
          'El nombre es obligatorio.',
        ),
      ),
    );
  });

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

  test('preserves status and contract code from failed updates', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'code': 'PERIOD_NOT_FOUND',
            'message': 'No se encontró el período.',
            'fieldErrors': <String, String>{},
          }),
          404,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      ),
    );
    await expectLater(
      client.updatePeriodEnd(12, DateTime(2026, 1, 1)),
      throwsA(
        isA<CiclaApiException>()
            .having((error) => error.errorCode, 'errorCode', 'PERIOD_NOT_FOUND')
            .having((error) => error.statusCode, 'statusCode', 404)
            .having(
              (error) => error.message,
              'message',
              'No se encontró el período.',
            ),
      ),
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

  test(
    'loads pending analyses with extraction issues and numeric bounds',
    () async {
      final client = CiclaApiClient(
        config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
        httpClient: MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.path, '/api/analyses');
          expect(request.url.queryParameters['status'], 'PENDING_REVIEW');
          return http.Response(
            jsonEncode([
              {
                'id': 37,
                'status': 'PENDING_REVIEW',
                'extractionStatus': 'PARTIAL',
                'analysisDate': null,
                'document': {
                  'id': 81,
                  'fileName': 'pendiente.pdf',
                  'contentType': 'application/pdf',
                  'sizeBytes': 1200,
                },
                'results': [
                  {
                    'id': 501,
                    'originalName': 'Anticuerpos',
                    'value': '< 5',
                    'valueType': 'NUMERIC_BOUND',
                    'unit': null,
                    'referenceRange': null,
                    'classification': 'UNCLASSIFIED',
                  },
                ],
                'extractionIssues': [
                  {
                    'resultId': 501,
                    'field': 'unit',
                    'code': 'UNIT_NOT_EXTRACTED',
                    'message': 'Revisá la unidad.',
                  },
                ],
              },
            ]),
            200,
          );
        }),
      );

      final analyses = await client.getPendingBloodAnalyses();

      expect(analyses.single.status, 'PENDING_REVIEW');
      expect(analyses.single.results.single.valueType, 'NUMERIC_BOUND');
      expect(analyses.single.extractionIssues.single.resultId, 501);
      expect(
        analyses.single.extractionIssues.single.code,
        'UNIT_NOT_EXTRACTED',
      );
    },
  );

  test('updates a pending analysis with the reviewed draft', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((request) async {
        expect(request.method, 'PATCH');
        expect(request.url.path, '/api/analyses/37');
        expect(request.headers['Authorization'], 'Bearer test-token');
        expect(jsonDecode(request.body), {
          'version': 4,
          'analysisDate': '2026-10-11',
          'results': [
            {
              'id': 501,
              'originalName': 'Anticuerpos',
              'value': '< 5',
              'unit': 'UI/mL',
              'referenceRange': {
                'minimum': null,
                'maximum': '5',
                'originalText': '< 5',
              },
              'classification': 'UNCLASSIFIED',
            },
          ],
        });
        return http.Response(
          jsonEncode({
            'id': 37,
            'version': 5,
            'status': 'PENDING_REVIEW',
            'extractionStatus': 'PARTIAL',
            'analysisDate': '2026-10-11',
            'document': {
              'id': 81,
              'fileName': 'pendiente.pdf',
              'contentType': 'application/pdf',
              'sizeBytes': 1200,
            },
            'results': [
              {
                'id': 601,
                'originalName': 'Anticuerpos',
                'value': '< 5',
                'valueType': 'NUMERIC_BOUND',
                'unit': 'UI/mL',
                'referenceRange': {
                  'minimum': null,
                  'maximum': '5',
                  'originalText': '< 5',
                  'minimumInclusive': null,
                  'maximumInclusive': false,
                },
                'classification': 'UNCLASSIFIED',
              },
            ],
            'extractionIssues': <Object>[],
          }),
          200,
        );
      }),
    )..setAccessToken('test-token');

    final updated = await client.updatePendingBloodAnalysis(
      analysisId: 37,
      version: 4,
      analysisDate: DateTime(2026, 10, 11),
      results: const [
        BloodAnalysisResultUpdate(
          id: 501,
          originalName: 'Anticuerpos',
          value: '< 5',
          valueType: null,
          unit: 'UI/mL',
          referenceRange: BloodAnalysisReferenceRange(
            minimum: null,
            maximum: '5',
            originalText: '< 5',
          ),
          classification: 'UNCLASSIFIED',
        ),
      ],
    );

    expect(updated.analysisDate, '2026-10-11');
    expect(updated.version, 5);
    expect(updated.results.single.valueType, 'NUMERIC_BOUND');
    expect(updated.results.single.referenceRange?.maximumInclusive, isFalse);
    expect(updated.extractionIssues, isEmpty);
  });

  test('preserves blood analysis validation errors by result field', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'code': 'VALIDATION_ERROR',
            'message': 'Revisá los resultados del análisis.',
            'fieldErrors': {
              'results[0].value': 'Este resultado requiere un valor numérico.',
            },
          }),
          400,
        ),
      ),
    )..setAccessToken('test-token');

    await expectLater(
      client.updatePendingBloodAnalysis(
        analysisId: 37,
        version: 4,
        analysisDate: DateTime(2026, 10, 11),
        results: const [
          BloodAnalysisResultUpdate(
            id: 501,
            originalName: 'Glucosa',
            value: 'hola',
            valueType: 'NUMERIC',
            unit: 'mg/dL',
            referenceRange: null,
            classification: 'UNCLASSIFIED',
          ),
        ],
      ),
      throwsA(
        isA<BloodAnalysisApiException>()
            .having((error) => error.code, 'code', 'VALIDATION_ERROR')
            .having(
              (error) => error.fieldErrors['results[0].value'],
              'field error',
              'Este resultado requiere un valor numérico.',
            ),
      ),
    );
  });

  test(
    'reports an analysis version conflict with the backend message',
    () async {
      final client = CiclaApiClient(
        config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'code': 'STALE_ANALYSIS_VERSION',
              'message': 'El análisis cambió desde que lo abriste. Volvé a cargarlo antes de guardar.',
            }),
            409,
          ),
        ),
      )..setAccessToken('test-token');

      await expectLater(
        client.updatePendingBloodAnalysis(
          analysisId: 37,
          version: 2,
          analysisDate: null,
          results: const [],
        ),
        throwsA(
          isA<BloodAnalysisApiException>()
              .having((error) => error.code, 'code', 'STALE_ANALYSIS_VERSION')
              .having(
                (error) => error.message,
                'message',
                'El análisis cambió desde que lo abriste. Volvé a cargarlo antes de guardar.',
              ),
        ),
      );
    },
  );

  test('updates a confirmed analysis with its corrected data', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((request) async {
        expect(request.method, 'PATCH');
        expect(request.url.path, '/api/analyses/47');
        expect(request.headers['Authorization'], 'Bearer test-token');
        expect(jsonDecode(request.body), {
          'version': 6,
          'analysisDate': '2026-10-12',
          'results': [
            {
              'id': 501,
              'originalName': 'Glucosa',
              'value': '105',
              'valueType': 'NUMERIC',
              'unit': 'mg/dL',
              'referenceRange': null,
              'classification': 'UNCLASSIFIED',
            },
          ],
        });
        return http.Response(
          jsonEncode({
            'id': 47,
            'version': 7,
            'status': 'CONFIRMED',
            'extractionStatus': 'COMPLETED',
            'analysisDate': '2026-10-12',
            'document': {
              'id': 81,
              'fileName': 'confirmado.pdf',
              'contentType': 'application/pdf',
              'sizeBytes': 1200,
            },
            'results': [
              {
                'id': 501,
                'originalName': 'Glucosa',
                'value': '105',
                'valueType': 'NUMERIC',
                'unit': 'mg/dL',
                'referenceRange': null,
                'classification': 'ABOVE_RANGE',
              },
            ],
            'extractionIssues': <Object>[],
          }),
          200,
        );
      }),
    )..setAccessToken('test-token');

    final updated = await client.updateConfirmedBloodAnalysis(
      analysisId: 47,
      version: 6,
      analysisDate: DateTime(2026, 10, 12),
      results: const [
        BloodAnalysisResultUpdate(
          id: 501,
          originalName: 'Glucosa',
          value: '105',
          valueType: 'NUMERIC',
          unit: 'mg/dL',
          referenceRange: null,
          classification: 'UNCLASSIFIED',
        ),
      ],
    );

    expect(updated.status, 'CONFIRMED');
    expect(updated.version, 7);
    expect(updated.results.single.classification, 'ABOVE_RANGE');
  });

  test(
    'confirms an authenticated blood analysis with its reviewed data',
    () async {
      final client = CiclaApiClient(
        config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
        httpClient: MockClient((request) async {
          expect(request.method, 'PUT');
          expect(request.url.path, '/api/analyses/37/confirmation');
          expect(request.headers['Authorization'], 'Bearer test-token');
          expect(request.headers['Content-Type'], contains('application/json'));
          expect(jsonDecode(request.body), {
            'version': 8,
            'analysisDate': '2026-10-11',
            'results': [
              {
                'id': 501,
                'originalName': 'Glucosa',
                'value': '92',
                'valueType': 'NUMERIC',
                'unit': 'mg/dL',
                'referenceRange': {
                  'minimum': '70',
                  'maximum': '99',
                  'originalText': '70-99',
                },
                'classification': 'UNCLASSIFIED',
              },
            ],
          });
          return http.Response(
            jsonEncode({
              'id': 37,
              'version': 9,
              'status': 'CONFIRMED',
              'extractionStatus': 'COMPLETED',
              'analysisDate': '2026-10-11',
              'document': {
                'id': 81,
                'fileName': 'laboratorio.pdf',
                'contentType': 'application/pdf',
                'sizeBytes': 3148,
              },
              'results': [
                {
                  'id': 501,
                  'originalName': 'Glucosa',
                  'value': '92',
                  'valueType': 'NUMERIC',
                  'unit': 'mg/dL',
                  'referenceRange': {
                    'minimum': '70',
                    'maximum': '99',
                    'originalText': '70-99',
                  },
                  'classification': 'UNCLASSIFIED',
                },
              ],
              'extractionIssues': <Object>[],
            }),
            200,
          );
        }),
      )..setAccessToken('test-token');

      final confirmed = await client.confirmBloodAnalysis(
        analysisId: 37,
        version: 8,
        analysisDate: DateTime(2026, 10, 11),
        results: const [
          BloodAnalysisResultUpdate(
            id: 501,
            originalName: 'Glucosa',
            value: '92',
            valueType: 'NUMERIC',
            unit: 'mg/dL',
            referenceRange: BloodAnalysisReferenceRange(
              minimum: '70',
              maximum: '99',
              originalText: '70-99',
            ),
            classification: 'UNCLASSIFIED',
          ),
        ],
      );

      expect(confirmed.status, 'CONFIRMED');
      expect(confirmed.version, 9);
      expect(confirmed.analysisDate, '2026-10-11');
    },
  );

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

  test('deletes an authenticated blood analysis', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((request) async {
        expect(request.method, 'DELETE');
        expect(request.url.path, '/api/analyses/47');
        expect(request.headers['Authorization'], 'Bearer test-token');
        return http.Response('', 204);
      }),
    )..setAccessToken('test-token');

    await client.deleteBloodAnalysis(47);
  });

  test('reports a failed blood analysis deletion', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((_) async => http.Response('Not found', 404)),
    );

    expect(client.deleteBloodAnalysis(99), throwsA(isA<CiclaApiException>()));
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

  test('atomically replaces periods with inclusive ranges', () async {
    final client = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((request) async {
        expect(request.method, 'PUT');
        expect(request.url.path, '/api/periods');
        expect(jsonDecode(request.body), {
          'periods': [
            {'startDate': '2026-10-01', 'endDate': '2026-10-08'},
          ],
        });
        return http.Response(
          '[{"id":12,"patientId":1,"startDate":"2026-10-01","durationDays":8,"endDate":"2026-10-08"}]',
          200,
        );
      }),
    );

    final periods = await client.replacePeriods([
      PeriodDateRange(start: DateTime(2026, 10, 1), end: DateTime(2026, 10, 8)),
    ]);

    expect(periods.single.id, 12);
    expect(periods.single.durationDays, 8);
  });

  group('uploadBloodAnalysis', () {
    final pdf = Uint8List.fromList(utf8.encode('%PDF-1.7 contenido'));
    const key = '5b0f1c3e-8a52-4d7e-9a8c-2f2e6f1d9a10';

    CiclaApiClient uploadClient(MockClientHandler handler) => CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient(handler),
    )..setAccessToken('test-token');

    test(
      'sends the PDF as multipart with session and idempotency key',
      () async {
        final client = uploadClient((request) async {
          expect(request.method, 'POST');
          expect(request.url.path, '/api/analyses');
          expect(request.headers['Authorization'], 'Bearer test-token');
          expect(request.headers['Idempotency-Key'], key);
          expect(
            request.headers['Content-Type'],
            startsWith('multipart/form-data'),
          );
          final body = latin1.decode(request.bodyBytes);
          expect(body, contains('name="document"; filename="laboratorio.pdf"'));
          expect(body, contains('content-type: application/pdf'));
          expect(body, contains('%PDF-1.7 contenido'));
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'id': 37,
                'status': 'PENDING_REVIEW',
                'extractionStatus': 'FAILED',
                'analysisDate': null,
                'document': {
                  'id': 81,
                  'fileName': 'laboratorio.pdf',
                  'contentType': 'application/pdf',
                  'sizeBytes': pdf.length,
                },
                'results': [],
                'extractionIssues': [],
              }),
            ),
            201,
            headers: {'content-type': 'application/json'},
          );
        });

        final analysis = await client.uploadBloodAnalysis(
          bytes: pdf,
          fileName: 'laboratorio.pdf',
          idempotencyKey: key,
        );

        expect(analysis.id, 37);
        expect(analysis.status, 'PENDING_REVIEW');
        expect(analysis.document.fileName, 'laboratorio.pdf');
        expect(analysis.results, isEmpty);
      },
    );

    test(
      'document errors keep the contract code and are not retryable',
      () async {
        final client = uploadClient(
          (_) async => http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'code': 'PASSWORD_PROTECTED_PDF',
                'message': 'El PDF está protegido con contraseña.',
                'fieldErrors': {},
              }),
            ),
            422,
            headers: {'content-type': 'application/json'},
          ),
        );

        await expectLater(
          client.uploadBloodAnalysis(
            bytes: pdf,
            fileName: 'a.pdf',
            idempotencyKey: key,
          ),
          throwsA(
            isA<AnalysisUploadException>()
                .having((error) => error.code, 'code', 'PASSWORD_PROTECTED_PDF')
                .having(
                  (error) => error.message,
                  'message',
                  'El PDF está protegido con contraseña.',
                )
                .having((error) => error.retryable, 'retryable', isFalse),
          ),
        );
      },
    );

    test('server and connection failures can be retried', () async {
      final unavailable = uploadClient((_) async => http.Response('', 503));
      await expectLater(
        unavailable.uploadBloodAnalysis(
          bytes: pdf,
          fileName: 'a.pdf',
          idempotencyKey: key,
        ),
        throwsA(
          isA<AnalysisUploadException>().having(
            (e) => e.retryable,
            'retryable',
            isTrue,
          ),
        ),
      );

      final offline = uploadClient(
        (_) async => throw http.ClientException('offline'),
      );
      await expectLater(
        offline.uploadBloodAnalysis(
          bytes: pdf,
          fileName: 'a.pdf',
          idempotencyKey: key,
        ),
        throwsA(
          isA<AnalysisUploadException>()
              .having((e) => e.retryable, 'retryable', isTrue)
              .having((e) => e.code, 'code', isNull),
        ),
      );
    });

    test(
      'expired session ends the session instead of reporting an upload error',
      () async {
        var expired = false;
        final client = uploadClient((_) async => http.Response('', 401))
          ..onSessionExpired = () => expired = true;

        await expectLater(
          client.uploadBloodAnalysis(
            bytes: pdf,
            fileName: 'a.pdf',
            idempotencyKey: key,
          ),
          throwsA(isA<SessionExpiredException>()),
        );
        expect(expired, isTrue);
      },
    );
  });
}
