import 'package:cicla_mobile/src/api/cicla_api_client.dart';
import 'package:cicla_mobile/src/calendar/period_selection.dart';
import 'package:flutter_test/flutter_test.dart';

DateTime d(int month, int day) => DateTime(2026, month, day);

Set<DateTime> range(DateTime start, int days) => {
  for (var i = 0; i < days; i++)
    DateTime(start.year, start.month, start.day + i),
};

PeriodRegistration period(int id, String start, [int days = 5]) =>
    PeriodRegistration(
      id: id,
      patientId: 1,
      startDate: start,
      durationDays: days,
    );

void main() {
  group('toggle', () {
    final saved = range(d(10, 13), 5); // 13–17 Oct

    test('a lone day starts a new five-day period', () {
      expect(PeriodSelection.toggle({}, d(10, 1)), range(d(10, 1), 5));
      // Six days after the end: new period, not an extension.
      expect(PeriodSelection.toggle(saved, d(10, 23)), {
        ...saved,
        ...range(d(10, 23), 5),
      });
      // Six days before the start: new period that does not touch it.
      expect(PeriodSelection.toggle(saved, d(10, 7)), {
        ...saved,
        ...range(d(10, 7), 5),
      });
    });

    test('up to five days after the end extends the period', () {
      expect(PeriodSelection.toggle(saved, d(10, 22)), range(d(10, 13), 10));
      expect(PeriodSelection.toggle(saved, d(10, 18)), range(d(10, 13), 6));
    });

    test('up to five days before the start moves it earlier', () {
      expect(PeriodSelection.toggle(saved, d(10, 8)), range(d(10, 8), 10));
    });

    test('a new period never runs into the next one', () {
      final next = range(d(10, 20), 3);
      expect(PeriodSelection.toggle(next, d(10, 14)), {
        ...next,
        ...range(d(10, 14), 5),
      });
    });

    test('marked edges come off; a middle day ends the period early', () {
      expect(PeriodSelection.toggle(saved, d(10, 17)), range(d(10, 13), 4));
      expect(PeriodSelection.toggle(saved, d(10, 13)), range(d(10, 14), 4));
      expect(PeriodSelection.toggle(saved, d(10, 15)), range(d(10, 13), 2));
    });
  });

  group('saved comparison', () {
    test('nothing changes when the days match the saved periods', () {
      final saved = [period(1, '2026-10-13')];
      final selected = PeriodSelection.daysOf(saved);
      expect(PeriodSelection.hasChanges(saved, selected), isFalse);
      expect(PeriodSelection.removesSavedDays(saved, selected), isFalse);
    });

    test('detects added and removed days without reconciling period ids', () {
      final saved = [period(1, '2026-10-13')];
      expect(PeriodSelection.hasChanges(saved, range(d(10, 13), 7)), isTrue);
      expect(
        PeriodSelection.removesSavedDays(saved, range(d(10, 13), 7)),
        isFalse,
      );
      expect(
        PeriodSelection.removesSavedDays(saved, range(d(10, 13), 3)),
        isTrue,
      );
    });

    test('turns marked days into inclusive ranges for the API', () {
      final runs = PeriodSelection.runsOf({
        ...range(d(10, 1), 8),
        ...range(d(10, 20), 3),
      });
      expect(runs, [(start: d(10, 1), days: 8), (start: d(10, 20), days: 3)]);
    });
  });
}
