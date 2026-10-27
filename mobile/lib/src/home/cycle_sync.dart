import 'package:flutter/foundation.dart';

/// Keeps the Inicio and Calendario tabs in step.
///
/// [revision] changes whenever a tab creates, edits or deletes a period, so
/// the other tab reloads. [openDayRequests] lets Inicio ask the calendar to
/// open a day's period sheet (to register or to see that period).
class CycleSync {
  final revision = ValueNotifier<int>(0);

  /// Each request carries a counter so asking twice for one day still fires.
  final openDayRequests = ValueNotifier<(int, DateTime)?>(null);
  int _requests = 0;

  void periodsChanged() => revision.value++;

  void requestOpenDay(DateTime day) =>
      openDayRequests.value = (++_requests, day);

  void dispose() {
    revision.dispose();
    openDayRequests.dispose();
  }
}
