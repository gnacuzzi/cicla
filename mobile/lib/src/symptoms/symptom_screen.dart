import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_theme.dart';
import 'symptom_options.dart';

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
  bool _saveFailed = false;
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
    final date = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
      helpText: 'Fecha del síntoma',
      cancelText: 'Cancelar',
      confirmText: 'Elegir',
    );
    if (date == null || !mounted || date == _date) return;
    setState(() {
      _date = date;
      _symptoms = [];
      _saveFailed = false;
    });
    await _load();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _saveFailed = false;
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
    } catch (_) {
      if (mounted) setState(() => _saveFailed = true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !_saving,
        title: Text('Síntomas', style: editorialStyle.copyWith(fontSize: 24)),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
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
                    onTap: _saving ? null : _chooseDate,
                  ),
                ),
                const SizedBox(height: 24),
                Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      DropdownButtonFormField<String>(
                        key: const Key('symptom-selection'),
                        isExpanded: true,
                        menuMaxHeight: 360,
                        borderRadius: BorderRadius.circular(20),
                        dropdownColor: CiclaColors.surface,
                        decoration: InputDecoration(
                          labelText: 'Síntoma',
                          filled: true,
                          fillColor: CiclaColors.surface,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                        hint: const Text('Elegí un síntoma'),
                        items: [
                          for (final symptom in orderedSymptomOptions(_history))
                            DropdownMenuItem(
                              value: symptom,
                              child: Text(symptom),
                            ),
                        ],
                        onChanged: _saving
                            ? null
                            : (value) => setState(() {
                                _selectedSymptom = value;
                                _saveFailed = false;
                              }),
                        validator: (value) => value == null
                            ? 'Elegí el síntoma que querés registrar.'
                            : null,
                      ),
                      if (_selectedSymptom == 'Otro') ...[
                        const SizedBox(height: 16),
                        TextFormField(
                          key: const Key('symptom-input'),
                          controller: _symptom,
                          enabled: !_saving,
                          maxLength: 100,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: InputDecoration(
                            labelText: 'Otro síntoma',
                            hintText: 'Escribí cómo te sentís',
                            filled: true,
                            fillColor: CiclaColors.surface,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? 'Escribí el síntoma que querés registrar.'
                              : null,
                        ),
                      ],
                    ],
                  ),
                ),
                if (_saveFailed) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'No pudimos guardar el síntoma. Intentá de nuevo.',
                    style: TextStyle(color: CiclaColors.error),
                  ),
                ],
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _saving || _loading ? null : _save,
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
                          onPressed: _saving ? null : _load,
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
