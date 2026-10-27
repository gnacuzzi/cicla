import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../symptoms/symptom_screen.dart';
import '../calendar/period_editor.dart';
import '../calendar/period_delete_dialog.dart';
import '../theme/cicla_app_bar.dart';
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

  Future<void> _delete() async {
    final deleted = await deletePeriodWithConfirmation(
      context,
      _period,
      widget.apiClient,
    );
    if (mounted && deleted) Navigator.of(context).pop();
  }

  Future<void> _editPeriod() async {
    final updated = await editPeriod(context, _period, widget.apiClient);
    if (mounted && updated != null) {
      setState(() => _period = updated);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    final ongoing =
        !_period.start.isAfter(today) && !today.isAfter(_period.end);
    final days = _period.durationDays;
    return Scaffold(
      appBar: ciclaAppBar(context, 'Período'),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 4),
                    decoration: BoxDecoration(
                      color: CiclaColors.surface,
                      borderRadius: BorderRadius.circular(CiclaRadius.lg),
                      boxShadow: CiclaShadows.card,
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: CiclaColors.menstruationSoft,
                                borderRadius: BorderRadius.circular(
                                  CiclaRadius.sm,
                                ),
                              ),
                              child: const Icon(
                                Icons.water_drop_outlined,
                                size: 22,
                                color: CiclaColors.menstruation,
                              ),
                            ),
                            const SizedBox(width: CiclaSpace.sm + 2),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    rangeLabel(
                                      _period.start,
                                      _period.end,
                                      withYear: true,
                                    ),
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text.rich(
                                    TextSpan(
                                      text:
                                          'Duración: $days ${days == 1 ? 'día' : 'días'}',
                                      children: [
                                        if (ongoing)
                                          const TextSpan(
                                            text: ' · En curso',
                                            style: TextStyle(
                                              color: CiclaColors.primaryStrong,
                                            ),
                                          ),
                                      ],
                                    ),
                                    style: CiclaText.secondary.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Editar período',
                              onPressed: _editPeriod,
                              style: IconButton.styleFrom(
                                backgroundColor: CiclaColors.surfaceSoft,
                              ),
                              icon: const Icon(
                                Icons.edit_outlined,
                                size: 18,
                                color: CiclaColors.primaryStrong,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: CiclaSpace.sm),
                        const Divider(height: 1, color: CiclaColors.border),
                        TextButton.icon(
                          onPressed: _delete,
                          style: TextButton.styleFrom(
                            foregroundColor: CiclaColors.error,
                          ),
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: const Text('Eliminar período'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: CiclaSpace.lg),
                  Semantics(
                    header: true,
                    child: Text(
                      'Día a día',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  const SizedBox(height: CiclaSpace.sm),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_failed)
                    CiclaFeedbackPanel(
                      icon: Icons.cloud_off_outlined,
                      title: 'No pudimos cargar los síntomas de este período.',
                      description: 'Revisá tu conexión e intentá de nuevo.',
                      actionLabel: 'Reintentar',
                      onAction: _load,
                    )
                  else
                    PeriodDaySummary(
                      key: ValueKey(
                        'period-summary-${_period.id}-${_period.startDate}-${_period.durationDays}',
                      ),
                      period: _period,
                      symptoms: _symptoms,
                      onManageSymptoms: _addSymptom,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
