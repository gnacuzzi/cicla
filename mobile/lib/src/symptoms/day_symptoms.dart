import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_theme.dart';

class DaySymptoms extends StatefulWidget {
  const DaySymptoms({super.key, required this.date, required this.apiClient});

  final DateTime date;
  final CiclaApiClient apiClient;

  @override
  State<DaySymptoms> createState() => _DaySymptomsState();
}

class _DaySymptomsState extends State<DaySymptoms> {
  List<SymptomRegistration> _symptoms = [];
  bool _loading = true;
  bool _failed = false;
  int _loadVersion = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(DaySymptoms oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.date != widget.date ||
        oldWidget.apiClient != widget.apiClient) {
      _load();
    }
  }

  Future<void> _load() async {
    final version = ++_loadVersion;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final symptoms = await widget.apiClient.getSymptoms(widget.date);
      if (mounted && version == _loadVersion) {
        setState(() => _symptoms = symptoms);
      }
    } catch (_) {
      if (mounted && version == _loadVersion) setState(() => _failed = true);
    } finally {
      if (mounted && version == _loadVersion) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loading && !_failed && _symptoms.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Síntomas · ${dateLabel(widget.date)}',
            style: editorialStyle.copyWith(fontSize: 21),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_failed) ...[
            const Text(
              'No pudimos cargar los síntomas de este día.',
              style: TextStyle(color: CiclaColors.muted),
            ),
            TextButton(onPressed: _load, child: const Text('Reintentar')),
          ] else
            for (final symptom in _symptoms)
              Padding(
                key: Key('day-symptom-${symptom.id}'),
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.spa_outlined,
                      size: 18,
                      color: CiclaColors.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        symptom.symptom,
                        style: const TextStyle(fontSize: 14, height: 1.5),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
