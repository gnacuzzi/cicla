import 'dart:convert';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, dynamic> selectionJson({
  int id = 1,
  String code = 'PILL',
  String? name = 'Marca A',
  bool current = true,
}) => {
  'id': id,
  'patientId': 27,
  'methodCode': code,
  'methodDisplayName': code == 'NONE' ? 'Sin método anticonceptivo' : 'Pastillas',
  'methodName': name,
  'methodActive': true,
  'selectedAt': '2026-10-21T12:00:00Z',
  'endedAt': current ? null : '2026-10-22T12:00:00Z',
  'current': current,
};

void main() {
  test('all routes use the session and preserve the API contract', () async {
    final requests = <http.Request>[];
    final api = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((request) async {
        requests.add(request);
        expect(request.headers['Authorization'], 'Bearer token');
        if (request.method == 'PUT') {
          expect(jsonDecode(request.body), {
            'methodCode': 'PILL',
            'methodName': 'Marca A',
          });
          return http.Response(jsonEncode(selectionJson()), 200);
        }
        return switch (request.url.path) {
          '/api/contraception/methods' => http.Response(
            '[{"code":"PILL","displayName":"Pastillas"}]',
            200,
          ),
          '/api/contraception/current' => http.Response('', 204),
          '/api/contraception/history' => http.Response(
            jsonEncode([selectionJson(current: false)]),
            200,
          ),
          _ => throw StateError('Unexpected request'),
        };
      }),
    )..setAccessToken('token');
    expect(
      (await api.getContraceptiveMethods()).single.displayName,
      'Pastillas',
    );
    expect(await api.getCurrentContraceptive(), isNull);
    final previous = (await api.getContraceptiveHistory()).single;
    expect(previous.endedAt, DateTime.utc(2026, 10, 22, 12));
    expect(previous.current, isFalse);
    final saved = await api.selectContraceptive('PILL', 'Marca A');
    expect(saved.id, 1);
    expect(saved.selectedAt, DateTime.utc(2026, 10, 21, 12));
    expect(requests.length, 4);
  });

  test('explicit NONE is a selection with no name', () async {
    final api = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((request) async {
        expect(jsonDecode(request.body), {
          'methodCode': 'NONE',
          'methodName': null,
        });
        return http.Response(
          jsonEncode(selectionJson(code: 'NONE', name: null)),
          200,
        );
      }),
    );
    final saved = await api.selectContraceptive('NONE', null);
    expect(saved.methodCode, 'NONE');
    expect(saved.methodName, isNull);
  });

  for (final status in [400, 404, 500]) {
    test(
      'save error $status keeps the session and exposes field errors when available',
      () async {
        var expired = false;
        final api = CiclaApiClient(
          config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
          httpClient: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'code': status == 404
                    ? 'SELECTION_UNAVAILABLE'
                    : 'VALIDATION_ERROR',
                'message': 'Revisá los datos.',
                'fieldErrors': {'methodName': 'Nombre inválido'},
              }),
              status,
            ),
          ),
        )..setAccessToken('token');
        api.onSessionExpired = () => expired = true;
        await expectLater(
          api.selectContraceptive('PILL', 'Marca A'),
          status == 500
              ? throwsA(isA<CiclaApiException>())
              : throwsA(
                  isA<ContraceptiveApiException>().having(
                    (e) => e.fieldErrors['methodName'],
                    'field error',
                    'Nombre inválido',
                  ),
                ),
        );
        expect(expired, isFalse);
      },
    );
  }

  test('401 expires session on every contraceptive operation', () async {
    var expired = 0;
    final api = CiclaApiClient(
      config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
      httpClient: MockClient((_) async => http.Response('', 401)),
    )..setAccessToken('token');
    api.onSessionExpired = () => expired++;
    await expectLater(
      api.getContraceptiveMethods(),
      throwsA(isA<SessionExpiredException>()),
    );
    await expectLater(
      api.getCurrentContraceptive(),
      throwsA(isA<SessionExpiredException>()),
    );
    await expectLater(
      api.getContraceptiveHistory(),
      throwsA(isA<SessionExpiredException>()),
    );
    await expectLater(
      api.selectContraceptive('NONE', null),
      throwsA(isA<SessionExpiredException>()),
    );
    expect(expired, 4);
  });
}
