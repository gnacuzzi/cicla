import 'package:flutter/material.dart';

import 'src/api/cicla_api_client.dart';
import 'src/config/app_config.dart';
import 'src/dev_diagnostics/dev_diagnostics_screen.dart';

void main() {
  runApp(CiclaApp(config: AppConfig.fromEnvironment()));
}

class CiclaApp extends StatelessWidget {
  const CiclaApp({super.key, required this.config, this.apiClient});

  final AppConfig config;
  final CiclaApiClient? apiClient;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFFC02B68),
      brightness: Brightness.light,
    );

    return MaterialApp(
      title: 'Cicla',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: colorScheme,
        scaffoldBackgroundColor: const Color(0xFFFFF7FA),
        appBarTheme: AppBarTheme(
          backgroundColor: colorScheme.surface,
          foregroundColor: colorScheme.onSurface,
          centerTitle: false,
        ),
        useMaterial3: true,
      ),
      home: DevDiagnosticsScreen(
        config: config,
        apiClient: apiClient ?? CiclaApiClient(config: config),
      ),
    );
  }
}
