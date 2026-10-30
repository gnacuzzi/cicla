import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_theme.dart';
import 'blood_analysis_detail_screen.dart';
import 'other_study_detail_screen.dart';
import 'study_style.dart';

/// One row of a study list: a confirmed analysis or another study.
class StudyListEntry {
  const StudyListEntry._({
    this.analysis,
    this.other,
    this.summary,
    required this.date,
  });

  StudyListEntry.summary(StudySummaryData value)
    : this._(summary: value, other: value.otherStudy, date: value.date);

  StudyListEntry.analysis(BloodAnalysis analysis)
    : this._(analysis: analysis, date: analysis.date);

  StudyListEntry.other(OtherStudy study)
    : this._(other: study, date: study.studyDate);

  final StudySummaryData? summary;
  bool get isAnalysis => summary?.isAnalysis ?? (analysis != null);
  int get id => summary?.id ?? analysis?.id ?? other!.id;
  final BloodAnalysis? analysis;
  final OtherStudy? other;
  final DateTime? date;

  int get _id => id;

  StudyStyle get style => other?.style ?? StudyStyle.bloodAnalysis;

  String get title => other?.displayTitle ?? StudyStyle.bloodAnalysis.label;

  String get meta {
    final date = this.date;
    final when = date == null
        ? 'Fecha sin informar'
        : '${date.day} de ${monthNames[date.month - 1]}';
    if (!isAnalysis) return when;
    final count = summary?.resultCount ?? analysis!.results.length;
    return '$when · $count ${count == 1 ? 'resultado' : 'resultados'}';
  }

  Key get key =>
      isAnalysis ? Key('blood-analysis-$id') : Key('other-study-$id');

  /// Undated studies go last; ties keep the most recently created first.
  static int newestFirst(StudyListEntry a, StudyListEntry b) {
    final aDate = a.date;
    final bDate = b.date;
    if (aDate == null && bDate == null) return b._id.compareTo(a._id);
    if (aDate == null) return 1;
    if (bDate == null) return -1;
    final byDate = bDate.compareTo(aDate);
    return byDate == 0 ? b._id.compareTo(a._id) : byDate;
  }
}

/// Opens the entry's detail. Completes with `true` when the study was deleted.
Future<bool?> openStudyDetail(
  BuildContext context,
  CiclaApiClient apiClient,
  StudyListEntry entry,
) => Navigator.of(context).push<bool>(
  MaterialPageRoute(
    builder: (_) => entry.isAnalysis
        ? BloodAnalysisDetailScreen(apiClient: apiClient, analysisId: entry.id)
        : OtherStudyDetailScreen(apiClient: apiClient, study: entry.other!),
  ),
);

/// Entries grouped under their year, as a header and a card per year.
class StudyYearSections extends StatelessWidget {
  const StudyYearSections({
    super.key,
    required this.entries,
    required this.onOpen,
    this.keyOf,
  });

  /// Sorted newest first.
  final List<StudyListEntry> entries;
  final ValueChanged<StudyListEntry> onOpen;
  final Key Function(StudyListEntry)? keyOf;

  @override
  Widget build(BuildContext context) {
    final years = <String, List<StudyListEntry>>{};
    for (final entry in entries) {
      final year = entry.date?.year.toString() ?? 'Sin fecha';
      years.putIfAbsent(year, () => []).add(entry);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final MapEntry(key: year, value: entries) in years.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
            child: Semantics(
              header: true,
              child: Text(
                year.toUpperCase(),
                style: CiclaText.secondary.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                ),
              ),
            ),
          ),
          StudyListCard(entries: entries, onOpen: onOpen, keyOf: keyOf),
          const SizedBox(height: CiclaSpace.md),
        ],
      ],
    );
  }
}

/// White card with one row per study: type icon, title, date and chevron.
class StudyListCard extends StatelessWidget {
  const StudyListCard({
    super.key,
    required this.entries,
    required this.onOpen,
    this.keyOf,
  });

  final List<StudyListEntry> entries;
  final ValueChanged<StudyListEntry> onOpen;

  /// Identifies each row; defaults to the entry's own [StudyListEntry.key].
  final Key Function(StudyListEntry)? keyOf;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: CiclaColors.surface,
      borderRadius: BorderRadius.circular(CiclaRadius.lg),
      boxShadow: CiclaShadows.card,
    ),
    clipBehavior: Clip.antiAlias,
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        children: [
          for (final (index, entry) in entries.indexed) ...[
            if (index > 0)
              const Divider(
                height: 1,
                indent: 16,
                endIndent: 16,
                color: CiclaColors.border,
              ),
            StudyListRow(
              key: keyOf?.call(entry) ?? entry.key,
              entry: entry,
              onTap: () => onOpen(entry),
            ),
          ],
        ],
      ),
    ),
  );
}

class StudyListRow extends StatelessWidget {
  const StudyListRow({super.key, required this.entry, required this.onTap});

  final StudyListEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          StudyIcon(entry.style),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: CiclaText.body.copyWith(
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(entry.meta, style: CiclaText.secondary),
              ],
            ),
          ),
          const SizedBox(width: CiclaSpace.xs),
          const Icon(
            Icons.chevron_right_rounded,
            color: CiclaColors.muted,
            size: 20,
          ),
        ],
      ),
    ),
  );
}
