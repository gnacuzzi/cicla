import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/cicla_date_picker.dart';
import '../theme/cicla_app_bar.dart';
import '../theme/cicla_banner.dart';
import '../theme/cicla_field_label.dart';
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
    decoration: const InputDecoration(),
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
      appBar: ciclaAppBar(
        context,
        'Editar ${widget.field.label.toLowerCase()}',
        backTooltip: 'Cancelar',
        onBack: _saving ? () {} : () => Navigator.of(context).pop(),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Row(
          children: [
            Expanded(
              child: TextButton(
                onPressed: _saving ? null : () => Navigator.of(context).pop(),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 56),
                  textStyle: const TextStyle(
                    fontFamily: ciclaFontFamily,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Text('Cancelar'),
              ),
            ),
            const SizedBox(width: CiclaSpace.xs),
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Guardando…' : 'Guardar cambios'),
              ),
            ),
          ],
        ),
      ),
      body: CiclaPageBody(
        child: Form(
          key: _form,
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: CiclaColors.surface,
                  borderRadius: BorderRadius.circular(CiclaRadius.lg),
                  boxShadow: CiclaShadows.card,
                ),
                child: CiclaFieldLabel(
                  label: widget.field.label,
                  child: switch (widget.field) {
                    ProfileEditField.firstName => _nameField(
                      'firstName',
                      'Nombre',
                      _firstName,
                    ),
                    ProfileEditField.lastName => _nameField(
                      'lastName',
                      'Apellido',
                      _lastName,
                    ),
                    ProfileEditField.birthDate => FormField<DateTime>(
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
                        borderRadius: BorderRadius.circular(CiclaRadius.md),
                        child: InputDecorator(
                          decoration: InputDecoration(
                            errorText: field.errorText,
                            suffixIcon: const Icon(
                              Icons.calendar_today_outlined,
                              size: 20,
                            ),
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
                  },
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: CiclaSpace.md),
                CiclaBanner(message: _error!, tone: CiclaBannerTone.error),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
