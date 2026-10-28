import 'package:flutter/foundation.dart';

/// Keeps the shell's tabs in step.
///
/// [revision] changes whenever a tab creates, edits or deletes a period, so
/// Inicio and Calendario reload. Estudios and Historia show and edit the
/// same studies, so [studies] and [history] tell each one to reload when it
/// is entered from the other.
class CycleSync {
  final revision = ValueNotifier<int>(0);
  final studies = ValueNotifier<int>(0);
  final history = ValueNotifier<int>(0);

  void periodsChanged() => revision.value++;

  void dispose() {
    revision.dispose();
    studies.dispose();
    history.dispose();
  }
}
