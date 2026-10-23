import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../symptoms/symptom_screen.dart';
import '../symptoms/symptom_editor.dart';
import '../calendar/period_editor.dart';
import '../calendar/period_delete_dialog.dart';
import '../theme/cicla_theme.dart';
import '../theme/cicla_feedback_panel.dart';
import 'period_day_summary.dart';

class PeriodDetailScreen extends StatefulWidget {
  const PeriodDetailScreen({
    super.key,
    required this.period,
    required this.apiClient,
  });

  final PeriodRegistration period;
  final CiclaApiClient apiClient;

  @override
  State<PeriodDetailScreen> createState() => _PeriodDetailScreenState();
}

class _PeriodDetailScreenState extends State<PeriodDetailScreen> {
  late PeriodRegistration _period;
  List<SymptomRegistration> _symptoms = [];
  bool _loading = true;
  bool _failed = false;
  bool _editingSymptom = false;
  int _loadVersion = 0;

  @override
  void initState() {
    super.initState();
    _period = widget.period;
    _load();
  }

  Future<void> _load() async {
    final version = ++_loadVersion;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final symptoms = await widget.apiClient.getSymptoms();
      if (mounted && version == _loadVersion) {
        setState(() => _symptoms = symptoms);
      }
    } catch (_) {
      if (mounted && version == _loadVersion) setState(() => _failed = true);
    } finally {
      if (mounted && version == _loadVersion) setState(() => _loading = false);
    }
  }

  Future<void> _addSymptom(DateTime date) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => SymptomScreen(apiClient: widget.apiClient, date: date),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _editSymptom(SymptomRegistration symptom) async {
    if (_editingSymptom) return;
    setState(() => _editingSymptom = true);
    try {
      final updated = await editSymptom(
        context,
        symptom,
        widget.apiClient,
        history: _symptoms,
      );
      if (!mounted || updated == null) return;
      setState(() {
        _symptoms = [
          for (final record in _symptoms)
            if (record.id == updated.id) updated else record,
        ];
      });
    } finally {
      if (mounted) setState(() => _editingSymptom = false);
    }
  }

  Future<void> _delete() async {
    final deleted = await deletePeriodWithConfirmation(
      context,
      _period,
      widget.apiClient,
    );
    if (mounted && deleted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('Período', style: editorialStyle.copyWith(fontSize: 24)),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
              children: [
                Text(
                  dateLabel(_period.start),
                  style: editorialStyle.copyWith(fontSize: 30),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Duración: ${_period.durationDays} ${_period.durationDays == 1 ? 'día' : 'días'}',
                        style: const TextStyle(
                          color: CiclaColors.muted,
                          height: 1.6,
                        ),
                      ),
                    ),
                    IconButton.outlined(
                      tooltip: 'Editar período',
                      onPressed: () async {
                        final updated = await editPeriod(
                          context,
                          _period,
                          widget.apiClient,
                        );
                        if (mounted && updated != null) {
                          setState(() => _period = updated);
                          await _load();
                        }
                      },
                      icon: const Icon(Icons.edit_outlined, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Hasta el ${dateLabel(_period.end)}, inclusive.',
                  style: const TextStyle(color: CiclaColors.muted, height: 1.6),
                ),
                const SizedBox(height: 28),
                Center(
                  child: TextButton.icon(
                    onPressed: _delete,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Eliminar período'),
                  ),
                ),
                const SizedBox(height: 24),
                Text('Día a día', style: editorialStyle.copyWith(fontSize: 25)),
                const SizedBox(height: 16),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_failed) ...[
                  CiclaFeedbackPanel(
                    icon: Icons.cloud_off_outlined,
                    title: 'No pudimos cargar los síntomas de este período.',
                    description: 'Revisá tu conexión e intentá de nuevo.',
                    actionLabel: 'Reintentar',
                    onAction: _load,
                  ),
                ] else
                  PeriodDaySummary(
                    key: ValueKey(
                      'period-summary-${_period.id}-${_period.startDate}-${_period.durationDays}',
                    ),
                    period: _period,
                    symptoms: _symptoms,
                    onAddSymptom: _addSymptom,
                    onEditSymptom: _editingSymptom ? null : _editSymptom,
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
