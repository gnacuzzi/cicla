import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  final pdf = Uint8List.fromList(utf8.encode('%PDF-1.7 synthetic'));
  const timeout = Duration(milliseconds: 80);

  CiclaApiClient api(
    _ControlledClient client, {
    Duration uploadTimeout = timeout,
  }) => CiclaApiClient(
    config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
    httpClient: client,
    documentUploadTimeout: uploadTimeout,
  )..setAccessToken('test-token');

  Future<BloodAnalysis> upload(
    CiclaApiClient client, {
    String key = 'same-key',
  }) => client.uploadBloodAnalysis(
    bytes: pdf,
    fileName: 'synthetic.pdf',
    idempotencyKey: key,
  );

  test(
    'aborts when response headers do not arrive before the deadline',
    () async {
      final aborted = Completer<void>();
      final client = _ControlledClient((request) async {
        await request.finalize().drain<void>();
        await _abortTrigger(request);
        aborted.complete();
        throw http.RequestAbortedException(request.url);
      });

      await expectLater(upload(api(client)), throwsA(_connectionFailure));

      await aborted.future;
      expect(client.closed, isFalse);
    },
  );

  test('deadline includes a response body that never starts', () async {
    final controller = StreamController<List<int>>();
    final aborted = Completer<void>();
    final client = _ControlledClient((request) async {
      unawaited(
        _abortTrigger(request).then((_) async {
          aborted.complete();
          controller.addError(http.RequestAbortedException(request.url));
          await controller.close();
        }),
      );
      return http.StreamedResponse(controller.stream, 201);
    });

    await expectLater(upload(api(client)), throwsA(_connectionFailure));

    await aborted.future;
    expect(client.closed, isFalse);
  });

  test('deadline includes a partially received response body', () async {
    final controller = StreamController<List<int>>();
    final client = _ControlledClient((request) async {
      controller.add(utf8.encode('{"id":'));
      unawaited(
        _abortTrigger(request).then((_) async {
          controller.addError(http.RequestAbortedException(request.url));
          await controller.close();
        }),
      );
      return http.StreamedResponse(controller.stream, 201);
    });

    await expectLater(upload(api(client)), throwsA(_connectionFailure));
  });

  test('a complete response inside the shared deadline succeeds', () async {
    final client = _ControlledClient((request) async {
      await Future<void>.delayed(const Duration(milliseconds: 150));
      return _bloodResponse(pdf.length);
    });

    final analysis = await upload(
      api(client, uploadTimeout: const Duration(milliseconds: 200)),
    );

    expect(analysis.id, 37);
    expect(client.closed, isFalse);
  });

  test(
    'a response stream error remains a retryable connection failure',
    () async {
      final client = _ControlledClient(
        (_) async => http.StreamedResponse(
          Stream<List<int>>.error(http.ClientException('broken body')),
          201,
        ),
      );

      await expectLater(upload(api(client)), throwsA(_connectionFailure));
    },
  );

  test('a response from an earlier session is discarded', () async {
    final sent = Completer<void>();
    final body = Completer<List<int>>();
    final client = _ControlledClient((_) async {
      sent.complete();
      return http.StreamedResponse(body.future.asStream(), 201);
    });
    final clientApi = api(
      client,
      uploadTimeout: const Duration(milliseconds: 200),
    );

    final pending = upload(clientApi);
    await sent.future;
    clientApi.setAccessToken('new-token');
    body.complete(_bloodBody(pdf.length));

    await expectLater(pending, throwsA(isA<SessionExpiredException>()));
  });

  test(
    'one timed-out upload does not close or break a concurrent upload',
    () async {
      final client = _ControlledClient((request) async {
        if (request.headers['Idempotency-Key'] == 'slow') {
          await _abortTrigger(request);
          throw http.RequestAbortedException(request.url);
        }
        return _bloodResponse(pdf.length);
      });
      final clientApi = api(client);

      final slow = upload(clientApi, key: 'slow');
      final fast = upload(clientApi, key: 'fast');

      expect((await fast).id, 37);
      await expectLater(slow, throwsA(_connectionFailure));
      expect(client.closed, isFalse);
    },
  );

  test(
    'retry keeps the idempotency key and PDF payload after timeout',
    () async {
      var attempts = 0;
      final keys = <String?>[];
      final bodies = <List<int>>[];
      final client = _ControlledClient((request) async {
        attempts++;
        keys.add(request.headers['Idempotency-Key']);
        bodies.add(await request.finalize().toBytes());
        if (attempts == 1) {
          await _abortTrigger(request);
          throw http.RequestAbortedException(request.url);
        }
        return _bloodResponse(pdf.length);
      });
      final clientApi = api(client);

      await expectLater(upload(clientApi), throwsA(_connectionFailure));
      expect((await upload(clientApi)).id, 37);

      expect(keys, ['same-key', 'same-key']);
      for (final body in bodies) {
        expect(latin1.decode(body), contains('%PDF-1.7 synthetic'));
        expect(latin1.decode(body), contains('filename="synthetic.pdf"'));
      }
    },
  );

  test('other-study retries keep date, category, key and PDF', () async {
    var attempts = 0;
    final bodies = <String>[];
    final keys = <String?>[];
    final client = _ControlledClient((request) async {
      attempts++;
      keys.add(request.headers['Idempotency-Key']);
      bodies.add(latin1.decode(await request.finalize().toBytes()));
      if (attempts == 1) {
        await _abortTrigger(request);
        throw http.RequestAbortedException(request.url);
      }
      return _otherStudyResponse(pdf.length);
    });
    final clientApi = api(client);

    Future<OtherStudy> uploadOther() => clientApi.uploadOtherStudy(
      bytes: pdf,
      fileName: 'synthetic.pdf',
      idempotencyKey: 'other-key',
      studyDate: DateTime(2026, 10, 10),
      category: OtherStudyCategory.ultrasound,
    );

    await expectLater(uploadOther(), throwsA(_connectionFailure));
    expect((await uploadOther()).id, 5);

    expect(keys, ['other-key', 'other-key']);
    for (final body in bodies) {
      expect(body, contains('%PDF-1.7 synthetic'));
      expect(body, contains('name="studyDate"\r\n\r\n2026-10-10'));
      expect(body, contains('name="category"\r\n\r\nULTRASOUND'));
    }
  });
}

