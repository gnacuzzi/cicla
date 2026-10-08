import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'src/api/cicla_api_client.dart';
import 'src/config/app_config.dart';
import 'src/calendar/cycle_calendar_screen.dart';
import 'src/theme/cicla_theme.dart';

void main() {
  runApp(CiclaApp(config: AppConfig.fromEnvironment()));
}

class CiclaApp extends StatelessWidget {
  const CiclaApp({super.key, required this.config, this.apiClient});

  final AppConfig config;
  final CiclaApiClient? apiClient;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cicla',
      debugShowCheckedModeBanner: false,
      theme: buildCiclaTheme(),
      locale: const Locale('es', 'AR'),
      supportedLocales: const [Locale('es', 'AR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: CycleCalendarScreen(
        config: config,
        apiClient: apiClient ?? CiclaApiClient(config: config),
      ),
    );
  }
}
