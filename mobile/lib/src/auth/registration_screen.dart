import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/cicla_date_picker.dart';
import '../theme/cicla_aura_scaffold.dart';
import '../theme/cicla_banner.dart';
import '../theme/cicla_field_label.dart';
import '../theme/cicla_glass_card.dart';
import '../theme/cicla_theme.dart';
import 'registration_success_mark.dart';

class RegistrationScreen extends StatefulWidget {
  const RegistrationScreen({super.key, required this.apiClient, this.today});

  final CiclaApiClient apiClient;
  final DateTime? today;

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  final _form = GlobalKey<FormState>();
  final _fields = {
    for (final field in [
      'firstName',
      'lastName',
      'email',
      'birthDate',
      'password',
      'confirmation',
    ])
      field: TextEditingController(),
  };
  final Map<String, String> _serverErrors = {};
  bool _saving = false;
  bool _created = false;
  bool _verificationEmailSent = false;
  bool _resending = false;
  String _registeredEmail = '';
  String? _mailNotice;
  bool _showPassword = false;
  bool _showConfirmation = false;
  String? _error;
  late final DateTime _today = DateUtils.dateOnly(
    widget.today ?? DateTime.now(),
  );
  static final _email = RegExp(
    r'^[A-Za-z0-9_%+\-]+(?:\.[A-Za-z0-9_%+\-]+)*@(?:[A-Za-z0-9](?:[A-Za-z0-9\-]*[A-Za-z0-9])?\.)+[A-Za-z]{2,63}$',
  );

  @override
  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  DateTime? _birthDate() {
    final text = _fields['birthDate']!.text.trim();
    if (!RegExp(r'^\d{2}/\d{2}/\d{4}$').hasMatch(text)) return null;
    final parts = text.split('/').map(int.parse).toList();
    final date = DateTime(parts[2], parts[1], parts[0]);
    if (parts[2] < 1 ||
        date.year != parts[2] ||
        date.month != parts[1] ||
        date.day != parts[0]) {
      return null;
    }
    return date;
  }

  String? _validate(String field, String? value) {
    if (_serverErrors.containsKey(field)) return _serverErrors[field];
    final raw = value ?? '';
    final text = raw.trim();
    switch (field) {
      case 'firstName':
      case 'lastName':
        final name = field == 'firstName' ? 'nombre' : 'apellido';
        if (text.isEmpty) return 'Debés completar el $name.';
        if (text.length > 100) {
          return 'El $name no puede superar los 100 caracteres.';
        }
        return null;
      case 'email':
        if (text.isEmpty) return 'Debés completar el email.';
        if (text.length > 254) return 'El email es demasiado largo.';
        return !_email.hasMatch(text) ? 'Ingresá un email válido.' : null;
      case 'birthDate':
        final date = _birthDate();
        if (text.isEmpty) return 'Debés completar la fecha de nacimiento.';
        if (date == null) return 'Ingresá una fecha válida (DD/MM/AAAA).';
        return date.isAfter(_today)
            ? 'La fecha de nacimiento no puede ser posterior a hoy.'
            : null;
      case 'password':
        if (text.isEmpty) return 'Debés completar la contraseña.';
        if (raw.length < 8) {
          return 'La contraseña debe tener al menos 8 caracteres.';
        }
        return raw.length > 128
            ? 'La contraseña no puede superar los 128 caracteres.'
            : null;
      case 'confirmation':
        if (raw.isEmpty) return 'Debés confirmar la contraseña.';
        return raw != _fields['password']!.text
            ? 'Las contraseñas no coinciden.'
            : null;
      default:
        return null;
    }
  }

