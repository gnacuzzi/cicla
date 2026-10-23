import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../calendar/cicla_date_picker.dart';
import '../theme/cicla_theme.dart';
import 'symptom_options.dart';
import 'symptom_fields.dart';
import 'symptom_editor.dart';
import 'symptom_actions.dart';
import 'symptom_validation.dart';

class SymptomScreen extends StatefulWidget {
  const SymptomScreen({super.key, required this.apiClient, required this.date});

  final CiclaApiClient apiClient;
  final DateTime date;

  @override
  State<SymptomScreen> createState() => _SymptomScreenState();
}

class _SymptomScreenState extends State<SymptomScreen> {
  final _formKey = GlobalKey<FormState>();
  final _symptom = TextEditingController();
  String? _selectedSymptom;
  late DateTime _date;
  List<SymptomRegistration> _symptoms = [];
  List<SymptomRegistration> _history = [];
  bool _loading = true;
  bool _loadFailed = false;
  bool _saving = false;
  bool _mutating = false;
  bool get _busy => _saving || _mutating;
  String? _saveError;
  int _loadVersion = 0;

  @override
  void initState() {
    super.initState();
    _date = DateUtils.dateOnly(widget.date);
    _load();
  }

  @override
  void dispose() {
    _symptom.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final version = ++_loadVersion;
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final history = await widget.apiClient.getSymptoms();
      if (mounted && version == _loadVersion) {
        setState(() {
          _history = history;
          _symptoms = history
              .where((record) => DateTime.parse(record.date) == _date)
              .toList();
        });
      }
    } catch (_) {
      if (mounted && version == _loadVersion) {
        setState(() => _loadFailed = true);
      }
    } finally {
      if (mounted && version == _loadVersion) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _chooseDate() async {
    final date = await showDialog<DateTime>(
      context: context,
      builder: (_) => CiclaDatePicker(
        initialDate: _date,
        firstDate: DateTime(1900),
        lastDate: DateTime(2100, 12, 31),
        title: 'FECHA DEL SÍNTOMA',
        showDuration: false,
        allowYearSelection: true,
      ),
    );
    if (date == null || !mounted || date == _date) return;
    setState(() {
      _date = date;
      _symptoms = [];
      _saveError = null;
    });
    await _load();
  }

  Future<void> _save() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final symptom = _selectedSymptom == 'Otro'
          ? _symptom.text.trim()
          : _selectedSymptom!;
      final saved = await widget.apiClient.createSymptom(_date, symptom);
      if (!mounted) return;
      _formKey.currentState!.reset();
      setState(() {
        _symptoms = [saved, ..._symptoms];
        _history = [saved, ..._history];
        _selectedSymptom = null;
      });
      _symptom.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Síntoma guardado · ${dateLabel(_date)}',
            style: const TextStyle(color: CiclaColors.text),
          ),
          backgroundColor: CiclaColors.blush,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      );
    } on DuplicateSymptomException {
      if (mounted) setState(() => _saveError = duplicateSymptomMessage);
    } catch (_) {
      if (mounted) {
        setState(
          () => _saveError = 'No pudimos guardar el síntoma. Intentá de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _edit(SymptomRegistration symptom) async {
    if (_busy) return;
    setState(() => _mutating = true);
    try {
      final updated = await editSymptom(
        context,
        symptom,
        widget.apiClient,
        history: _history,
      );
      if (!mounted || updated == null) return;
      setState(() {
        _history = [
          for (final record in _history)
            if (record.id == updated.id) updated else record,
        ];
        _symptoms = _history
            .where((record) => record.date == dateKey(_date))
            .toList();
      });
    } finally {
      if (mounted) setState(() => _mutating = false);
    }
  }

  Future<void> _delete(SymptomRegistration symptom) async {
    if (_busy) return;
    setState(() => _mutating = true);
    try {
      final deleted = await deleteSymptomWithConfirmation(
        context,
        symptom,
        widget.apiClient,
      );
      if (!mounted || !deleted) return;
      setState(() {
        _history.removeWhere((record) => record.id == symptom.id);
        _symptoms.removeWhere((record) => record.id == symptom.id);
      });
    } finally {
      if (mounted) setState(() => _mutating = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !_busy,
        title: Text('Síntomas', style: editorialStyle.copyWith(fontSize: 24)),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
              children: [
                Text(
                  '¿Cómo te sentís?',
                  style: editorialStyle.copyWith(fontSize: 32),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Registrá un síntoma para sumarlo a tu historial.',
                  style: TextStyle(color: CiclaColors.muted, height: 1.6),
                ),
                const SizedBox(height: 24),
                Material(
                  color: CiclaColors.softRose,
                  borderRadius: BorderRadius.circular(20),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    key: const Key('symptom-date'),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 8,
                    ),
                    leading: const Icon(Icons.calendar_today_outlined),
                    title: const Text(
                      'Fecha',
                      style: TextStyle(fontSize: 11, color: CiclaColors.muted),
                    ),
                    subtitle: Text(
                      dateLabel(_date),
                      style: const TextStyle(color: CiclaColors.text),
                    ),
                    trailing: const Icon(Icons.edit_outlined, size: 18),
                    onTap: _busy ? null : _chooseDate,
                  ),
                ),
                const SizedBox(height: 24),
                Form(
                  key: _formKey,
                  child: SymptomFields(
                    options: orderedSymptomOptions(_history),
                    selected: _selectedSymptom,
                    controller: _symptom,
                    validateSymptom: (text) =>
                        validateUniqueSymptom(text, _history, dateKey(_date)),
                    enabled: !_busy,
                    onChanged: (value) => setState(() {
                      _selectedSymptom = value;
                      _saveError = null;
                    }),
                  ),
                ),
                if (_saveError != null) ...[
                  const SizedBox(height: 8),
                  Text(_saveError!, style: TextStyle(color: CiclaColors.error)),
                ],
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _busy || _loading ? null : _save,
                  icon: _saving
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: CiclaColors.surface,
                          ),
                        )
                      : const Icon(Icons.add_rounded),
                  label: Text(_saving ? 'Guardando…' : 'Guardar síntoma'),
                ),
                const SizedBox(height: 32),
                Text(
                  'Síntomas de este día',
                  style: editorialStyle.copyWith(fontSize: 24),
                ),
                const SizedBox(height: 16),
                if (_loading)
                  const Center(child: CircularProgressIndicator())
                else ...[
                  if (_loadFailed)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'No pudimos cargar los síntomas de este día.',
                        ),
                        TextButton(
                          onPressed: _busy ? null : _load,
                          child: const Text('Reintentar'),
                        ),
                      ],
                    )
                  else if (_symptoms.isEmpty)
                    const Text(
                      'Todavía no registraste síntomas en esta fecha.',
                      style: TextStyle(color: CiclaColors.muted),
                    ),
                  for (final symptom in _symptoms)
                    Container(
                      key: Key('symptom-${symptom.id}'),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: CiclaColors.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: CiclaColors.border),
                      ),
                      child: ListTile(
                        leading: const Icon(
                          Icons.spa_outlined,
                          color: CiclaColors.primary,
                        ),
                        trailing: SymptomActions(
                          id: symptom.id,
                          onEdit: _busy ? null : () => _edit(symptom),
                          onDelete: _busy ? null : () => _delete(symptom),
                        ),
                        title: Text(symptom.symptom),
                        subtitle: Text(dateLabel(DateTime.parse(symptom.date))),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
