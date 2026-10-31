import 'dart:convert';
import 'dart:typed_data';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final pdf = Uint8List.fromList(utf8.encode('%PDF-1.7 contenido'));
  CiclaApiClient client(MockClientHandler handler) => CiclaApiClient(
    config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
    httpClient: MockClient(handler),
  )..setAccessToken('test-token');

  test('deletes only the requested study with authentication', () async {
    final api = client((request) async {
      expect(request.method, 'DELETE');
      expect(request.url.path, '/api/other-studies/5');
      expect(request.headers['Authorization'], 'Bearer test-token');
      return http.Response('', 204);
    });
    await api.deleteOtherStudy(5);
  });

  test(
    'delete retry accepts an already absent study but rejects server failures',
    () async {
      await client((_) async => http.Response('', 404)).deleteOtherStudy(5);
      await expectLater(
        client((_) async => http.Response('', 500)).deleteOtherStudy(5),
        throwsA(isA<CiclaApiException>()),
      );
      await expectLater(
        client((_) async => http.Response('', 401)).deleteOtherStudy(5),
        throwsA(isA<SessionExpiredException>()),
      );
    },
  );

  test('missing original document has a specific error and requires authentication', () async {
    final api = client((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/other-studies/5/document');
      expect(request.headers['Authorization'], 'Bearer test-token');
      return http.Response('{"code":"STUDY_NOT_FOUND"}', 404);
    });
    await expectLater(
      api.getOtherStudyDocument(5),
      throwsA(isA<OtherStudyNotFoundException>()),
    );
  });

  test(
    'duplicate study name is distinguished from connection failures',
    () async {
      final api = client(
        (_) async => http.Response(
          jsonEncode({
            'code': 'STUDY_NAME_ALREADY_EXISTS',
            'message': 'Ya existe',
            'fieldErrors': {'name': 'Ya existe'},
          }),
          409,
        ),
      );
      await expectLater(
        api.updateOtherStudy(
          studyId: 5,
          name: 'Mamo',
          studyDate: DateTime(2026, 10, 10),
          category: OtherStudyCategory.mammography,
        ),
        throwsA(isA<DuplicateStudyNameException>()),
      );
    },
  );

  test(
    'edits only metadata with authenticated PATCH and reads UTF-8 response',
    () async {
      final api = client((request) async {
        expect(request.method, 'PATCH');
        expect(request.url.path, '/api/other-studies/5');
        expect(request.headers['Authorization'], 'Bearer test-token');
        expect(jsonDecode(request.body), {
          'name': 'Ecografía de control',
          'studyDate': '2026-10-10',
          'category': 'ULTRASOUND',
        });
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'id': 5,
              'name': 'Ecografía de control',
              'createdAt': '2026-10-23T12:00:00Z',
              'studyDate': '2026-10-10',
              'category': 'ULTRASOUND',
              'document': {
                'id': 9,
                'fileName': 'original.pdf',
                'contentType': 'application/pdf',
                'sizeBytes': 8,
              },
            }),
          ),
          200,
        );
      });
      final edited = await api.updateOtherStudy(
        studyId: 5,
        name: '  Ecografía de control  ',
        studyDate: DateTime(2026, 10, 10),
        category: OtherStudyCategory.ultrasound,
      );
      expect(edited.name, 'Ecografía de control');
      expect(edited.document.fileName, 'original.pdf');
    },
  );

  for (final statusCode in [400, 404, 500, 401]) {
    test('editing handles HTTP $statusCode', () async {
      final api = client((_) async => http.Response('', statusCode));
      await expectLater(
        api.updateOtherStudy(
          studyId: 5,
          name: 'Control',
          studyDate: DateTime(2026, 10, 10),
          category: OtherStudyCategory.ultrasound,
        ),
        throwsA(
          statusCode == 404
              ? isA<OtherStudyNotFoundException>()
              : statusCode == 401
              ? isA<SessionExpiredException>()
              : isA<CiclaApiException>(),
        ),
      );
    });
  }

  test('legacy study has no invented date or category', () {
    final study = OtherStudy.fromJson({
      'id': 5,
      'name': 'legacy.pdf',
      'createdAt': '2026-10-23T12:00:00Z',
      'document': {
        'id': 9,
        'fileName': 'legacy.pdf',
        'contentType': 'application/pdf',
        'sizeBytes': 8,
      },
      'studyDate': null,
      'category': null,
    });
    expect(study.studyDate, isNull);
    expect(study.category, isNull);
  });

  test('lists session studies and downloads original bytes', () async {
    final api = client((request) async {
      expect(request.headers['Authorization'], 'Bearer test-token');
      expect(request.method, 'GET');
      if (request.url.path == '/api/other-studies/5/document') {
        return http.Response.bytes(
          pdf,
          200,
          headers: {'content-type': 'application/pdf'},
        );
      }
      expect(request.url.path, '/api/other-studies');
      return http.Response.bytes(
        utf8.encode(
          jsonEncode([
            {
              'id': 5,
              'name': 'Ecografía.pdf',
              'createdAt': '2026-10-23T12:00:00Z',
              'studyDate': '2026-10-10',
              'category': 'ULTRASOUND',
              'document': {
                'id': 9,
                'fileName': 'Ecografía.pdf',
                'contentType': 'application/pdf',
                'sizeBytes': pdf.length,
              },
            },
          ]),
        ),
        200,
      );
    });
    expect((await api.getOtherStudies()).single.name, 'Ecografía.pdf');
    expect(await api.getOtherStudyDocument(5), pdf);
  });

  test(
    'uploads other study with session and key and reads UTF-8 response',
    () async {
      final api = client((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/other-studies');
        expect(request.headers['Authorization'], 'Bearer test-token');
        expect(request.headers['Idempotency-Key'], 'same-key');
        final multipartBody = latin1.decode(request.bodyBytes);
        expect(multipartBody, contains('name="studyDate"\r\n\r\n2026-10-10'));
        expect(multipartBody, contains('name="category"\r\n\r\nULTRASOUND'));
        expect(
          latin1.decode(request.bodyBytes),
          contains('name="document"; filename="eco.pdf"'),
        );
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'id': 5,
              'name': 'Ecografía.pdf',
              'createdAt': '2026-10-23T12:00:00Z',
              'studyDate': '2026-10-10',
              'category': 'ULTRASOUND',
              'document': {
                'id': 9,
                'fileName': 'Ecografía.pdf',
                'contentType': 'application/pdf',
                'sizeBytes': pdf.length,
              },
            }),
          ),
          201,
        );
      });
      final study = await api.uploadOtherStudy(
        bytes: pdf,
        fileName: 'eco.pdf',
        idempotencyKey: 'same-key',
        studyDate: DateTime(2026, 10, 10),
        category: OtherStudyCategory.ultrasound,
      );
      expect(study.id, 5);
      expect(study.studyDate, DateTime(2026, 10, 10));
      expect(study.category, OtherStudyCategory.ultrasound);
      expect(study.name, 'Ecografía.pdf');
      expect(study.document.sizeBytes, pdf.length);
      expect(study.createdAt, DateTime.utc(2026, 10, 23, 12));
    },
  );

  for (final statusCode in [400, 409, 413, 415, 422, 503]) {
    test('other study upload maps HTTP $statusCode errors', () async {
      final api = client(
        (_) async => http.Response(
          jsonEncode({'code': 'ERROR', 'message': 'Error'}),
          statusCode,
        ),
      );
      await expectLater(
        api.uploadOtherStudy(
          bytes: pdf,
          fileName: 'eco.pdf',
          idempotencyKey: 'key',
          studyDate: DateTime(2026, 10, 10),
          category: OtherStudyCategory.ultrasound,
        ),
        throwsA(
          isA<AnalysisUploadException>().having(
            (e) => e.retryable,
            'retryable',
            statusCode == 503,
          ),
        ),
      );
    });
  }

  for (final blood in [true, false]) {
    test(
      'processing limit is a definitive HTTP 422 rejection for ${blood ? 'blood' : 'other'} upload',
      () async {
        final api = client(
          (_) async => http.Response(
            jsonEncode({
              'code': 'PDF_PROCESSING_LIMIT_EXCEEDED',
              'message': 'El PDF supera los límites de procesamiento.',
              'fieldErrors': <String, String>{},
            }),
            422,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ),
        );
        final request = blood
            ? api.uploadBloodAnalysis(
                bytes: pdf,
                fileName: 'synthetic.pdf',
                idempotencyKey: 'key',
              )
            : api.uploadOtherStudy(
                bytes: pdf,
                fileName: 'synthetic.pdf',
                idempotencyKey: 'key',
                studyDate: DateTime(2026, 10, 10),
                category: OtherStudyCategory.ultrasound,
              );
        await expectLater(
          request,
          throwsA(
            isA<AnalysisUploadException>()
                .having(
                  (error) => error.code,
                  'code',
                  'PDF_PROCESSING_LIMIT_EXCEEDED',
                )
                .having((error) => error.retryable, 'retryable', false),
          ),
        );
      },
    );
  }

  for (final blood in [true, false]) {
    for (final code in [
      'PDF_PROCESSING_BUSY',
      'PDF_PROCESSING_TIMEOUT',
      'PDF_PROCESSING_UNAVAILABLE',
    ]) {
      test('$code preserves retryable response for blood=$blood', () async {
        final api = client(
          (_) async => http.Response(
            jsonEncode({
              'code': code,
              'message': 'Reintentá esta carga.',
              'fieldErrors': {},
            }),
            code == 'PDF_PROCESSING_TIMEOUT' ? 504 : 503,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ),
        );
        final request = blood
            ? api.uploadBloodAnalysis(
                bytes: pdf,
                fileName: 'synthetic.pdf',
                idempotencyKey: 'same-key',
              )
            : api.uploadOtherStudy(
                bytes: pdf,
                fileName: 'synthetic.pdf',
                idempotencyKey: 'same-key',
                studyDate: DateTime(2026, 10, 10),
                category: OtherStudyCategory.ultrasound,
              );
        await expectLater(
          request,
          throwsA(
            isA<AnalysisUploadException>()
                .having((e) => e.code, 'code', code)
                .having((e) => e.message, 'message', 'Reintentá esta carga.')
                .having((e) => e.retryable, 'retryable', true),
          ),
        );
      });
    }
  }

  test('other study upload expires session on HTTP 401', () async {
    final api = client((_) async => http.Response('', 401));
    await expectLater(
      api.uploadOtherStudy(
        bytes: pdf,
        fileName: 'eco.pdf',
        idempotencyKey: 'key',
        studyDate: DateTime(2026, 10, 10),
        category: OtherStudyCategory.ultrasound,
      ),
      throwsA(isA<SessionExpiredException>()),
    );
  });

  test('other study connection failures allow retry', () async {
    final api = client((_) async => throw http.ClientException('offline'));
    await expectLater(
      api.uploadOtherStudy(
        bytes: pdf,
        fileName: 'eco.pdf',
        idempotencyKey: 'key',
        studyDate: DateTime(2026, 10, 10),
        category: OtherStudyCategory.ultrasound,
      ),
      throwsA(
        isA<AnalysisUploadException>().having(
          (e) => e.retryable,
          'retryable',
          true,
        ),
      ),
    );
  });
}
