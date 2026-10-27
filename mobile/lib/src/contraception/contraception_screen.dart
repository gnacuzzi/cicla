import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_app_bar.dart';
import '../theme/cicla_theme.dart';
import '../theme/cicla_feedback_panel.dart';
import '../theme/cicla_page_body.dart';
import 'contraceptive_editor.dart';
import 'contraceptive_style.dart';

class ContraceptionScreen extends StatefulWidget {
  const ContraceptionScreen({super.key, required this.apiClient});
  final CiclaApiClient apiClient;

  @override
  State<ContraceptionScreen> createState() => _ContraceptionScreenState();
}

class _ContraceptionScreenState extends State<ContraceptionScreen> {
  ContraceptiveSelection? _current;
  List<ContraceptiveSelection> _previous = [];
  bool _loading = true;
  bool _failed = false;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final current = await widget.apiClient.getCurrentContraceptive();
      final history = await widget.apiClient.getContraceptiveHistory();
      if (mounted) {
        setState(() {
          _current = current;
          _previous = history.where((selection) => !selection.current).toList();
        });
      }
    } on SessionExpiredException {
      return;
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit() async {
    if (_opening) return;
    _opening = true;
    final saved = await Navigator.of(context).push<ContraceptiveSelection>(
      MaterialPageRoute(
        builder: (_) =>
            ContraceptiveEditor(apiClient: widget.apiClient, current: _current),
      ),
    );
    _opening = false;
    if (!mounted || saved == null) return;
    setState(() => _current = saved);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Guardaste tu método anticonceptivo.')),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: ciclaAppBar(
      context,
      'Anticonceptivo',
      backTooltip: 'Volver al perfil',
    ),
    body: CiclaPageBody(
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _failed
          ? Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: CiclaFeedbackPanel(
                  icon: Icons.cloud_off_outlined,
                  title: 'No pudimos cargar tu información.',
                  description: 'Revisá tu conexión e intentá de nuevo.',
                  actionLabel: 'Reintentar',
                  onAction: _load,
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                children: [
                  _CurrentMethodCard(current: _current, onChange: _edit),
                  const SizedBox(height: CiclaSpace.lg),
                  Padding(
                    padding: const EdgeInsets.only(
                      left: CiclaSpace.xxs,
                      bottom: CiclaSpace.xs + 2,
                    ),
                    child: Semantics(
                      header: true,
                      child: Text(
                        'TU HISTORIAL',
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(color: CiclaColors.muted),
                      ),
                    ),
                  ),
                  if (_previous.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        'Acá aparecerán tus métodos anteriores cuando registres un cambio.',
                        style: CiclaText.secondary,
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      decoration: BoxDecoration(
                        color: CiclaColors.surface,
                        borderRadius: BorderRadius.circular(CiclaRadius.lg),
                        boxShadow: CiclaShadows.card,
                      ),
                      child: Column(
                        children: [
                          for (final (index, selection) in _previous.indexed)
                            _HistoryRow(
                              selection: selection,
                              last: index == _previous.length - 1,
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

class _CurrentMethodCard extends StatelessWidget {
  const _CurrentMethodCard({required this.current, required this.onChange});
  final ContraceptiveSelection? current;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final current = this.current;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: CiclaColors.surface,
        borderRadius: BorderRadius.circular(CiclaRadius.lg),
        boxShadow: CiclaShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'TU MÉTODO ACTUAL',
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: CiclaColors.primaryStrong),
          ),
          const SizedBox(height: CiclaSpace.md),
          if (current != null)
            Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(
                    color: CiclaColors.lilac,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    contraceptiveIcon(current.methodCode),
                    size: 26,
                    color: CiclaColors.surface,
                  ),
                ),
                const SizedBox(width: CiclaSpace.sm + 2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        current.methodDisplayName,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      if (current.methodName != null)
                        Text(
                          current.methodName!,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: CiclaColors.muted,
                          ),
                        ),
                      Text(
                        'Desde el ${dateLabel(current.selectedAt.toLocal())}',
                        style: CiclaText.secondary,
                      ),
                    ],
                  ),
                ),
              ],
            )
          else ...[
            Text(
              'Todavía no elegiste un método',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: CiclaSpace.xxs),
            const Text(
              'También podés indicar si no usás anticonceptivos.',
              style: CiclaText.secondary,
            ),
          ],
          const SizedBox(height: CiclaSpace.md),
          FilledButton(
            key: const Key('change-contraceptive'),
            onPressed: onChange,
            style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
            child: Text(current == null ? 'Elegir método' : 'Cambiar método'),
          ),
        ],
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.selection, required this.last});
  final ContraceptiveSelection selection;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final start = selection.selectedAt.toLocal();
    final end = selection.endedAt?.toLocal();
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: CiclaColors.border)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: CiclaColors.surfaceSoft,
              borderRadius: BorderRadius.circular(CiclaRadius.sm),
            ),
            child: Icon(
              contraceptiveIcon(selection.methodCode),
              size: 18,
              color: CiclaColors.muted,
            ),
          ),
          const SizedBox(width: CiclaSpace.sm + 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  contraceptiveLabel(
                    selection.methodDisplayName,
                    selection.methodName,
                  ),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  end == null
                      ? 'Desde el ${dateLabel(start)}'
                      : rangeLabel(start, end, withYear: true),
                  style: CiclaText.secondary,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
