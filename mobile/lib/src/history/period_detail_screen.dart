import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../calendar/period_start_sheet.dart';
import '../calendar/period_editor.dart';
import '../calendar/period_delete_dialog.dart';
import '../theme/cicla_theme.dart';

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

  Future<void> _openDay(DateTime date) async {
    bool deleted = false;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => PeriodStartSheet(
        date: date,
        registration: _period,
        onUpdated: (period) {
          setState(() => _period = period);
        },
        onDeleted: () => deleted = true,
        apiClient: widget.apiClient,
        onSave: () async {},
      ),
    );
    if (!mounted) return;
    if (deleted) {
      Navigator.of(context).pop();
    } else {
      await _load();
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
                  const Text('No pudimos cargar los síntomas de este período.'),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _load,
                    child: const Text('Reintentar'),
                  ),
                ] else
                  for (final date in _period.menstruationDates) ...[
                    _PeriodDay(
                      date: date,
                      symptoms: _symptoms
                          .where((symptom) => symptom.date == dateKey(date))
                          .toList(),
                      onTap: () => _openDay(date),
                    ),
                    const SizedBox(height: 14),
                  ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _PeriodDay extends StatelessWidget {
  const _PeriodDay({
    required this.date,
    required this.symptoms,
    required this.onTap,
  });
  final DateTime date;
  final List<SymptomRegistration> symptoms;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    key: Key('period-detail-day-${dateKey(date)}'),
    color: CiclaColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(24),
      side: const BorderSide(color: CiclaColors.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    dateLabel(date),
                    style: editorialStyle.copyWith(fontSize: 20),
                  ),
                ),
                const SizedBox(width: 10),
                const Icon(Icons.chevron_right_rounded, size: 20),
              ],
            ),
            if (symptoms.isNotEmpty) const SizedBox(height: 14),
            for (final symptom in symptoms)
              Padding(
                key: Key('period-detail-symptom-${symptom.id}'),
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.spa_outlined,
                      color: CiclaColors.primary,
                      size: 18,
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
      ),
    ),
  );
}
