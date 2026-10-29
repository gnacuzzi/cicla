import 'package:flutter/widgets.dart';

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

/// Makes the shell's [CycleSync] reachable from screens pushed in any tab,
/// such as a period's detail opened from Inicio or Historia.
class CycleSyncScope extends InheritedWidget {
  const CycleSyncScope({super.key, required this.sync, required super.child});

  final CycleSync sync;

  /// Null outside the shell, for example in a screen tested on its own.
  static CycleSync? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<CycleSyncScope>()?.sync;

  @override
  bool updateShouldNotify(CycleSyncScope oldWidget) => sync != oldWidget.sync;
}
