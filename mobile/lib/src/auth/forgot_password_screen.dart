import 'dart:async';

import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../theme/cicla_theme.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({
    super.key,
    required this.apiClient,
    this.initialEmail = '',
    this.now,
  });

  final CiclaApiClient apiClient;
  final String initialEmail;
  final DateTime Function()? now;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _email;
  Timer? _timer;
  DateTime? _resendAt;
  int _remaining = 0;
  bool _sending = false, _requested = false;
  String? _error, _emailError;
  String _requestedEmail = '';

  DateTime _now() => widget.now?.call() ?? DateTime.now();
  bool get _coolingDown =>
      _remaining > 0 &&
      (_requested || _email.text.trim().toLowerCase() == _requestedEmail);

  @override
  void initState() {
    super.initState();
    _email = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _email.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value) {
    final email = (value ?? '').trim();
    if (email.isEmpty) return 'Debés completar el email.';
    if (email.length > 254) return 'El email es demasiado largo.';
    if (!RegExp(
      r'^[A-Za-z0-9_%+\-]+(?:\.[A-Za-z0-9_%+\-]+)*@(?:[A-Za-z0-9](?:[A-Za-z0-9\-]*[A-Za-z0-9])?\.)+[A-Za-z]{2,63}$',
    ).hasMatch(email)) {
      return 'Ingresá un email válido.';
    }
    return _emailError;
  }

  void _startCooldown() {
    _timer?.cancel();
    _resendAt = _now().add(const Duration(seconds: 60));
    _remaining = 60;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final milliseconds = _resendAt!.difference(_now()).inMilliseconds;
      final remaining = milliseconds <= 0 ? 0 : (milliseconds / 1000).ceil();
      setState(() => _remaining = remaining);
      if (remaining == 0) _timer?.cancel();
    });
  }

  Future<void> _submit() async {
    if (_sending || _coolingDown) return;
    setState(() {
      _error = null;
      _emailError = null;
    });
    if (!_requested && !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _sending = true);
    final email = _requested
        ? _requestedEmail
        : _email.text.trim().toLowerCase();
    try {
      await widget.apiClient.requestPasswordReset(email);
      if (!mounted) return;
      setState(() {
        _requested = true;
        _requestedEmail = email;
        _startCooldown();
      });
    } on RegistrationApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _emailError = error.fieldErrors['email'];
      });
      if (!_requested) _form.currentState!.validate();
    } on CiclaApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'No pudimos conectarnos. Revisá tu conexión e intentá de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _returnToLogin() =>
      Navigator.of(context).pop(_requested ? _requestedEmail : null);

  Widget _sendButton({bool secondary = false}) {
    final label = _sending
        ? 'Enviando…'
        : _coolingDown
        ? 'Reenviar en ${_remaining}s'
        : _requested
        ? 'Reenviar correo'
        : 'Enviar enlace';
    final onPressed = _sending || _coolingDown ? null : _submit;
    return secondary
        ? TextButton(
            key: const Key('recovery-submit'),
            onPressed: onPressed,
            child: Text(label),
          )
        : FilledButton(
            key: const Key('recovery-submit'),
            onPressed: onPressed,
            child: Text(label),
          );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_sending,
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          'Recuperar contraseña',
          style: editorialStyle.copyWith(fontSize: 23),
        ),
        leading: IconButton(
          tooltip: 'Volver',
          onPressed: _sending ? null : _returnToLogin,
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              key: ValueKey(_requested),
              shrinkWrap: true,
              padding: const EdgeInsets.all(24),
              children: [
                if (_requested) ...[
                  const Icon(
                    Icons.mail_outline_rounded,
                    size: 32,
                    color: CiclaColors.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Revisá tu correo',
                    textAlign: TextAlign.center,
                    style: editorialStyle.copyWith(fontSize: 26),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Si el email corresponde a una cuenta, recibirás un enlace para cambiar tu contraseña.',
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _requestedEmail,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Abrí el enlace y elegí tu nueva contraseña. Revisá también spam.',
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'El enlace vence en 30 minutos.',
                    style: TextStyle(color: CiclaColors.muted, fontSize: 13),
                  ),
                ] else ...[
                  const Text(
                    'Ingresá tu email y te enviaremos un enlace\npara cambiar tu contraseña.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: CiclaColors.muted,
                      fontSize: 15,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Form(
                    key: _form,
                    child: TextFormField(
                      key: const Key('recovery-email'),
                      controller: _email,
                      enabled: !_sending,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.email],
                      autocorrect: false,
                      decoration: InputDecoration(
                        labelText: 'Email *',
                        errorMaxLines: 3,
                        filled: true,
                        fillColor: CiclaColors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      validator: _validateEmail,
                      onChanged: (_) => setState(() {
                        _emailError = null;
                        _error = null;
                      }),
                      onFieldSubmitted: (_) => _submit(),
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: const TextStyle(color: CiclaColors.error),
                    ),
                  ),
                ],
                const SizedBox(height: 28),
                if (_requested) ...[
                  FilledButton(
                    onPressed: _sending ? null : _returnToLogin,
                    child: const Text('Volver a iniciar sesión'),
                  ),
                  const SizedBox(height: 12),
                  _sendButton(secondary: true),
                  TextButton(
                    onPressed: _sending
                        ? null
                        : () => setState(() {
                            _requested = false;
                            _error = null;
                            _emailError = null;
                          }),
                    child: const Text('Usar otro email'),
                  ),
                ] else ...[
                  _sendButton(),
                  TextButton(
                    onPressed: _sending ? null : _returnToLogin,
                    child: const Text('Volver a iniciar sesión'),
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
