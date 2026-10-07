import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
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
}
