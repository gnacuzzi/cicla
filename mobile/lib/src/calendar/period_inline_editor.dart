import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../theme/cicla_banner.dart';
import '../theme/cicla_theme.dart';
import 'calendar_dates.dart';
import 'period_delete_dialog.dart';

/// Pending start and duration of a registered period. The screen that shows
/// [InlinePeriodEditor] owns the save and discard actions, so nothing in the
/// card moves while editing.
class PeriodEditController extends ChangeNotifier {
  PeriodEditController(this._period, this.apiClient)
    : start = _period.start,
      days = _period.durationDays;

  static const maxDays = 30;
  final CiclaApiClient apiClient;
  PeriodRegistration _period;
  DateTime start;
  int days;
  bool saving = false, failed = false;

  PeriodRegistration get period => _period;

  DateTime get end => DateTime(start.year, start.month, start.day + days - 1);

  bool get dirty => start != _period.start || days != _period.durationDays;

  void _update(VoidCallback change) {
    change();
    failed = false;
    notifyListeners();
  }

  /// Moving the start keeps the last day, so only the start shifts.
  void moveStart(int step) => _update(() {
    final last = end;
    start = DateTime(start.year, start.month, start.day + step);
    days =
        DateTime.utc(
          last.year,
          last.month,
          last.day,
        ).difference(DateTime.utc(start.year, start.month, start.day)).inDays +
        1;
  });

  void changeDays(int step) => _update(() => days += step);

  void discard() => _update(() {
    start = _period.start;
    days = _period.durationDays;
  });

  /// Starts over from a period saved elsewhere.
  void reset(PeriodRegistration period) {
    _period = period;
    discard();
  }

  /// Saves the pending dates, asking first when days with symptoms would be
  /// removed. Returns the saved period, or null when cancelled or failed.
  Future<PeriodRegistration?> save(BuildContext context) async {
    if (saving || !dirty) return null;
    saving = true;
    failed = false;
    notifyListeners();
    try {
      final removesDays =
          start.isAfter(_period.start) || end.isBefore(_period.end);
      if (removesDays && !await confirmPeriodSymptomRemoval(context)) {
        return null;
      }
      final updated = await apiClient.updatePeriodDates(
        _period.id,
        startDate: start,
        endDate: end,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Período actualizado')));
      }
      reset(updated);
      return updated;
    } catch (_) {
      failed = true;
      return null;
    } finally {
      saving = false;
      notifyListeners();
    }
  }
}

/// Start and duration of a registered period, adjusted in place with -/+
/// a day at a time.
class InlinePeriodEditor extends StatelessWidget {
  const InlinePeriodEditor({super.key, required this.controller});

  final PeriodEditController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final enabled = !controller.saving;
      final days = controller.days;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Row(
            icon: Icons.water_drop_outlined,
            color: CiclaColors.menstruation,
            background: CiclaColors.menstruationSoft,
            label: 'Inicio de período',
            value: dateLabel(controller.start),
            valueKey: const Key('registration-date'),
            less: _Step(
              key: const Key('period-start-earlier'),
              tooltip: 'Empezó un día antes',
              icon: Icons.chevron_left_rounded,
              onPressed: enabled ? () => controller.moveStart(-1) : null,
            ),
            more: _Step(
              key: const Key('period-start-later'),
              tooltip: 'Empezó un día después',
              icon: Icons.chevron_right_rounded,
              onPressed: enabled && days > 1
                  ? () => controller.moveStart(1)
                  : null,
            ),
          ),
          const Divider(height: 1, color: CiclaColors.border),
          _Row(
            icon: Icons.schedule_rounded,
            color: CiclaColors.primaryStrong,
            background: CiclaColors.surfaceSoft,
            label: 'Hasta el ${dateLabel(controller.end)}, inclusive.',
            value: 'Duración: $days ${days == 1 ? 'día' : 'días'}',
            valueKey: const Key('period-duration'),
            labelBelow: true,
            less: _Step(
              key: const Key('period-duration-less'),
              tooltip: 'Un día menos',
              icon: Icons.remove_rounded,
              onPressed: enabled && days > 1
                  ? () => controller.changeDays(-1)
                  : null,
            ),
            more: _Step(
              key: const Key('period-duration-more'),
              tooltip: 'Un día más',
              icon: Icons.add_rounded,
              onPressed: enabled && days < PeriodEditController.maxDays
                  ? () => controller.changeDays(1)
                  : null,
            ),
          ),
          if (controller.failed) ...[
            const CiclaBanner(
              message: 'No pudimos guardar el período. Intentá de nuevo.',
              tone: CiclaBannerTone.error,
            ),
            const SizedBox(height: CiclaSpace.sm),
          ],
        ],
      );
    },
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.color,
    required this.background,
    required this.label,
    required this.value,
    required this.valueKey,
    required this.less,
    required this.more,
    this.labelBelow = false,
  });
  final IconData icon;
  final Color color, background;
  final String label, value;
  final Key valueKey;
  final Widget less, more;
  final bool labelBelow;

  @override
  Widget build(BuildContext context) {
    final valueText = Text(
      value,
      key: valueKey,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
    );
    final labelText = Text(label, style: CiclaText.secondary);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: CiclaSpace.sm),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(CiclaRadius.sm),
            ),
            child: Icon(icon, size: 20, color: color),
          ),
          const SizedBox(width: CiclaSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: labelBelow
                  ? [valueText, const SizedBox(height: 2), labelText]
                  : [labelText, const SizedBox(height: 2), valueText],
            ),
          ),
          less,
          const SizedBox(width: CiclaSpace.xxs),
          more,
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });
  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: CiclaColors.surfaceSoft,
      foregroundColor: CiclaColors.primaryStrong,
      minimumSize: const Size(44, 44),
    ),
    icon: Icon(icon, size: 20),
  );
}
