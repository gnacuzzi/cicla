import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../config/app_config.dart';
import '../theme/cicla_theme.dart';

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
  DateTime _selectedStartDate = DateUtils.dateOnly(DateTime.now());
  PeriodRegistration? _createdPeriod;
  String? _periodError;
  bool _isSavingPeriod = false;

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

  Future<void> _pickStartDate() async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _selectedStartDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (pickedDate == null) {
      return;
    }

    setState(() {
      _selectedStartDate = DateUtils.dateOnly(pickedDate);
      _createdPeriod = null;
      _periodError = null;
    });
  }

  Future<void> _savePeriod() async {
    setState(() {
      _isSavingPeriod = true;
      _createdPeriod = null;
      _periodError = null;
    });

    try {
      final createdPeriod = await widget.apiClient.createPeriod(
        _selectedStartDate,
      );
      if (!mounted) {
        return;
      }

      setState(() {
        _createdPeriod = createdPeriod;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _periodError = error.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSavingPeriod = false;
        });
      }
    }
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

              return ListView(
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
                  _DiagnosticsContent(snapshot: snapshot, isLoading: isLoading),
                  const SizedBox(height: 16),
                  _PeriodRegistrationPanel(
                    selectedStartDate: _selectedStartDate,
                    createdPeriod: _createdPeriod,
                    error: _periodError,
                    isSaving: _isSavingPeriod,
                    onPickDate: _pickStartDate,
                    onSave: _savePeriod,
                  ),
                  const SizedBox(height: 16),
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

class _PeriodRegistrationPanel extends StatelessWidget {
  const _PeriodRegistrationPanel({
    required this.selectedStartDate,
    required this.createdPeriod,
    required this.error,
    required this.isSaving,
    required this.onPickDate,
    required this.onSave,
  });

  final DateTime selectedStartDate;
  final PeriodRegistration? createdPeriod;
  final String? error;
  final bool isSaving;
  final VoidCallback onPickDate;
  final VoidCallback onSave;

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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Registrar inicio de período',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text('Fecha de inicio: ${_formatDate(selectedStartDate)}'),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              OutlinedButton.icon(
                onPressed: isSaving ? null : onPickDate,
                icon: const Icon(Icons.calendar_today_outlined),
                label: const Text('Cambiar fecha'),
              ),
              FilledButton.icon(
                onPressed: isSaving ? null : onSave,
                icon: isSaving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: CiclaColors.surface,
                        ),
                      )
                    : const Icon(Icons.save_outlined),
                label: const Text('Guardar período'),
              ),
            ],
          ),
          if (createdPeriod != null) ...[
            const SizedBox(height: 12),
            Text(
              'Período guardado: ${createdPeriod!.startDate}',
              style: const TextStyle(color: CiclaColors.success),
            ),
          ],
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(
              'No se pudo guardar el período',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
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
      color: isReady ? CiclaColors.success : CiclaColors.error,
    );
  }
}

String _formatDate(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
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
