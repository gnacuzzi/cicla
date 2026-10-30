import 'package:flutter/material.dart';

import '../analysis/study_list.dart';
import '../theme/cicla_theme.dart';
import 'medical_history_state.dart';

extension MedicalHistoryStudyEntry on MedicalHistoryStudy {
  StudyListEntry get entry => switch (this) {
    MedicalHistoryProjectedStudy(:final summary) => StudyListEntry.summary(
      summary,
    ),
    MedicalHistoryBloodAnalysis(:final analysis) => StudyListEntry.analysis(
      analysis,
    ),
    MedicalHistoryOtherStudy(:final study) => StudyListEntry.other(study),
  };
}

Key historyStudyKey(StudyListEntry entry) => entry.isAnalysis
    ? Key('history-document-bloodAnalysis-${entry.id}')
    : Key('history-document-otherStudy-${entry.id}');

/// The history's studies, as one card or grouped by year with [byYear].
class MedicalHistoryDocuments extends StatelessWidget {
  const MedicalHistoryDocuments({
    super.key,
    required this.studies,
    required this.onOpen,
    this.filtered = false,
    this.byYear = false,
  });

  final List<MedicalHistoryStudy> studies;
  final ValueChanged<StudyListEntry> onOpen;
  final bool filtered;
  final bool byYear;

  @override
  Widget build(BuildContext context) {
    if (studies.isEmpty) {
      return MedicalHistoryEmptyCard(
        filtered
            ? 'No hay estudios para los filtros elegidos.'
            : 'Todavía no tenés estudios en tu historia médica.',
      );
    }
    final entries = [for (final study in studies) study.entry];
    return byYear
        ? StudyYearSections(
            entries: entries,
            onOpen: onOpen,
            keyOf: historyStudyKey,
          )
        : StudyListCard(
            entries: entries,
            onOpen: onOpen,
            keyOf: historyStudyKey,
          );
  }
}

/// White card holding only an explanation, for a section without records.
class MedicalHistoryEmptyCard extends StatelessWidget {
  const MedicalHistoryEmptyCard(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    decoration: BoxDecoration(
      color: CiclaColors.surface,
      borderRadius: BorderRadius.circular(CiclaRadius.lg),
      boxShadow: CiclaShadows.card,
    ),
    child: Text(message, style: CiclaText.secondary),
  );
}
