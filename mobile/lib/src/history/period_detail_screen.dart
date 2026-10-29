import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../symptoms/symptom_screen.dart';
import '../calendar/period_calendar_editor.dart';
import '../calendar/period_delete_dialog.dart';
import '../home/cycle_sync.dart';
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
  CycleSync? _sync;
  int _seenRevision = 0;

  @override
  void initState() {
    super.initState();
    _period = widget.period;
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final sync = CycleSyncScope.maybeOf(context);
    if (sync == _sync) return;
    _sync?.revision.removeListener(_onPeriodsChanged);
    _sync = sync?..revision.addListener(_onPeriodsChanged);
    _seenRevision = sync?.revision.value ?? 0;
  }

  @override
  void dispose() {
    _sync?.revision.removeListener(_onPeriodsChanged);
    super.dispose();
  }

  /// Another screen, maybe in another tab, edited or deleted periods.
  void _onPeriodsChanged() {
    final revision = _sync!.revision.value;
    if (revision == _seenRevision) return;
    _seenRevision = revision;
    _refreshPeriod();
  }

  /// Tells the other screens that periods changed, without reacting to it.
  void _announce() {
    final sync = _sync;
    if (sync == null) return;
    _seenRevision = sync.revision.value + 1;
    sync.periodsChanged();
  }

  /// Shows this period's current dates, or leaves when it no longer exists
  /// (its days were removed or joined another period).
  Future<void> _refreshPeriod() async {
    final List<PeriodRegistration> periods;
    try {
      periods = await widget.apiClient.getPeriods();
    } catch (_) {
      return; // Keeps what is shown; pulling down retries.
    }
    if (!mounted) return;
    final same = periods.where((period) => period.id == _period.id);
    if (same.isEmpty) {
      _leave();
      return;
    }
    setState(() => _period = same.first);
    await _load();
  }

  /// Returns to the screen it was opened from, even if another screen is
  /// on top of it in its tab.
  void _leave() {
    final route = ModalRoute.of(context);
    if (route == null) return;
    if (route.isCurrent) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).removeRoute(route);
    }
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
    if (!mounted || !deleted) return;
    _announce();
    Navigator.of(context).pop();
  }

  /// Edits in the shared period calendar; afterwards this period may have
  /// new dates, or be gone if its days were removed or joined another one.
  Future<void> _editPeriods() async {
    final saved = await openPeriodEditor(
      context,
      apiClient: widget.apiClient,
      focus: _period.start,
    );
    if (!saved || !mounted) return;
    _announce();
    await _refreshPeriod();
  }

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    final ongoing =
        !_period.start.isAfter(today) && !today.isAfter(_period.end);
    final days = _period.durationDays;
    return Scaffold(
      appBar: ciclaAppBar(
        context,
        'Período',
        actions: [
          _HeaderAction(
            tooltip: 'Editar período',
            icon: Icons.edit_outlined,
            color: CiclaColors.primaryStrong,
            onPressed: _editPeriods,
          ),
          const SizedBox(width: CiclaSpace.xs),
          _HeaderAction(
            tooltip: 'Eliminar período',
            icon: Icons.delete_outline,
            color: CiclaColors.error,
            onPressed: _delete,
          ),
          const SizedBox(width: CiclaSpace.md),
        ],
      ),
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
                    key: const Key('period-summary'),
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: CiclaColors.surface,
                      borderRadius: BorderRadius.circular(CiclaRadius.lg),
                      boxShadow: CiclaShadows.card,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: CiclaColors.menstruationSoft,
                            borderRadius: BorderRadius.circular(CiclaRadius.sm),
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
                              if (ongoing) ...[
                                const SizedBox(height: 2),
                                const Text(
                                  'En curso',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: CiclaColors.primaryStrong,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 2),
                              Text(
                                'Duración: $days ${days == 1 ? 'día' : 'días'}',
                                key: const Key('period-duration'),
                                style: CiclaText.secondary,
                              ),
                            ],
                          ),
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

/// Round action in the header, matching the back button.
class _HeaderAction extends StatelessWidget {
  const _HeaderAction({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onPressed,
  });
  final String tooltip;
  final IconData icon;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      boxShadow: CiclaShadows.card,
    ),
    child: IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: CiclaColors.surface,
        minimumSize: const Size(44, 44),
      ),
      icon: Icon(icon, size: 20, color: color),
    ),
  );
}
