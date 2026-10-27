import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../contraception/contraceptive_profile_card.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_app_bar.dart';
import '../theme/cicla_banner.dart';
import '../theme/cicla_theme.dart';
import '../theme/cicla_page_body.dart';
import 'edit_profile_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.patient,
    required this.onSignOut,
    this.onSave,
    this.onOpenContraception,
    this.loadCurrentContraceptive,
  });

  final PatientAccount patient;
  final Future<void> Function() onSignOut;
  final SaveProfile? onSave;
  final Future<void> Function()? onOpenContraception;
  final Future<ContraceptiveSelection?> Function()? loadCurrentContraceptive;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late PatientAccount _patient = widget.patient;
  bool _saving = false;
  bool _failed = false;

  Future<void> _edit(ProfileEditField field) async {
    final updated = await Navigator.of(context).push<PatientAccount>(
      MaterialPageRoute(
        builder: (_) => EditProfileScreen(
          patient: _patient,
          onSave: widget.onSave!,
          field: field,
        ),
      ),
    );
    if (updated != null && mounted) {
      setState(() => _patient = updated);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Guardaste tus datos.'),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      );
    }
  }

  Future<void> _signOut() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await widget.onSignOut();
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
    }
  }

  String get _initials => [_patient.firstName, _patient.lastName]
      .map((name) => name.trim())
      .where((name) => name.isNotEmpty)
      .map((name) => name.characters.first.toUpperCase())
      .join();

  String get _birthDate {
    final birth = _patient.birthDate;
    return birth == null ? 'Sin información' : dateLabel(DateTime.parse(birth));
  }

  @override
  Widget build(BuildContext context) {
    final age = _patient.age;
    final canEdit = widget.onSave != null && !_saving;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        // Perfil is a tab of its own; there is nothing to go back to.
        appBar: ciclaAppBar(context, 'Perfil', canGoBack: false),
        body: CiclaPageBody(
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: [
              Row(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFFF7A1BF),
                          Color(0xFFE46A97),
                          Color(0xFFB98AF0),
                        ],
                      ),
                    ),
                    child: ExcludeSemantics(
                      child: Text(
                        _initials,
                        style: const TextStyle(
                          color: CiclaColors.surface,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: CiclaSpace.sm + 2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_patient.firstName} ${_patient.lastName}',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          age == null
                              ? _patient.email
                              : '${_patient.email} · $age ${age == 1 ? 'año' : 'años'}',
                          key: const Key('profile-summary'),
                          style: CiclaText.secondary,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: CiclaSpace.lg),
              if (widget.onOpenContraception != null) ...[
                ContraceptiveProfileCard(
                  loadCurrent: widget.loadCurrentContraceptive,
                  onOpen: widget.onOpenContraception!,
                  enabled: !_saving,
                ),
                const SizedBox(height: CiclaSpace.lg),
              ],
              Padding(
                padding: const EdgeInsets.only(
                  left: CiclaSpace.xxs,
                  bottom: CiclaSpace.xs + 2,
                ),
                child: Semantics(
                  header: true,
                  child: Text(
                    'TUS DATOS',
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: CiclaColors.muted),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                decoration: BoxDecoration(
                  color: CiclaColors.surface,
                  borderRadius: BorderRadius.circular(CiclaRadius.lg),
                  boxShadow: CiclaShadows.card,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ProfileField(
                      label: 'Nombre',
                      value: _patient.firstName,
                      onEdit: canEdit
                          ? () => _edit(ProfileEditField.firstName)
                          : null,
                    ),
                    const Divider(height: 1, color: CiclaColors.border),
                    _ProfileField(
                      label: 'Apellido',
                      value: _patient.lastName,
                      onEdit: canEdit
                          ? () => _edit(ProfileEditField.lastName)
                          : null,
                    ),
                    const Divider(height: 1, color: CiclaColors.border),
                    _ProfileField(
                      label: 'Fecha de nacimiento',
                      value: _birthDate,
                      onEdit: canEdit
                          ? () => _edit(ProfileEditField.birthDate)
                          : null,
                    ),
                    const Divider(height: 1, color: CiclaColors.border),
                    _ProfileField(label: 'Email', value: _patient.email),
                  ],
                ),
              ),
              const SizedBox(height: CiclaSpace.lg),
              if (_failed) ...[
                const CiclaBanner(
                  message: 'No pudimos cerrar sesión. Revisá tu conexión e intentá de nuevo.',
                  tone: CiclaBannerTone.error,
                ),
                const SizedBox(height: CiclaSpace.md),
              ],
              OutlinedButton.icon(
                onPressed: _saving ? null : _signOut,
                style: OutlinedButton.styleFrom(
                  foregroundColor: CiclaColors.error,
                  minimumSize: const Size(double.infinity, 52),
                ),
                icon: _saving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.logout_rounded, size: 20),
                label: Text(_saving ? 'Cerrando sesión…' : 'Cerrar sesión'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileField extends StatelessWidget {
  const _ProfileField({required this.label, required this.value, this.onEdit});
  final String label;
  final String value;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onEdit,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: CiclaSpace.xs),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: CiclaText.secondary),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            if (onEdit != null)
              IconButton(
                tooltip: 'Editar ${label.toLowerCase()}',
                onPressed: onEdit,
                icon: const Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: CiclaColors.muted,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
