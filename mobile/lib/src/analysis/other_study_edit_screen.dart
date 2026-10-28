import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/cicla_date_picker.dart';
import '../theme/cicla_app_bar.dart';
import '../theme/cicla_banner.dart';
import '../theme/cicla_field_label.dart';
import '../theme/cicla_theme.dart';
import 'study_form_fields.dart';
import 'study_style.dart';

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
  // Only "Otro" keeps a name of its own; the other types are named after it.
  late final _name = TextEditingController(
    text: _named(widget.study.category) ? widget.study.name : '',
  );
  late DateTime? _date = widget.study.studyDate;
  late OtherStudyCategory? _category = widget.study.category;
  bool _saving = false;
  bool _notFound = false;
  String? _error;
  String? _nameError;

  static bool _named(OtherStudyCategory? category) =>
      category == null || category == OtherStudyCategory.other;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final selected = await showCiclaDatePicker(
      context,
      initialDate: _date == null || _date!.isAfter(today) ? today : _date!,
      firstDate: DateTime(1900),
      lastDate: today,
      title: 'Fecha del estudio',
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
        name: _named(_category) ? _name.text.trim() : widget.study.name,
        studyDate: _date!,
        category: _category!,
      );
      if (mounted) Navigator.of(context).pop(updated);
    } on SessionExpiredException {
      // La navegación de sesión lleva a la paciente al login.
    } on DuplicateStudyNameException catch (error) {
      if (!mounted) return;
      if (_named(_category)) {
        setState(() => _nameError = error.message);
        _form.currentState!.validate();
      } else {
        setState(() => _error = error.message);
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
  Widget build(BuildContext context) {
    final editable = !_saving && !_notFound;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: ciclaAppBar(context, 'Editar estudio', canGoBack: !_saving),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                  style: TextButton.styleFrom(
                    foregroundColor: CiclaColors.primaryStrong,
                    minimumSize: const Size(0, 56),
                  ),
                  child: Text(_notFound ? 'Volver a estudios' : 'Cancelar'),
                ),
              ),
              if (!_notFound) ...[
                const SizedBox(width: CiclaSpace.xs),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    key: const Key('save-study-changes'),
                    onPressed: _saving ? null : _save,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 56),
                    ),
                    child: Text(_saving ? 'Guardando…' : 'Guardar cambios'),
                  ),
                ),
              ],
            ],
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Form(
                key: _form,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const CiclaSectionLabel('Tipo de estudio'),
                      const SizedBox(height: CiclaSpace.sm),
                      FormField<OtherStudyCategory>(
                        initialValue: _category,
                        validator: (_) => _category == null
                            ? 'Elegí el tipo de estudio.'
                            : null,
                        builder: (field) => StudyTypeGrid<OtherStudyCategory>(
                          options: [
                            for (final category in OtherStudyCategory.values)
                              (category, category.style),
                          ],
                          selected: _category,
                          keyOf: (category) => category.code,
                          errorText: field.errorText,
                          onSelect: editable
                              ? (category) {
                                  setState(() => _category = category);
                                  field.didChange(category);
                                }
                              : null,
                        ),
                      ),
                      const SizedBox(height: CiclaSpace.xs),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          'Los análisis de sangre se editan desde la revisión de sus resultados.',
                          style: CiclaText.secondary.copyWith(fontSize: 12),
                        ),
                      ),
                      if (_named(_category)) ...[
                        const SizedBox(height: CiclaSpace.md),
                        CiclaFieldLabel(
                          label: '¿Qué estudio es?',
                          child: TextFormField(
                            key: const Key('edit-study-name'),
                            controller: _name,
                            decoration: const InputDecoration(
                              hintText: 'Por ejemplo, densitometría',
                            ),
                            enabled: editable,
                            textCapitalization: TextCapitalization.sentences,
                            autovalidateMode:
                                AutovalidateMode.onUserInteraction,
                            onChanged: (_) {
                              if (_nameError != null) {
                                setState(() => _nameError = null);
                              }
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
                        ),
                      ],
                      const SizedBox(height: CiclaSpace.md),
                      CiclaFieldLabel(
                        label: 'Fecha del estudio',
                        child: FormField<DateTime>(
                          key: _dateField,
                          initialValue: _date,
                          validator: (_) {
                            if (_date == null) {
                              return 'Elegí la fecha del estudio.';
                            }
                            if (_date!.isAfter(
                              DateUtils.dateOnly(DateTime.now()),
                            )) {
                              return 'La fecha no puede ser posterior a hoy.';
                            }
                            return null;
                          },
                          builder: (field) => StudyDateField(
                            key: const Key('edit-study-date'),
                            date: _date,
                            errorText: field.errorText,
                            onTap: editable ? _pickDate : null,
                          ),
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: CiclaSpace.md),
                        CiclaBanner(
                          key: const Key('edit-study-error'),
                          message: _error!,
                          tone: CiclaBannerTone.error,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
