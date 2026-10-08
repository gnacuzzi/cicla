import 'package:flutter/material.dart';
import 'package:cicla_mobile/src/dev_diagnostics/dev_diagnostics_screen.dart';
import 'package:cicla_mobile/src/theme/cicla_theme.dart';
import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows backend diagnostic result', (tester) async {
    await tester.pumpWidget(
      _diagnosticApp(
        config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
        apiClient: _SuccessfulApiClient(),
      ),
    );

    await tester.pump();

    expect(find.text('Cicla'), findsOneWidget);
    expect(find.text('Diagnóstico de desarrollo'), findsOneWidget);
    expect(find.text('Backend conectado'), findsOneWidget);
    expect(find.textContaining('Base de datos: UP'), findsOneWidget);
    expect(find.text('Registrar inicio de período'), findsOneWidget);
  });

  testWidgets('shows database warning when backend returns health down', (
    tester,
  ) async {
    await tester.pumpWidget(
      _diagnosticApp(
        config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
        apiClient: _DatabaseDownApiClient(),
      ),
    );

    await tester.pump();

    expect(find.text('Backend conectado, DB con problema'), findsOneWidget);
    expect(find.textContaining('Aplicación: UP'), findsOneWidget);
    expect(find.textContaining('Base de datos: DOWN'), findsOneWidget);
  });

  testWidgets('saves selected period start date', (tester) async {
    await tester.pumpWidget(
      _diagnosticApp(
        config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
        apiClient: _SuccessfulApiClient(),
      ),
    );

    await tester.pump();
    await tester.ensureVisible(find.text('Guardar período'));
    await tester.tap(find.text('Guardar período'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Período guardado: 2026-10-07'), findsOneWidget);
  });

  testWidgets('shows period registration error', (tester) async {
    await tester.pumpWidget(
      _diagnosticApp(
        config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
        apiClient: _PeriodErrorApiClient(),
      ),
    );

    await tester.pump();
    await tester.ensureVisible(find.text('Guardar período'));
    await tester.tap(find.text('Guardar período'));
    await tester.pump();
    await tester.pump();

    expect(find.text('No se pudo guardar el período'), findsOneWidget);
  });
}

Widget _diagnosticApp({
  required AppConfig config,
  required CiclaApiClient apiClient,
}) => MaterialApp(
  theme: buildCiclaTheme(),
  home: DevDiagnosticsScreen(config: config, apiClient: apiClient),
);

class _SuccessfulApiClient extends CiclaApiClient {
  _SuccessfulApiClient()
    : super(config: const AppConfig(apiBaseUrl: 'http://localhost:8080'));

  @override
  Future<BackendHealth> getHealth() async {
    return const BackendHealth(status: 'UP', application: 'UP', database: 'UP');
  }

  @override
  Future<PeriodRegistration> createPeriod(DateTime startDate) async {
    return const PeriodRegistration(
      id: 12,
      patientId: 1,
      startDate: '2026-10-07',
    );
  }
}

class _DatabaseDownApiClient extends CiclaApiClient {
  _DatabaseDownApiClient()
    : super(config: const AppConfig(apiBaseUrl: 'http://localhost:8080'));

  @override
  Future<BackendHealth> getHealth() async {
    return const BackendHealth(
      status: 'DOWN',
      application: 'UP',
      database: 'DOWN',
    );
  }
}

class _PeriodErrorApiClient extends CiclaApiClient {
  _PeriodErrorApiClient()
    : super(config: const AppConfig(apiBaseUrl: 'http://localhost:8080'));

  @override
  Future<BackendHealth> getHealth() async {
    return const BackendHealth(status: 'UP', application: 'UP', database: 'UP');
  }

  @override
  Future<PeriodRegistration> createPeriod(DateTime startDate) async {
    throw const CiclaApiException('Period registration failed');
  }
}