final _connectionFailure = isA<AnalysisUploadException>()
    .having((error) => error.retryable, 'retryable', isTrue)
    .having((error) => error.code, 'code', isNull);

Future<void> _abortTrigger(http.BaseRequest request) =>
    (request as http.Abortable).abortTrigger!;

http.StreamedResponse _bloodResponse(int size) => http.StreamedResponse(
  Stream.value(_bloodBody(size)),
  201,
  headers: {'content-type': 'application/json'},
);

http.StreamedResponse _otherStudyResponse(int size) => http.StreamedResponse(
  Stream.value(
    utf8.encode(
      jsonEncode({
        'id': 5,
        'name': 'Ecografía.pdf',
        'createdAt': '2026-10-23T12:00:00Z',
        'studyDate': '2026-10-10',
        'category': 'ULTRASOUND',
        'document': {
          'id': 9,
          'fileName': 'synthetic.pdf',
          'contentType': 'application/pdf',
          'sizeBytes': size,
        },
      }),
    ),
  ),
  201,
  headers: {'content-type': 'application/json'},
);

List<int> _bloodBody(int size) => utf8.encode(
  jsonEncode({
    'id': 37,
    'status': 'PENDING_REVIEW',
    'extractionStatus': 'FAILED',
    'analysisDate': null,
    'document': {
      'id': 81,
      'fileName': 'synthetic.pdf',
      'contentType': 'application/pdf',
      'sizeBytes': size,
    },
    'results': [],
    'extractionIssues': [],
  }),
);

final class _ControlledClient extends http.BaseClient {
  _ControlledClient(this.handler);

  final Future<http.StreamedResponse> Function(http.BaseRequest request)
  handler;
  bool closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      handler(request);

  @override
  void close() => closed = true;
}
