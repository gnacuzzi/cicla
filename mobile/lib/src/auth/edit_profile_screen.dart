import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/cicla_date_picker.dart';
import '../theme/cicla_theme.dart';
import '../theme/cicla_page_body.dart';

typedef SaveProfile = Future<PatientAccount> Function(
  String firstName,
  String lastName,
  DateTime birthDate,
);

enum ProfileEditField {
  firstName('Nombre'),
  lastName('Apellido'),
  birthDate('Fecha de nacimiento');

  const ProfileEditField(this.label);
  final String label;
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({
    super.key,
    required this.patient,
    required this.onSave,
    required this.field,
  });
  final PatientAccount patient;
  final SaveProfile onSave;
  final ProfileEditField field;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final _firstName = TextEditingController(text: widget.patient.firstName);
  late final _lastName = TextEditingController(text: widget.patient.lastName);
  late DateTime? _birthDate = widget.patient.birthDate == null
      ? null
      : DateTime.tryParse(widget.patient.birthDate!);
  bool _saving = false;
  String? _error;
  final Map<String, String> _serverErrors = {};

  @override
  void dispose() {
    _firstName.dispose();
    _lastName.dispose();
    super.dispose();
  }

  Future<void> _pickBirthDate() async {
    FocusScope.of(context).unfocus();
    final today = DateUtils.dateOnly(DateTime.now());
    final date = await showDialog<DateTime>(
      context: context,
      builder: (_) => CiclaDatePicker(
        initialDate: _birthDate != null && !_birthDate!.isAfter(today)
            ? _birthDate!
            : DateTime(today.year - 20, today.month, today.day),
        firstDate: DateTime(1),
        lastDate: today,
        title: 'FECHA DE NACIMIENTO',
        showDuration: false,
        allowYearSelection: true,
      ),
    );
    if (date != null && mounted) {
      setState(() {
        _birthDate = date;
        _serverErrors.remove('birthDate');
      });
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    _serverErrors.clear();
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final patient = await widget.onSave(
        _firstName.text,
        _lastName.text,
        _birthDate!,
      );
      if (mounted) Navigator.of(context).pop(patient);
    } on RegistrationApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.message;
        _serverErrors.addAll(error.fieldErrors);
      });
      _form.currentState!.validate();
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'No pudimos guardar tus datos. Revisá tu conexión e intentá de nuevo.';
        });
      }
    }
  }

  Widget _nameField(
    String field,
    String label,
    TextEditingController controller,
  ) => TextFormField(
    key: Key('edit-$field'),
    controller: controller,
    enabled: !_saving,
    textCapitalization: TextCapitalization.words,
    textInputAction: TextInputAction.done,
    onFieldSubmitted: (_) => _save(),
    decoration: InputDecoration(labelText: label),
    onChanged: (_) {
      _serverErrors.remove(field);
    },
    validator: (value) {
      if (_serverErrors.containsKey(field)) return _serverErrors[field];
      final name = value?.trim() ?? '';
      if (name.isEmpty) return 'Debés completar el ${label.toLowerCase()}.';
      if (name.length > 100) {
        return 'El ${label.toLowerCase()} no puede superar los 100 caracteres.';
      }
      return null;
    },
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          'Editar ${widget.field.label.toLowerCase()}',
          style: editorialStyle.copyWith(fontSize: 27),
        ),
        leading: IconButton(
          tooltip: 'Cancelar',
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
        ),
      ),
      body: CiclaPageBody(
        child: Form(
          key: _form,
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(28),
            children: [
              if (widget.field == ProfileEditField.firstName)
                _nameField('firstName', 'Nombre', _firstName),
              if (widget.field == ProfileEditField.lastName)
                _nameField('lastName', 'Apellido', _lastName),
              if (widget.field == ProfileEditField.birthDate)
                FormField<DateTime>(
                  key: const Key('edit-birthDate'),
                  validator: (_) {
                    if (_serverErrors.containsKey('birthDate')) {
                      return _serverErrors['birthDate'];
                    }
                    if (_birthDate == null) {
                      return 'Debés completar la fecha de nacimiento.';
                    }
                    if (_birthDate!.isAfter(
                      DateUtils.dateOnly(DateTime.now()),
                    )) {
                      return 'La fecha de nacimiento no puede ser posterior a hoy.';
                    }
                    return null;
                  },
                  builder: (field) => InkWell(
                    onTap: _saving ? null : _pickBirthDate,
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Fecha de nacimiento',
                        errorText: field.errorText,
                        suffixIcon: const Icon(Icons.calendar_today_outlined),
                        enabled: !_saving,
                      ),
                      child: Text(
                        _birthDate == null
                            ? 'Seleccionar fecha'
                            : '${_birthDate!.day.toString().padLeft(2, '0')}/${_birthDate!.month.toString().padLeft(2, '0')}/${_birthDate!.year.toString().padLeft(4, '0')}',
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 28),
              if (_error != null) ...[
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _error!,
                    style: const TextStyle(color: CiclaColors.error),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: const Text('Cancelar'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      child: Text(_saving ? 'Guardando…' : 'Guardar cambios'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
