import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../config/app_config.dart';

class DevDiagnosticsScreen extends StatefulWidget {
  const DevDiagnosticsScreen({
    super.key,
    required this.config,
    required this.apiClient,
  });

  final AppConfig config;
  final CiclaApiClient apiClient;

  @override
  State<DevDiagnosticsScreen> createState() => _DevDiagnosticsScreenState();
}

class _DevDiagnosticsScreenState extends State<DevDiagnosticsScreen> {
  Future<BackendHealth>? _healthFuture;

  @override
  void initState() {
    super.initState();
    _healthFuture = widget.apiClient.getHealth();
  }

  void _refresh() {
    setState(() {
      _healthFuture = widget.apiClient.getHealth();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cicla')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: FutureBuilder<BackendHealth>(
            future: _healthFuture,
            builder: (context, snapshot) {
              final isLoading =
                  snapshot.connectionState == ConnectionState.waiting;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Diagnóstico de desarrollo',
                    style: Theme.of(context).textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.config.apiBaseUrl,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 24),
                  Expanded(
                    child: _DiagnosticsContent(
                      snapshot: snapshot,
                      isLoading: isLoading,
                    ),
                  ),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: isLoading ? null : _refresh,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Reintentar conexión'),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _DiagnosticsContent extends StatelessWidget {
  const _DiagnosticsContent({required this.snapshot, required this.isLoading});

  final AsyncSnapshot<BackendHealth> snapshot;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (snapshot.hasError) {
      return _StatusPanel(
        icon: Icons.error_outline,
        title: 'Backend no disponible',
        detail: snapshot.error.toString(),
        color: Theme.of(context).colorScheme.error,
      );
    }

    final health = snapshot.requireData;
    final isReady =
        health.status == 'UP' &&
        health.application == 'UP' &&
        health.database == 'UP';

    return _StatusPanel(
      icon: isReady ? Icons.check_circle_outline : Icons.warning_amber_rounded,
      title: isReady
          ? 'Backend conectado'
          : 'Backend conectado, DB con problema',
      detail:
          'Aplicación: ${health.application}\nBase de datos: ${health.database}',
      color: isReady ? const Color(0xFF187A4D) : const Color(0xFF9A6500),
    );
  }
}

class _StatusPanel extends StatelessWidget {
  const _StatusPanel({
    required this.icon,
    required this.title,
    required this.detail,
    required this.color,
  });

  final IconData icon;
  final String title;
  final String detail;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 36),
          const SizedBox(height: 16),
          Text(
            title,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(detail),
        ],
      ),
    );
  }
}
