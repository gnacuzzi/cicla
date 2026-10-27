import 'package:flutter/foundation.dart';

/// Keeps the Inicio and Calendario tabs in step.
///
/// [revision] changes whenever a tab creates, edits or deletes a period, so
/// the other tab reloads. [registerPeriodRequests] lets Inicio ask the
/// calendar to start its "Registrar período" flow.
class CycleSync {
  final revision = ValueNotifier<int>(0);
  final registerPeriodRequests = ValueNotifier<int>(0);

  void periodsChanged() => revision.value++;

  void requestRegisterPeriod() => registerPeriodRequests.value++;

  void dispose() {
    revision.dispose();
    registerPeriodRequests.dispose();
  }
}
