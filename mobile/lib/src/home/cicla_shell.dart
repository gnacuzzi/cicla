import 'package:flutter/material.dart';

import '../analysis/blood_analysis_history_screen.dart';
import '../api/cicla_api_client.dart';
import '../calendar/cycle_calendar_screen.dart';
import '../config/app_config.dart';
import '../history/medical_history_screen.dart';
import '../theme/cicla_theme.dart';
import 'cycle_sync.dart';
import 'home_screen.dart';

class _Tab {
  const _Tab(this.id, this.label, this.icon, this.activeIcon);
  final String id, label;
  final IconData icon, activeIcon;
}

const _tabs = [
  _Tab('inicio', 'Inicio', Icons.home_outlined, Icons.home_rounded),
  _Tab(
    'calendario',
    'Calendario',
    Icons.calendar_today_outlined,
    Icons.calendar_month_rounded,
  ),
  _Tab('estudios', 'Estudios', Icons.science_outlined, Icons.science_rounded),
  _Tab(
    'historia',
    'Historia',
    Icons.assignment_outlined,
    Icons.assignment_rounded,
  ),
  _Tab('perfil', 'Perfil', Icons.person_outline_rounded, Icons.person_rounded),
];

/// Signed-in shell: five tabs, each with its own navigation stack so a
/// detail stays open when switching tabs, as in classic iOS apps.
class CiclaShell extends StatefulWidget {
  const CiclaShell({
    super.key,
    required this.config,
    required this.apiClient,
    required this.firstName,
    required this.profile,
    this.today,
  });

  final AppConfig config;
  final CiclaApiClient apiClient;
  final String firstName;
  final Widget profile;
  final DateTime? today;

  @override
  State<CiclaShell> createState() => _CiclaShellState();
}

class _CiclaShellState extends State<CiclaShell> {
  final _sync = CycleSync();
  late final _firstName = ValueNotifier(widget.firstName);
  final _navigators = List.generate(
    _tabs.length,
    (_) => GlobalKey<NavigatorState>(),
  );
  // Inicio and Calendario share data, so both start right away; the rest
  // load the first time they are opened.
  final _visited = <int>{0, 1};
  int _index = 0;

  @override
  void didUpdateWidget(CiclaShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    _firstName.value = widget.firstName;
  }

  @override
  void dispose() {
    _sync.dispose();
    _firstName.dispose();
    super.dispose();
  }

  void _select(int index) {
    if (index == _index) {
      _navigators[index].currentState?.popUntil((route) => route.isFirst);
      return;
    }
    // Estudios and Historia can edit or delete periods; refresh the cycle
    // tabs when coming back from them.
    final fromRecords = _index == 2 || _index == 3;
    setState(() {
      _index = index;
      _visited.add(index);
    });
    if (fromRecords && index <= 1) _sync.periodsChanged();
    if (fromRecords && index == 2) _sync.studies.value++;
    if (fromRecords && index == 3) _sync.history.value++;
  }

  Widget _root(int index) => switch (index) {
    0 => HomeScreen(
      apiClient: widget.apiClient,
      firstName: _firstName,
      sync: _sync,
      today: widget.today,
      onOpenCalendar: () => _select(1),
    ),
    1 => CycleCalendarScreen(
      config: widget.config,
      apiClient: widget.apiClient,
      today: widget.today,
      sync: _sync,
    ),
    2 => BloodAnalysisHistoryScreen(
      apiClient: widget.apiClient,
      refresh: _sync.studies,
    ),
    3 => MedicalHistoryScreen(
      apiClient: widget.apiClient,
      refresh: _sync.history,
    ),
    _ => widget.profile,
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const Key('cicla-shell'),
    body: CycleSyncScope(
      sync: _sync,
      child: Stack(
        children: [
          for (var i = 0; i < _tabs.length; i++)
            Offstage(
              offstage: i != _index,
              child: TickerMode(
                enabled: i == _index,
                child: !_visited.contains(i)
                    ? const SizedBox.shrink()
                    : NavigatorPopHandler(
                        enabled: i == _index,
                        onPopWithResult: (_) =>
                            _navigators[i].currentState?.maybePop(),
                        child: Navigator(
                          key: _navigators[i],
                          onGenerateRoute: (_) =>
                              MaterialPageRoute(builder: (_) => _root(i)),
                        ),
                      ),
              ),
            ),
        ],
      ),
    ),
    bottomNavigationBar: _CiclaTabBar(index: _index, onSelect: _select),
  );
}

class _CiclaTabBar extends StatelessWidget {
  const _CiclaTabBar({required this.index, required this.onSelect});
  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: CiclaColors.surface.withValues(alpha: 0.96),
      border: const Border(top: BorderSide(color: CiclaColors.border)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(
          children: [
            for (var i = 0; i < _tabs.length; i++)
              Expanded(
                child: _TabItem(
                  tab: _tabs[i],
                  selected: i == index,
                  onTap: () => onSelect(i),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.tab,
    required this.selected,
    required this.onTap,
  });
  final _Tab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? CiclaColors.primary : CiclaColors.muted;
    return Semantics(
      selected: selected,
      button: true,
      child: InkResponse(
        key: Key('tab-${tab.id}'),
        onTap: onTap,
        radius: 36,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                selected ? tab.activeIcon : tab.icon,
                color: color,
                size: 24,
              ),
              const SizedBox(height: 3),
              Text(
                tab.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: ciclaFontFamily,
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
