import 'dart:convert';

import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const config = AppConfig(apiBaseUrl: 'http://localhost:8080');

void main() {
  test('API reads the cycle summary calculated by the backend', () async {
    final api = CiclaApiClient(
      config: config,
      httpClient: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/cycles/summary');
        expect(request.headers['Authorization'], 'Bearer token');
        return http.Response(
          jsonEncode({
            'phase': 'MENSTRUATION',
            'currentCycleStartDate': '2026-10-20',
            'currentPeriodEndDate': '2026-10-24',
            'currentCycleDay': 2,
            'averageCycleDays': 29,
            'lastCycleDays': 28,
          }),
          200,
        );
      }),
    )..setAccessToken('token');

    final summary = await api.getCycleSummary();

    expect(summary.phase, 'MENSTRUATION');
    expect(summary.currentCycleStart, DateTime(2026, 10, 20));
    expect(summary.currentPeriodEnd, DateTime(2026, 10, 24));
    expect(summary.currentCycleDay, 2);
    expect(summary.averageCycleDays, 29);
    expect(summary.lastCycleDays, 28);
  });

  test('API uses authenticated recent cycles endpoint and preserves server ranges and order', () async {
    final api = CiclaApiClient(
      config: config,
      httpClient: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/cycles/recent');
        expect(request.url.queryParameters, isEmpty);
        expect(request.headers['Authorization'], 'Bearer token');
        return http.Response(
          jsonEncode([
            {'startDate': '2026-09-01', 'endDate': '2026-09-30'},
            {'startDate': '2026-08-01', 'endDate': '2026-08-31'},
          ]),
          200,
        );
      }),
    )..setAccessToken('token');
    final cycles = await api.getRecentCompletedCycles();
    expect(cycles.map((cycle) => cycle.startDate), [
      '2026-09-01',
      '2026-08-01',
    ]);
    expect(cycles.first.start, DateTime(2026, 9, 1));
    expect(cycles.first.end, DateTime(2026, 9, 30));
  });

  test(
    'API distinguishes empty data, request failures and expired sessions',
    () async {
      for (final status in [200, 404, 500, 401]) {
        var expirations = 0;
        final api = CiclaApiClient(
          config: config,
          httpClient: MockClient(
            (_) async => http.Response(status == 200 ? '[]' : '', status),
          ),
        )..setAccessToken('token');
        api.onSessionExpired = () => expirations++;
        if (status == 200) {
          expect(await api.getRecentCompletedCycles(), isEmpty);
        } else {
          await expectLater(
            api.getRecentCompletedCycles(),
            throwsA(isA<CiclaApiException>()),
          );
        }
        expect(expirations, status == 401 ? 1 : 0);
      }
    },
  );
}
