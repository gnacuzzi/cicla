import '../api/cicla_api_client.dart';

/// Rules of the period editor: periods are runs of marked days, so they can
/// never overlap.
abstract final class PeriodSelection {
  /// A tap this many days or fewer from a period joins it.
  static const joinGap = 5;

  /// Length of a new period started by a lone tap.
  static const newLength = 5;

  static DateTime _day(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  static DateTime _plus(DateTime date, int days) =>
      DateTime(date.year, date.month, date.day + days);

  static int _between(DateTime from, DateTime to) => DateTime.utc(
    to.year,
    to.month,
    to.day,
  ).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

  /// Every day of the given periods.
  static Set<DateTime> daysOf(Iterable<PeriodRegistration> periods) => {
    for (final period in periods) ...period.menstruationDates,
  };

  /// Contiguous runs of [days], earliest first.
  static List<({DateTime start, int days})> runsOf(Set<DateTime> days) {
    final sorted = days.map(_day).toSet().toList()..sort();
    final runs = <({DateTime start, int days})>[];
    for (final day in sorted) {
      if (runs.isNotEmpty &&
          _between(_plus(runs.last.start, runs.last.days - 1), day) == 1) {
        runs.last = (start: runs.last.start, days: runs.last.days + 1);
      } else {
        runs.add((start: day, days: 1));
      }
    }
    return runs;
  }

  /// Applies a tap on [tapped] to [selected]:
  /// - a marked first or last day comes off; a marked middle day ends the
  ///   period the day before, so a period never splits in two;
  /// - an empty day up to [joinGap] days after a period extends it, or up to
  ///   [joinGap] days before one makes it start earlier, filling the gap;
  /// - any other empty day starts a new period of [newLength] days.
  static Set<DateTime> toggle(Set<DateTime> selected, DateTime tapped) {
    final day = _day(tapped);
    final next = {...selected};
    final runs = runsOf(selected);
    for (final run in runs) {
      final end = _plus(run.start, run.days - 1);
      if (day.isBefore(run.start) || day.isAfter(end)) continue;
      if (day == run.start || day == end) {
        next.remove(day);
      } else {
        for (var d = day; !d.isAfter(end); d = _plus(d, 1)) {
          next.remove(d);
        }
      }
      return next;
    }
    ({DateTime start, int days})? before, after;
    for (final run in runs) {
      final end = _plus(run.start, run.days - 1);
      if (end.isBefore(day)) before = run;
      if (after == null && run.start.isAfter(day)) after = run;
    }
    if (before != null) {
      final end = _plus(before.start, before.days - 1);
      if (_between(end, day) <= joinGap) {
        for (var d = _plus(end, 1); !d.isAfter(day); d = _plus(d, 1)) {
          next.add(d);
        }
        return next;
      }
    }
    if (after != null && _between(day, after.start) <= joinGap) {
      for (var d = day; d.isBefore(after.start); d = _plus(d, 1)) {
        next.add(d);
      }
      return next;
    }
    for (var i = 0; i < newLength; i++) {
      final d = _plus(day, i);
      if (after != null && !d.isBefore(after.start)) break;
      next.add(d);
    }
    return next;
  }

  static bool hasChanges(
    List<PeriodRegistration> saved,
    Set<DateTime> selected,
  ) {
    final savedDays = daysOf(saved);
    return savedDays.length != selected.length ||
        savedDays.any((day) => !selected.contains(day));
  }

  /// Some saved period loses days, which removes their symptoms.
  static bool removesSavedDays(
    List<PeriodRegistration> saved,
    Set<DateTime> selected,
  ) => daysOf(saved).any((day) => !selected.contains(day));
}
