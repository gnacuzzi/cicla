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

  group('changes', () {
    test('nothing changes when the days match the saved periods', () {
      final saved = [period(1, '2026-10-13')];
      final changes = PeriodSelection.changes(
        saved,
        PeriodSelection.daysOf(saved),
      );
      expect(changes.isEmpty, isTrue);
      expect(changes.removesDays, isFalse);
    });

    test('creates, updates and deletes so periods match the days', () {
      final saved = [period(1, '2026-09-01'), period(2, '2026-10-13')];
      final changes = PeriodSelection.changes(saved, {
        ...range(d(10, 13), 7),
        ...range(d(11, 1), 5),
      });
      expect(changes.deletes, [1]);
      expect(changes.updates.single.id, 2);
      expect(changes.updates.single.end, d(10, 19));
      expect(changes.creates.single.start, d(11, 1));
      expect(changes.creates.single.days, 5);
      expect(changes.removesDays, isTrue);
    });

    test('periods joined by filled days merge into the earliest one', () {
      final saved = [period(1, '2026-10-01', 3), period(2, '2026-10-06', 3)];
      final changes = PeriodSelection.changes(saved, range(d(10, 1), 8));
      expect(changes.updates.single.id, 1);
      expect(changes.updates.single.end, d(10, 8));
      expect(changes.deletes, [2]);
      expect(changes.creates, isEmpty);
      expect(changes.removesDays, isFalse);
    });
  });
}
