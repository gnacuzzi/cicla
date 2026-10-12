import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../theme/cicla_theme.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.patient,
    required this.onSignOut,
  });

  final PatientAccount patient;
  final Future<void> Function() onSignOut;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _saving = false;
  bool _failed = false;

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
      body: SafeArea(
        child: ListView(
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
                    value: widget.patient.firstName,
                  ),
                  const Divider(height: 1),
                  _ProfileField(
                    label: 'Apellido',
                    value: widget.patient.lastName,
                  ),
                  const Divider(height: 1),
                  _ProfileField(label: 'Email', value: widget.patient.email),
                  const Divider(height: 1),
                  _ProfileField(
                    label: 'Fecha de nacimiento',
                    value:
                        widget.patient.birthDate
                            ?.split('-')
                            .reversed
                            .join('/') ??
                        'Sin información',
                  ),
                  const Divider(height: 1),
                  _ProfileField(
                    label: 'Edad',
                    value: widget.patient.age == null
                        ? 'Sin información'
                        : '${widget.patient.age} ${widget.patient.age == 1 ? 'año' : 'años'}',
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
  const _ProfileField({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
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
  );
}
