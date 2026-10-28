import 'package:flutter/material.dart';

import '../calendar/calendar_dates.dart';
import '../theme/cicla_theme.dart';
import 'study_style.dart';

/// Single choice between kinds of study, as a three-column grid of tiles.
class StudyTypeGrid<T> extends StatelessWidget {
  const StudyTypeGrid({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelect,
    required this.keyOf,
    this.errorText,
  });

  final List<(T, StudyStyle)> options;
  final T? selected;
  final ValueChanged<T>? onSelect;

  /// Identifies each tile as `study-type-<keyOf(option)>`.
  final String Function(T) keyOf;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: options.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: CiclaSpace.xs,
            crossAxisSpacing: CiclaSpace.xs,
            mainAxisExtent: 96 * scale,
          ),
          itemBuilder: (context, index) {
            final (value, style) = options[index];
            final isSelected = value == selected;
            return Semantics(
              button: true,
              selected: isSelected,
              inMutuallyExclusiveGroup: true,
              label: style.label,
              excludeSemantics: true,
              child: Material(
                color: isSelected
                    ? CiclaColors.surfaceSoft
                    : CiclaColors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(CiclaRadius.md),
                  side: isSelected
                      ? const BorderSide(color: CiclaColors.primary, width: 2)
                      : const BorderSide(color: CiclaColors.border, width: 1.5),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: Key('study-type-${keyOf(value)}'),
                  onTap: onSelect == null ? null : () => onSelect!(value),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        StudyIcon(style, size: 38),
                        const SizedBox(height: CiclaSpace.xs),
                        Text(
                          style.label,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: CiclaText.label.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, CiclaSpace.xs, 4, 0),
            child: Text(
              errorText!,
              style: const TextStyle(
                color: CiclaColors.error,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }
}

/// Read-only field that shows the study date and opens the date picker.
class StudyDateField extends StatelessWidget {
  const StudyDateField({
    super.key,
    required this.date,
    required this.onTap,
    this.errorText,
  });

  final DateTime? date;
  final VoidCallback? onTap;
  final String? errorText;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(CiclaRadius.md),
    child: InputDecorator(
      decoration: InputDecoration(
        errorText: errorText,
        enabled: onTap != null,
        prefixIcon: const Icon(
          Icons.calendar_today_outlined,
          size: 20,
          color: CiclaColors.primaryStrong,
        ),
        suffixIcon: const Icon(Icons.chevron_right_rounded, size: 20),
      ),
      child: Text(
        date == null ? 'Elegir fecha' : dateLabel(date!),
        style: CiclaText.body.copyWith(
          fontWeight: FontWeight.w600,
          color: date == null ? CiclaColors.muted : null,
        ),
      ),
    ),
  );
}
