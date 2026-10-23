import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../contraception/contraceptive_profile_card.dart';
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

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      appBar: AppBar(
        title: Text('Perfil', style: editorialStyle.copyWith(fontSize: 27)),
        centerTitle: true,
        leading: IconButton(
          tooltip: 'Volver al calendario',
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
        ),
      ),
      body: CiclaPageBody(
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(28),
          children: [
            const Center(
              child: CircleAvatar(
                radius: 36,
                backgroundColor: CiclaColors.softRose,
                child: Icon(
                  Icons.person_outline_rounded,
                  size: 40,
                  color: CiclaColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 32),
            if (widget.onOpenContraception != null) ...[
              ContraceptiveProfileCard(
                loadCurrent: widget.loadCurrentContraceptive,
                onOpen: widget.onOpenContraception!,
                enabled: !_saving,
              ),
              const SizedBox(height: 32),
            ],
            Text(
              'Tu información',
              style: editorialStyle.copyWith(fontSize: 25),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              decoration: BoxDecoration(
                color: CiclaColors.surface,
                border: Border.all(color: CiclaColors.border),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ProfileField(
                    label: 'Nombre',
                    value: _patient.firstName,
                    onEdit: widget.onSave == null || _saving
                        ? null
                        : () => _edit(ProfileEditField.firstName),
                  ),
                  const Divider(height: 1),
                  _ProfileField(
                    label: 'Apellido',
                    value: _patient.lastName,
                    onEdit: widget.onSave == null || _saving
                        ? null
                        : () => _edit(ProfileEditField.lastName),
                  ),
                  const Divider(height: 1),
                  _ProfileField(label: 'Email', value: _patient.email),
                  const Divider(height: 1),
                  _ProfileField(
                    label: 'Fecha de nacimiento',
                    onEdit: widget.onSave == null || _saving
                        ? null
                        : () => _edit(ProfileEditField.birthDate),
                    value:
                        _patient.birthDate?.split('-').reversed.join('/') ??
                        'Sin información',
                  ),
                  const Divider(height: 1),
                  _ProfileField(
                    label: 'Edad',
                    value: _patient.age == null
                        ? 'Sin información'
                        : '${_patient.age} ${_patient.age == 1 ? 'año' : 'años'}',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            if (_failed) ...[
              Semantics(
                liveRegion: true,
                child: const Text(
                  'No pudimos cerrar sesión. Revisá tu conexión e intentá de nuevo.',
                  style: TextStyle(color: CiclaColors.error, height: 1.5),
                ),
              ),
              const SizedBox(height: 16),
            ],
            FilledButton.icon(
              onPressed: _saving ? null : _signOut,
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: CiclaColors.surface,
                      ),
                    )
                  : const Icon(Icons.logout_rounded),
              label: Text(_saving ? 'Cerrando sesión…' : 'Cerrar sesión'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ProfileField extends StatelessWidget {
  const _ProfileField({required this.label, required this.value, this.onEdit});
  final String label;
  final String value;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 13, color: CiclaColors.muted),
              ),
              const SizedBox(height: 6),
              SelectableText(
                value,
                style: const TextStyle(fontSize: 16, height: 1.4),
              ),
            ],
          ),
        ),
        if (onEdit != null)
          IconButton(
            tooltip: 'Editar ${label.toLowerCase()}',
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined, size: 20),
            color: CiclaColors.primary,
          ),
      ],
    ),
  );
}
