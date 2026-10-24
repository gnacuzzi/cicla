import 'package:flutter/material.dart';

import '../theme/cicla_theme.dart';

class MedicalHistoryScreen extends StatelessWidget {
  const MedicalHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        'Historia médica',
        style: editorialStyle.copyWith(fontSize: 24),
      ),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            key: const PageStorageKey('medical-history'),
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
            children: const [
              Text(
                'Tu información de salud, en un solo lugar.',
                style: TextStyle(color: CiclaColors.muted, height: 1.6),
              ),
              SizedBox(height: 26),
              MedicalHistorySection(
                key: Key('medical-history-contraceptive'),
                icon: Icons.medication_outlined,
                title: 'Anticonceptivo actual',
                description: 'El método anticonceptivo que usás actualmente.',
              ),
              SizedBox(height: 20),
              MedicalHistorySection(
                key: Key('medical-history-menstruations'),
                icon: Icons.water_drop_outlined,
                title: 'Últimas tres menstruaciones',
                description:
                    'Sus fechas y los síntomas más comunes de sus días.',
              ),
              SizedBox(height: 20),
              MedicalHistorySection(
                key: Key('medical-history-biomarkers'),
                icon: Icons.show_chart_rounded,
                title: 'Biomarcadores',
                description:
                    'La evolución de tus mediciones y su estudio de origen.',
              ),
              SizedBox(height: 20),
              MedicalHistorySection(
                key: Key('medical-history-documents'),
                icon: Icons.picture_as_pdf_outlined,
                title: 'PDFs cargados',
                description: 'Los análisis de sangre confirmados y los otros estudios que cargaste.',
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Sections share the screen's scroll; their content is inserted in place.
class MedicalHistorySection extends StatelessWidget {
  const MedicalHistorySection({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.child,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: CiclaColors.surface,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: CiclaColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Icon(icon, color: CiclaColors.primary, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: editorialStyle.copyWith(fontSize: 25),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          description,
          style: const TextStyle(color: CiclaColors.muted, height: 1.6),
        ),
        if (child != null) ...[const SizedBox(height: 20), child!],
      ],
    ),
  );
}
