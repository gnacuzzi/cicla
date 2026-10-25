import 'package:flutter/material.dart';

import '../analysis/file_size_label.dart';
import '../analysis/study_category_style.dart';
import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_theme.dart';
import 'medical_history_state.dart';

class MedicalHistoryDocuments extends StatelessWidget {
  const MedicalHistoryDocuments({
    super.key,
    required this.studies,
    required this.onOpen,
    required this.onEditOtherStudy,
    this.filtered = false,
    this.compact = false,
  });

  final List<MedicalHistoryStudy> studies;
  final ValueChanged<MedicalHistoryStudy> onOpen;
  final ValueChanged<OtherStudy> onEditOtherStudy;
  final bool filtered;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (studies.isEmpty) {
      return Text(
        filtered
            ? 'No hay PDFs para los filtros elegidos.'
            : 'Todavía no tenés PDFs en tu historia médica.',
        style: const TextStyle(color: CiclaColors.muted, height: 1.6),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < studies.length; index++) ...[
          if (index > 0) const SizedBox(height: 12),
          _DocumentTile(
            key: ValueKey(
              'history-document-${studies[index].identity.type.name}-${studies[index].identity.id}',
            ),
            study: studies[index],
            compact: compact,
            onOpen: () => onOpen(studies[index]),
            onEditOtherStudy: onEditOtherStudy,
          ),
        ],
      ],
    );
  }
}

class _DocumentTile extends StatelessWidget {
  const _DocumentTile({
    super.key,
    required this.study,
    required this.onOpen,
    required this.compact,
    required this.onEditOtherStudy,
  });

  final MedicalHistoryStudy study;
  final VoidCallback onOpen;
  final bool compact;
  final ValueChanged<OtherStudy> onEditOtherStudy;

  @override
  Widget build(BuildContext context) {
    final (name, category, icon) = switch (study) {
      MedicalHistoryBloodAnalysis() => (
        study.document.fileName,
        'Análisis de sangre',
        Icons.biotech_outlined,
      ),
      MedicalHistoryOtherStudy(study: final otherStudy) => (
        otherStudy.name,
        otherStudy.category?.label ?? 'Categoría sin informar',
        otherStudy.category?.icon ?? Icons.note_add_outlined,
      ),
    };
    return Material(
      color: CiclaColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: CiclaColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onOpen,
        child: Padding(
          padding: EdgeInsets.all(compact ? 12 : 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: CiclaColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        height: 1.5,
                      ),
                    ),
                    SizedBox(height: compact ? 2 : 6),
                    Text(
                      category,
                      style: const TextStyle(
                        color: CiclaColors.muted,
                        height: 1.5,
                      ),
                    ),
                    Text(
                      shortDateLabel(study.date),
                      style: const TextStyle(
                        color: CiclaColors.muted,
                        height: 1.5,
                      ),
                    ),
                    if (!compact && study.document.fileName != name)
                      Text(
                        study.document.fileName,
                        style: const TextStyle(
                          color: CiclaColors.muted,
                          height: 1.5,
                        ),
                      ),
                    if (!compact) ...[
                      const SizedBox(height: 4),
                      Text(
                        'PDF · ${fileSizeLabel(study.document.sizeBytes)}',
                        style: const TextStyle(
                          color: CiclaColors.muted,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (study case MedicalHistoryOtherStudy(study: final otherStudy))
                IconButton(
                  key: ValueKey('history-edit-other-study-${otherStudy.id}'),
                  tooltip: 'Editar estudio',
                  onPressed: () => onEditOtherStudy(otherStudy),
                  icon: const Icon(Icons.edit_outlined, size: 20),
                )
              else
                const Icon(Icons.chevron_right_rounded, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
