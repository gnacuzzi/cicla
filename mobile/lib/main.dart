import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'src/api/cicla_api_client.dart';
import 'src/auth/login_screen.dart';
import 'src/auth/profile_screen.dart';
import 'src/auth/session_store.dart';
import 'src/config/app_config.dart';
import 'src/contraception/contraception_screen.dart';
import 'src/calendar/cycle_calendar_screen.dart';
import 'src/theme/cicla_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(CiclaApp(config: AppConfig.fromEnvironment()));
}

class CiclaApp extends StatefulWidget {
  const CiclaApp({
    super.key,
    required this.config,
    this.apiClient,
    this.sessionStore,
    this.now,
  });
  final AppConfig config;
  final CiclaApiClient? apiClient;
  final SessionStore? sessionStore;
  final DateTime Function()? now;
  @override
  State<CiclaApp> createState() => _CiclaAppState();
}

class _CiclaAppState extends State<CiclaApp> with WidgetsBindingObserver {
  late final CiclaApiClient _api;
  late final SessionStore _store;
  AuthSession? _session;
  bool _restoring = true;
  String? _restoreError, _notice;
  Timer? _expiry;
  Future<void> _storageOperations = Future<void>.value();
  GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _api = widget.apiClient ?? CiclaApiClient(config: widget.config);
    _store = widget.sessionStore ?? defaultSessionStore();
    _api.onSessionExpired = () {
      unawaited(_expire());
    };
    unawaited(_restore());
  }

  @override
  void dispose() {
    _expiry?.cancel();
    _api.onSessionExpired = null;
    _api.setAccessToken(null);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _session != null &&
        !_now().isBefore(_session!.expiresAt)) {
      unawaited(_expire());
    }
  }

  DateTime _now() => (widget.now ?? DateTime.now)();

  Future<void> _restore() async {
    setState(() {
      _restoring = true;
      _restoreError = null;
    });
    try {
      final saved = await _store.read();
      if (!mounted) return;
      if (saved == null) {
        setState(() => _restoring = false);
        return;
      }
      if (!_now().isBefore(saved.expiresAt)) {
        await _expire();
        return;
      }
      _api.setAccessToken(saved.token);
      final session = await _api.getCurrentSession();
      if (!mounted) return;
      _activate(session);
    } on SessionExpiredException {
      await _expire();
    } catch (_) {
      if (mounted) {
        setState(() {
          _restoring = false;
          _restoreError = 'No pudimos comprobar tu sesión. Revisá tu conexión e intentá de nuevo.';
        });
      }
    }
  }

  Future<void> _signedIn(AuthSession session) async {
    try {
      final operation = _storageOperations.then(
        (_) => _store.write(StoredSession(session.token, session.expiresAt)),
      );
      _storageOperations = operation.catchError((Object _) {});
      await operation;
    } catch (_) {
      throw const CiclaApiException(
        'No pudimos guardar tu sesión de forma segura. Intentá de nuevo.',
      );
    }
    if (!mounted) return;
    _api.setAccessToken(session.token);
    _activate(session);
  }

  void _activate(AuthSession session) {
    if (!_now().isBefore(session.expiresAt)) {
      unawaited(_expire());
      return;
    }
    _expiry?.cancel();
    _scheduleExpiry(session);
    setState(() {
      _session = session;
      _restoring = false;
      _restoreError = null;
      _notice = null;
      _navigator = GlobalKey<NavigatorState>();
    });
  }

  void _scheduleExpiry(AuthSession session) {
    final remaining = session.expiresAt.difference(_now());
    // Browser timers have a signed 32-bit millisecond limit; check in daily chunks.
    _expiry = Timer(
      remaining > const Duration(days: 1) ? const Duration(days: 1) : remaining,
      () {
        if (_now().isBefore(session.expiresAt)) {
          _scheduleExpiry(session);
        } else {
          unawaited(_expire());
        }
      },
    );
  }

  Future<void> _signedOut() async {
    try {
      await _api.logout();
    } on SessionExpiredException {
      return;
    }
    await _expire(notice: 'Cerraste sesión.');
  }

  void _openProfile() {
    final patient = _session?.patient;
    if (patient == null) return;
    _navigator.currentState?.push<void>(
      MaterialPageRoute(
        builder: (_) => ProfileScreen(
          patient: patient,
          onSignOut: _signedOut,
          onSave: _saveProfile,
          loadCurrentContraceptive: _api.getCurrentContraceptive,
          onOpenContraception: () async {
            await _navigator.currentState?.push<void>(
              MaterialPageRoute(
                builder: (_) => ContraceptionScreen(apiClient: _api),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<PatientAccount> _saveProfile(
    String firstName,
    String lastName,
    DateTime birthDate,
  ) async {
    final session = _session;
    if (session == null) throw const SessionExpiredException();
    final patient = await _api.updateProfile(
      firstName: firstName,
      lastName: lastName,
      birthDate: birthDate,
    );
    if (!mounted || _session != session) throw const SessionExpiredException();
    setState(
      () => _session = AuthSession(
        token: session.token,
        expiresAt: session.expiresAt,
        patient: patient,
      ),
    );
    return patient;
  }

  Future<void> _expire({
    String notice = 'Tu sesión venció. Volvé a iniciar sesión.',
  }) async {
    if (!mounted) return;
    _expiry?.cancel();
    _api.setAccessToken(null);
    setState(() {
      _session = null;
      _restoring = false;
      _restoreError = null;
      _notice = notice;
      _navigator = GlobalKey<NavigatorState>();
    });
    // Even if secure storage is unavailable, expired data never remains visible.
    final operation = _storageOperations.then((_) => _store.clear());
    _storageOperations = operation.catchError((Object _) {});
    try {
      await operation;
    } catch (_) {
      /* Server expiry still rejects the credential. */
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Cicla',
    debugShowCheckedModeBanner: false,
    navigatorKey: _navigator,
    theme: buildCiclaTheme(),
    locale: const Locale('es', 'AR'),
    supportedLocales: const [Locale('es', 'AR')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: _restoring
        ? const Scaffold(body: Center(child: CircularProgressIndicator()))
        : _restoreError != null
        ? Scaffold(
            body: SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_restoreError!),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _restore,
                        child: const Text('Reintentar'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          )
        : _session == null
        ? LoginScreen(apiClient: _api, onSignedIn: _signedIn, notice: _notice)
        : CycleCalendarScreen(
            config: widget.config,
            apiClient: _api,
            onOpenProfile: _openProfile,
          ),
  );
}
