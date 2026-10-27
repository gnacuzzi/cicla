import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../theme/cicla_aura.dart';
import '../theme/cicla_banner.dart';
import '../theme/cicla_field_label.dart';
import '../theme/cicla_glass_card.dart';
import '../theme/cicla_theme.dart';
import 'registration_screen.dart';
import 'forgot_password_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.apiClient,
    required this.onSignedIn,
    this.notice,
  });
  final CiclaApiClient apiClient;
  final Future<void> Function(AuthSession) onSignedIn;
  final String? notice;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  Map<String, String> _fields = {};
  bool _hidden = true,
      _sending = false,
      _pendingVerification = false,
      _resending = false;
  String? _error, _mailNotice;
  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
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
    return _fields['email'];
  }

  String? _validatePassword(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Debés completar la contraseña.';
    }
    if (value.length > 128) {
      return 'La contraseña no puede superar los 128 caracteres.';
    }
    return _fields['password'];
  }

  Future<void> _submit() async {
    if (_sending) return;
    setState(() {
      _fields = {};
      _error = null;
      _pendingVerification = false;
      _mailNotice = null;
    });
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _sending = true);
    try {
      final session = await widget.apiClient.login(_email.text, _password.text);
      if (!mounted) return;
      await widget.onSignedIn(session);
      if (mounted) _password.clear();
    } on LoginApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _fields = error.fieldErrors;
        _pendingVerification = error.code == 'EMAIL_NOT_VERIFIED';
      });
      _form.currentState!.validate();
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

  Future<void> _resend() async {
    if (_resending) return;
    setState(() {
      _resending = true;
      _mailNotice = null;
    });
    try {
      await widget.apiClient.resendVerification(_email.text);
      if (mounted) {
        setState(
          () => _mailNotice = 'Si tu cuenta está pendiente, recibirás un correo de verificación. Revisá también spam.',
        );
      }
    } on CiclaApiException catch (error) {
      if (mounted) setState(() => _mailNotice = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _mailNotice = 'No pudimos enviar el correo. Intentá de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  Future<void> _register() async {
    final email = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => RegistrationScreen(apiClient: widget.apiClient),
      ),
    );
    if (!mounted || email == null) return;
    setState(() {
      _email.text = email;
      _password.clear();
      _fields = {};
      _error = null;
      _pendingVerification = false;
      _mailNotice = null;
    });
  }

  Future<void> _recoverPassword() async {
    _password.clear();
    final email = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => ForgotPasswordScreen(
          apiClient: widget.apiClient,
          initialEmail: _email.text,
        ),
      ),
    );
    if (!mounted || email == null) return;
    setState(() {
      _email.text = email;
      _fields = {};
      _error = null;
      _pendingVerification = false;
      _mailNotice = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final busy = _sending || _resending;
    return Scaffold(
      body: CiclaAuraBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: LayoutBuilder(
                builder: (context, viewport) => SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(
                    CiclaSpace.lg,
                    CiclaSpace.xxl,
                    CiclaSpace.lg,
                    CiclaSpace.md,
                  ),
                  child: ConstrainedBox(
                    // Keeps "Registrarme" at the bottom when there is room.
                    constraints: BoxConstraints(
                      minHeight:
                          (viewport.maxHeight - CiclaSpace.xxl - CiclaSpace.md)
                              .clamp(0, double.infinity),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'cicla',
                              textAlign: TextAlign.center,
                              style: editorialStyle.copyWith(
                                fontSize: 52,
                                height: 1,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -2,
                              ),
                            ),
                            const SizedBox(height: CiclaSpace.xs),
                            Text(
                              'Una nueva forma de entender tu salud.',
                              textAlign: TextAlign.center,
                              style: CiclaText.body.copyWith(
                                color: CiclaColors.muted,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: CiclaSpace.xl),
                            if (widget.notice != null) ...[
                              CiclaBanner(
                                message: widget.notice!,
                                icon: Icons.check_circle_outline_rounded,
                              ),
                              const SizedBox(height: CiclaSpace.md),
                            ],
                            CiclaGlassCard(child: _buildForm(context, busy)),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: CiclaSpace.lg),
                          child: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            alignment: WrapAlignment.center,
                            children: [
                              Text(
                                '¿No tenés cuenta?',
                                style: CiclaText.body.copyWith(
                                  color: CiclaColors.muted,
                                ),
                              ),
                              TextButton(
                                onPressed: _sending ? null : _register,
                                style: TextButton.styleFrom(
                                  textStyle: const TextStyle(
                                    fontFamily: ciclaFontFamily,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                child: const Text('Registrarme'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildForm(BuildContext context, bool busy) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Iniciar sesión',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: CiclaSpace.lg - CiclaSpace.xxs),
        CiclaFieldLabel(
          label: 'Email *',
          child: TextFormField(
            key: const Key('login-email'),
            controller: _email,
            enabled: !_sending,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.username],
            decoration: const InputDecoration(
              hintText: 'tu@email.com',
              prefixIcon: Icon(Icons.mail_outline_rounded, size: 20),
            ),
            validator: _validateEmail,
            onChanged: (_) => setState(() {
              _fields.remove('email');
              _pendingVerification = false;
              _mailNotice = null;
            }),
          ),
        ),
        const SizedBox(height: CiclaSpace.md),
        CiclaFieldLabel(
          label: 'Contraseña *',
          child: TextFormField(
            key: const Key('login-password'),
            controller: _password,
            enabled: !_sending,
            obscureText: _hidden,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.password],
            decoration: InputDecoration(
              hintText: '••••••••',
              prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
              suffixIcon: IconButton(
                tooltip: _hidden ? 'Mostrar contraseña' : 'Ocultar contraseña',
                onPressed: () => setState(() => _hidden = !_hidden),
                icon: Icon(
                  _hidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 20,
                ),
              ),
            ),
            validator: _validatePassword,
            onFieldSubmitted: (_) => _submit(),
            onChanged: (_) => _fields.remove('password'),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            key: const Key('forgot-password'),
            onPressed: busy ? null : _recoverPassword,
            child: const Text('Olvidé mi contraseña'),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: CiclaSpace.xs),
          CiclaBanner(
            message: _error!,
            tone: _pendingVerification
                ? CiclaBannerTone.info
                : CiclaBannerTone.error,
            icon: _pendingVerification ? Icons.mail_outline_rounded : null,
            children: [
              if (_pendingVerification)
                TextButton(
                  onPressed: _resending ? null : _resend,
                  child: Text(
                    _resending
                        ? 'Enviando…'
                        : 'Reenviar correo de verificación',
                  ),
                ),
              if (_mailNotice != null)
                Text(
                  _mailNotice!,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
          const SizedBox(height: CiclaSpace.md),
        ] else
          const SizedBox(height: CiclaSpace.xs),
        FilledButton(
          onPressed: _sending ? null : _submit,
          child: Text(_sending ? 'Ingresando…' : 'Iniciar sesión'),
        ),
      ],
    ),
  );
}
