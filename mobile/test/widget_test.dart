import 'package:cicla_mobile/main.dart';
import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows backend diagnostic result', (tester) async {
    await tester.pumpWidget(
      CiclaApp(
        config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
        apiClient: _SuccessfulApiClient(),
      ),
    );

    await tester.pump();

    expect(find.text('Cicla'), findsOneWidget);
    expect(find.text('Diagnóstico de desarrollo'), findsOneWidget);
    expect(find.text('Backend conectado'), findsOneWidget);
    expect(find.textContaining('Base de datos: UP'), findsOneWidget);
  });

  testWidgets('shows database warning when backend returns health down', (
    tester,
  ) async {
    await tester.pumpWidget(
      CiclaApp(
        config: const AppConfig(apiBaseUrl: 'http://localhost:8080'),
        apiClient: _DatabaseDownApiClient(),
      ),
    );

    await tester.pump();

    expect(find.text('Backend conectado, DB con problema'), findsOneWidget);
    expect(find.textContaining('Aplicación: UP'), findsOneWidget);
    expect(find.textContaining('Base de datos: DOWN'), findsOneWidget);
  });
}

class _SuccessfulApiClient extends CiclaApiClient {
  _SuccessfulApiClient()
    : super(config: const AppConfig(apiBaseUrl: 'http://localhost:8080'));

  @override
  Future<BackendHealth> getHealth() async {
    return const BackendHealth(status: 'UP', application: 'UP', database: 'UP');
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
