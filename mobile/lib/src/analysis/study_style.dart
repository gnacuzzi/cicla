import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../theme/cicla_theme.dart';

/// Icon and colors that identify a kind of study across the app.
class StudyStyle {
  const StudyStyle({
    required this.label,
    required this.icon,
    required this.ink,
    required this.tint,
  });

  final String label;
  final IconData icon;
  final Color ink;
  final Color tint;

  static const bloodAnalysis = StudyStyle(
    label: 'Análisis de sangre',
    icon: Icons.bloodtype_outlined,
    ink: CiclaColors.menstruation,
    tint: CiclaColors.softRose,
  );
}

const _blue = Color(0xFF2F6DB0);
const _blueSoft = Color(0xFFE3EEF9);

extension StudyCategoryStyle on OtherStudyCategory {
  StudyStyle get style => switch (this) {
    OtherStudyCategory.ultrasound => const StudyStyle(
      label: 'Ecografía',
      icon: Icons.waves_rounded,
      ink: CiclaColors.lilac,
      tint: CiclaColors.lilacSoft,
    ),
    OtherStudyCategory.mammography => const StudyStyle(
      label: 'Mamografía',
      icon: Icons.radar_rounded,
      ink: Color(0xFFB4561E),
      tint: Color(0xFFFFF0E6),
    ),
    OtherStudyCategory.papSmear => const StudyStyle(
      label: 'PAP',
      icon: Icons.biotech_outlined,
      ink: CiclaColors.success,
      tint: Color(0xFFE4F1ED),
    ),
    OtherStudyCategory.colposcopy => const StudyStyle(
      label: 'Colposcopía',
      icon: Icons.visibility_outlined,
      ink: _blue,
      tint: _blueSoft,
    ),
    OtherStudyCategory.mri => const StudyStyle(
      label: 'Resonancia',
      icon: Icons.donut_large_rounded,
      ink: CiclaColors.lilac,
      tint: CiclaColors.lilacSoft,
    ),
    OtherStudyCategory.ctScan => const StudyStyle(
      label: 'Tomografía',
      icon: Icons.layers_outlined,
      ink: _blue,
      tint: _blueSoft,
    ),
    OtherStudyCategory.xRay => const StudyStyle(
      label: 'Radiografía',
      icon: Icons.accessibility_new_rounded,
      ink: CiclaColors.muted,
      tint: Color(0xFFF1ECEE),
    ),
    OtherStudyCategory.other => const StudyStyle(
      label: 'Otro',
      icon: Icons.description_outlined,
      ink: Color(0xFF7A6200),
      tint: Color(0xFFFBF1CF),
    ),
  };

  IconData get icon => style.icon;
}

extension OtherStudyStyle on OtherStudy {
  StudyStyle get style => (category ?? OtherStudyCategory.other).style;

  /// Studies are named after their type; only "Otro" shows the name given to it.
  String get displayTitle => switch (category) {
    null || OtherStudyCategory.other => name,
    final category => category.style.label,
  };
}

/// Round badge with the study's icon on its tint.
class StudyIcon extends StatelessWidget {
  const StudyIcon(this.style, {super.key, this.size = 44});

  final StudyStyle style;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: style.tint, shape: BoxShape.circle),
    child: Icon(style.icon, color: style.ink, size: size / 2),
  );
}

/// Round white icon button for a detail screen's header.
class StudyHeaderAction extends StatelessWidget {
  const StudyHeaderAction({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      boxShadow: CiclaShadows.card,
    ),
    child: IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: CiclaColors.surface,
        disabledBackgroundColor: CiclaColors.surface,
        minimumSize: const Size(44, 44),
      ),
      icon: Icon(icon, size: 20, color: color),
    ),
  );
}

/// Small uppercase heading between the cards of a study screen.
class StudySectionTitle extends StatelessWidget {
  const StudySectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Semantics(
      header: true,
      child: Text(
        text.toUpperCase(),
        style: CiclaText.secondary.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 1,
        ),
      ),
    ),
  );
}