  Future<void> _pickBirthDate() async {
    final entered = _birthDate();
    FocusScope.of(context).unfocus();
    final date = await showDialog<DateTime>(
      context: context,
      builder: (_) => CiclaDatePicker(
        initialDate: entered != null && !entered.isAfter(_today)
            ? entered
            : DateTime(_today.year - 20, _today.month, _today.day),
        firstDate: DateTime(1),
        lastDate: _today,
        title: 'FECHA DE NACIMIENTO',
        showDuration: false,
        allowYearSelection: true,
      ),
    );
    if (date != null && mounted) {
      setState(() {
        _fields['birthDate']!.text =
            '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year.toString().padLeft(4, '0')}';
        _serverErrors.remove('birthDate');
      });
    }
  }

  Future<void> _submit() async {
    if (_saving) return;
    setState(() {
      _serverErrors.clear();
      _error = null;
    });
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      final account = await widget.apiClient.registerPatient(
        firstName: _fields['firstName']!.text,
        lastName: _fields['lastName']!.text,
        email: _fields['email']!.text,
        birthDate: _birthDate()!,
        password: _fields['password']!.text,
      );
      if (!mounted) return;
      _fields['password']!.clear();
      _fields['confirmation']!.clear();
      setState(() {
        _created = true;
        _verificationEmailSent = account.verificationEmailSent;
        _registeredEmail = account.email;
      });
    } on RegistrationApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _serverErrors.addAll(error.fieldErrors);
        _error = error.message;
      });
      _form.currentState!.validate();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'No pudimos confirmar la creación de tu cuenta. Revisá tu conexión e intentá de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _resendVerification() async {
    if (_resending) return;
    setState(() {
      _resending = true;
      _mailNotice = null;
    });
    try {
      await widget.apiClient.resendVerification(_registeredEmail);
      if (mounted) {
        setState(
          () => _mailNotice = 'Revisá tu correo y spam. Si acabás de pedir un enlace, esperá un minuto antes de volver a intentar.',
        );
      }
    } on CiclaApiException catch (error) {
      if (mounted) setState(() => _mailNotice = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _mailNotice = 'No pudimos reenviar el correo. Revisá tu conexión e intentá de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  Widget _field(
    String field,
    String label, {
    TextInputType? keyboard,
    bool secret = false,
    IconData? icon,
    String? hint,
  }) {
    final visible = field == 'password' ? _showPassword : _showConfirmation;
    return Padding(
      padding: const EdgeInsets.only(bottom: CiclaSpace.md),
      child: CiclaFieldLabel(
        label: '$label *',
        child: TextFormField(
          key: Key('register-$field'),
          controller: _fields[field],
          enabled: !_saving,
          readOnly: field == 'birthDate',
          onTap: field == 'birthDate' && !_saving ? _pickBirthDate : null,
          keyboardType: keyboard,
          textCapitalization: field == 'firstName' || field == 'lastName'
              ? TextCapitalization.words
              : TextCapitalization.none,
          obscureText: secret && !visible,
          autocorrect: !secret && field != 'email',
          enableSuggestions: !secret && field != 'email',
          validator: (value) => _validate(field, value),
          onChanged: (_) => setState(() {
            _serverErrors.remove(field);
            _error = null;
          }),
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: icon == null ? null : Icon(icon, size: 20),
            suffixIcon: secret
                ? IconButton(
                    tooltip:
                        '${visible ? 'Ocultar' : 'Mostrar'} ${field == 'password' ? 'contraseña' : 'confirmación'}',
                    onPressed: _saving
                        ? null
                        : () => setState(() {
                            if (field == 'password') {
                              _showPassword = !_showPassword;
                            } else {
                              _showConfirmation = !_showConfirmation;
                            }
                          }),
                    icon: Icon(
                      visible
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 20,
                    ),
                  )
                : field == 'birthDate'
                ? IconButton(
                    tooltip: 'Elegir fecha de nacimiento',
                    onPressed: _saving ? null : _pickBirthDate,
                    icon: const Icon(Icons.calendar_today_outlined, size: 20),
                  )
                : null,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: CiclaAuraScaffold(
      scrollKey: ValueKey(_created),
      showBack: !_created,
      onBack: _saving ? null : () => Navigator.of(context).maybePop(),
      footer: _created
          ? null
          : CiclaFooterPrompt(
              prompt: '¿Ya tenés cuenta?',
              action: 'Iniciar sesión',
              onPressed: _saving
                  ? null
                  : () => Navigator.of(context).maybePop(),
            ),
      children: _created ? _success(context) : _formChildren(context),
    ),
  );

  List<Widget> _formChildren(BuildContext context) => [
    Text('Registro', style: Theme.of(context).textTheme.headlineMedium),
    const SizedBox(height: CiclaSpace.lg),
    CiclaGlassCard(
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const CiclaSectionLabel('Tus datos'),
            const SizedBox(height: CiclaSpace.md),
            _field('firstName', 'Nombre'),
            _field('lastName', 'Apellido'),
            _field(
              'birthDate',
              'Fecha de nacimiento',
              keyboard: TextInputType.datetime,
              hint: 'DD/MM/AAAA',
            ),
            const SizedBox(height: CiclaSpace.xs),
            const CiclaSectionLabel('Tu cuenta'),
            const SizedBox(height: CiclaSpace.md),
            _field(
              'email',
              'Email',
              keyboard: TextInputType.emailAddress,
              icon: Icons.mail_outline_rounded,
              hint: 'tu@email.com',
            ),
            _field(
              'password',
              'Contraseña',
              secret: true,
              icon: Icons.lock_outline_rounded,
            ),
            _field(
              'confirmation',
              'Confirmar contraseña',
              secret: true,
              icon: Icons.lock_outline_rounded,
            ),
            if (_error != null) ...[
              CiclaBanner(message: _error!, tone: CiclaBannerTone.error),
              const SizedBox(height: CiclaSpace.md),
            ],
            const SizedBox(height: CiclaSpace.xs),
            FilledButton(
              key: const Key('register-submit'),
              onPressed: _saving ? null : _submit,
              child: Text(_saving ? 'Creando cuenta…' : 'Crear cuenta'),
            ),
          ],
        ),
      ),
    ),
  ];

  List<Widget> _success(BuildContext context) => [
    const SizedBox(height: CiclaSpace.xxl),
    CiclaGlassCard(
      padding: const EdgeInsets.fromLTRB(
        CiclaSpace.lg,
        CiclaSpace.xl,
        CiclaSpace.lg,
        CiclaSpace.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const RegistrationSuccessMark(),
          const SizedBox(height: CiclaSpace.lg),
          Text(
            'Tu cuenta fue creada',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: CiclaSpace.sm),
          _verificationEmailSent
              ? Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'Te enviamos un correo a '),
                      TextSpan(
                        text: _registeredEmail,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const TextSpan(
                        text: '. Abrilo y tocá «Verificar email» para confirmar tu cuenta. Revisá también spam.',
                      ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                  style: CiclaText.body.copyWith(color: CiclaColors.muted),
                )
              : Text(
                  'Tu cuenta está pendiente de verificación del correo electrónico. No pudimos enviar el correo desde este entorno.',
                  textAlign: TextAlign.center,
                  style: CiclaText.body.copyWith(color: CiclaColors.muted),
                ),
          const SizedBox(height: CiclaSpace.lg),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_registeredEmail),
            child: const Text('Ir a iniciar sesión'),
          ),
          if (_verificationEmailSent) ...[
            const SizedBox(height: CiclaSpace.xs),
            Center(
              child: TextButton(
                onPressed: _resending ? null : _resendVerification,
                child: Text(
                  _resending ? 'Enviando…' : 'Reenviar correo de verificación',
                ),
              ),
            ),
            if (_mailNotice != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  _mailNotice!,
                  textAlign: TextAlign.center,
                  style: CiclaText.secondary,
                ),
              ),
          ],
        ],
      ),
    ),
  ];
}
