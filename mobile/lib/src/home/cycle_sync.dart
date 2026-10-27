import 'package:flutter/foundation.dart';

/// Keeps the Inicio and Calendario tabs in step.
///
/// [revision] changes whenever a tab creates, edits or deletes a period, so
/// the other tab reloads.
class CycleSync {
  final revision = ValueNotifier<int>(0);

  void periodsChanged() => revision.value++;

  void dispose() {
    revision.dispose();
  }
}
