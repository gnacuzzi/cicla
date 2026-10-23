import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../theme/cicla_theme.dart';
import 'contraceptive_editor.dart';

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
    appBar: AppBar(
      title: Text(
        'Anticonceptivos',
        style: editorialStyle.copyWith(fontSize: 27),
      ),
      centerTitle: true,
      leading: IconButton(
        tooltip: 'Volver al perfil',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_ios_new_rounded),
      ),
    ),
    body: SafeArea(
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _failed
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'No pudimos cargar tu información. Revisá tu conexión e intentá de nuevo.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: CiclaColors.muted, height: 1.6),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: _load,
                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(28),
                children: [
                  Text(
                    'Tu método actual',
                    style: editorialStyle.copyWith(fontSize: 30),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: _current == null
                        ? const EdgeInsets.all(22)
                        : EdgeInsets.zero,
                    decoration: _current == null
                        ? BoxDecoration(
                            color: CiclaColors.surface,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: CiclaColors.border),
                          )
                        : null,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_current case final current?) ...[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  current.methodDisplayName,
                                  style: editorialStyle.copyWith(fontSize: 25),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Cambiar método',
                                onPressed: _edit,
                                icon: const Icon(
                                  Icons.edit_outlined,
                                  color: CiclaColors.primary,
                                  size: 21,
                                ),
                              ),
                            ],
                          ),
                          if (current.methodName != null)
                            Text(
                              current.methodName!,
                              style: const TextStyle(fontSize: 16, height: 1.5),
                            ),
                          const SizedBox(height: 12),
                          Text(
                            'Registrado: ${_shortDate(current.selectedAt)}',
                            style: const TextStyle(
                              color: CiclaColors.muted,
                              height: 1.5,
                            ),
                          ),
                        ] else ...[
                          Text(
                            'Todavía no elegiste un método',
                            style: editorialStyle.copyWith(fontSize: 24),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'También podés indicar si no usás anticonceptivos.',
                            style: TextStyle(
                              color: CiclaColors.muted,
                              height: 1.6,
                            ),
                          ),
                          const SizedBox(height: 20),
                          FilledButton(
                            onPressed: _edit,
                            child: const Text('Elegir método'),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const Divider(height: 48, color: CiclaColors.border),
                  Text(
                    'Tu historial',
                    style: editorialStyle.copyWith(fontSize: 27),
                  ),
                  const SizedBox(height: 12),
                  if (_previous.isEmpty)
                    const Text(
                      'Acá aparecerán tus métodos anteriores cuando registres un cambio.',
                      style: TextStyle(color: CiclaColors.muted, height: 1.6),
                    )
                  else ...[
                    for (final (index, selection) in _previous.indexed) ...[
                      if (index > 0)
                        const Divider(height: 1, color: CiclaColors.border),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              selection.methodName == null
                                  ? selection.methodDisplayName
                                  : '${selection.methodDisplayName} - ${selection.methodName}',
                              style: editorialStyle.copyWith(fontSize: 23),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Registrado: ${_shortDate(selection.selectedAt)}',
                              style: const TextStyle(
                                color: CiclaColors.muted,
                                height: 1.5,
                              ),
                            ),
                            if (selection.endedAt != null)
                              Text(
                                'Reemplazado: ${_shortDate(selection.endedAt!)}',
                                style: const TextStyle(
                                  color: CiclaColors.muted,
                                  height: 1.5,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
    ),
  );
}

String _shortDate(DateTime timestamp) {
  final date = timestamp.toLocal();
  return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
}
