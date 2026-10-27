import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../theme/cicla_theme.dart';
import 'symptom_pill.dart';

/// The symptoms logged on [date] as pills; tapping one opens the symptoms
/// screen for that day, where they are added or removed.
class DaySymptoms extends StatefulWidget {
  const DaySymptoms({
    super.key,
    required this.date,
    required this.apiClient,
    required this.onOpen,
    this.revision = 0,
  });

  final DateTime date;
  final CiclaApiClient apiClient;
  final VoidCallback onOpen;

  /// Changes when symptoms were edited elsewhere, to reload the list.
  final int revision;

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
        oldWidget.apiClient != widget.apiClient ||
        oldWidget.revision != widget.revision) {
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
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: CiclaSpace.xs),
        child: SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (_failed) {
      return Row(
        children: [
          const Expanded(
            child: Text(
              'No pudimos cargar los síntomas de este día.',
              style: CiclaText.secondary,
            ),
          ),
          TextButton(onPressed: _load, child: const Text('Reintentar')),
        ],
      );
    }
    if (_symptoms.isEmpty) {
      return const Text(
        'Todavía no registraste síntomas este día.',
        style: CiclaText.secondary,
      );
    }
    return Wrap(
      spacing: CiclaSpace.xs - 2,
      runSpacing: CiclaSpace.xs - 2,
      children: [
        for (final symptom in _symptoms)
          SymptomPill(
            key: Key('day-symptom-${symptom.id}'),
            symptom: symptom.symptom,
            onTap: widget.onOpen,
          ),
      ],
    );
  }
}
