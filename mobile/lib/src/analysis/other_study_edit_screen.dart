import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../calendar/cicla_date_picker.dart';
import '../theme/cicla_theme.dart';
import 'study_category_style.dart';

class OtherStudyEditScreen extends StatefulWidget {
  const OtherStudyEditScreen({
    super.key,
    required this.apiClient,
    required this.study,
  });

  final CiclaApiClient apiClient;
  final OtherStudy study;

  @override
  State<OtherStudyEditScreen> createState() => _OtherStudyEditScreenState();
}

class _OtherStudyEditScreenState extends State<OtherStudyEditScreen> {
  final _form = GlobalKey<FormState>();
  final _dateField = GlobalKey<FormFieldState<DateTime>>();
  late final _name = TextEditingController(text: widget.study.name);
  late DateTime? _date = widget.study.studyDate;
  late OtherStudyCategory? _category = widget.study.category;
  bool _saving = false;
  bool _notFound = false;
  String? _error;
  String? _nameError;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final selected = await showDialog<DateTime>(
      context: context,
      builder: (_) => CiclaDatePicker(
        initialDate: _date == null || _date!.isAfter(today) ? today : _date!,
        firstDate: DateTime(1900),
        lastDate: today,
        title: 'FECHA DEL ESTUDIO',
        showDuration: false,
        allowYearSelection: true,
      ),
    );
    if (!mounted || selected == null) return;
    setState(() => _date = selected);
    _dateField.currentState?.didChange(selected);
  }

  Future<void> _save() async {
    if (_saving || _notFound || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final updated = await widget.apiClient.updateOtherStudy(
        studyId: widget.study.id,
        name: _name.text.trim(),
        studyDate: _date!,
        category: _category!,
      );
      if (mounted) Navigator.of(context).pop(updated);
    } on SessionExpiredException {
      // La navegación de sesión lleva a la paciente al login.
    } on DuplicateStudyNameException catch (error) {
      if (mounted) {
        setState(() => _nameError = error.message);
        _form.currentState!.validate();
      }
    } on OtherStudyNotFoundException catch (error) {
      if (mounted) {
        setState(() {
          _notFound = true;
          _error = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'No pudimos guardar los cambios. Revisá tu conexión e intentá de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          'Editar estudio',
          style: editorialStyle.copyWith(fontSize: 24),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  TextFormField(
                    key: const Key('edit-study-name'),
                    controller: _name,
                    enabled: !_saving && !_notFound,
                    decoration: const InputDecoration(
                      labelText: 'Nombre del estudio',
                    ),
                    textCapitalization: TextCapitalization.sentences,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    onChanged: (_) {
                      if (_nameError != null) setState(() => _nameError = null);
                    },
                    validator: (value) {
                      if (_nameError != null) return _nameError;
                      final name = value?.trim() ?? '';
                      if (name.isEmpty) {
                        return 'Ingresá un nombre para el estudio.';
                      }
                      if (name.length > 255) {
                        return 'El nombre no puede superar los 255 caracteres.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 20),
                  FormField<DateTime>(
                    key: _dateField,
                    initialValue: _date,
                    validator: (_) {
                      if (_date == null) return 'Elegí la fecha del estudio.';
                      if (_date!.isAfter(DateUtils.dateOnly(DateTime.now()))) {
                        return 'La fecha no puede ser posterior a hoy.';
                      }
                      return null;
                    },
                    builder: (field) => InkWell(
                      key: const Key('edit-study-date'),
                      onTap: _saving || _notFound ? null : _pickDate,
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'Fecha del estudio',
                          errorText: field.errorText,
                          suffixIcon: const Icon(Icons.calendar_today_outlined),
                        ),
                        child: Text(
                          _date == null
                              ? 'Elegir fecha'
                              : shortDateLabel(_date!),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  DropdownButtonFormField<OtherStudyCategory>(
                    key: const Key('edit-study-category'),
                    initialValue: _category,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Categoría'),
                    validator: (value) =>
                        value == null ? 'Seleccioná una categoría.' : null,
                    items: [
                      for (final category in OtherStudyCategory.values)
                        DropdownMenuItem(
                          value: category,
                          child: Row(
                            children: [
                              Icon(
                                category.icon,
                                size: 22,
                                color: CiclaColors.primary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  category.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                    onChanged: _saving || _notFound
                        ? null
                        : (value) => setState(() => _category = value),
                  ),
                  const SizedBox(height: 24),
                  if (_error != null) ...[
                    Text(
                      _error!,
                      key: const Key('edit-study-error'),
                      style: const TextStyle(
                        color: CiclaColors.error,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_saving)
                    const Center(child: CircularProgressIndicator())
                  else if (!_notFound)
                    FilledButton(
                      key: const Key('save-study-changes'),
                      onPressed: _save,
                      child: const Text('Guardar cambios'),
                    ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: Text(_notFound ? 'Volver a estudios' : 'Cancelar'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
