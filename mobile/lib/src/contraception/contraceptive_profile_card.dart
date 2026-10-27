import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../calendar/calendar_dates.dart';
import '../theme/cicla_theme.dart';
import 'contraceptive_style.dart';

typedef _CurrentMethod = ({ContraceptiveSelection? selection, bool failed});

class ContraceptiveProfileCard extends StatefulWidget {
  const ContraceptiveProfileCard({
    super.key,
    required this.loadCurrent,
    required this.onOpen,
    this.enabled = true,
  });

  final Future<ContraceptiveSelection?> Function()? loadCurrent;
  final Future<void> Function() onOpen;
  final bool enabled;

  @override
  State<ContraceptiveProfileCard> createState() =>
      _ContraceptiveProfileCardState();
}

class _ContraceptiveProfileCardState extends State<ContraceptiveProfileCard> {
  late Future<_CurrentMethod> _selection = _loadCurrent();
  bool _opening = false;

  Future<_CurrentMethod> _loadCurrent() async {
    try {
      return (selection: await widget.loadCurrent?.call(), failed: false);
    } catch (_) {
      return (selection: null, failed: true);
    }
  }

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    try {
      await widget.onOpen();
      if (mounted) {
        setState(() {
          _selection = _loadCurrent();
        });
      }
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_CurrentMethod>(
    future: _selection,
    builder: (context, snapshot) {
      final current = snapshot.data?.selection;
      final failed = snapshot.data?.failed ?? false;
      final loading = snapshot.connectionState == ConnectionState.waiting;
      final radius = BorderRadius.circular(CiclaRadius.lg);
      return DecoratedBox(
        decoration: BoxDecoration(
          color: CiclaColors.surface,
          borderRadius: radius,
          boxShadow: CiclaShadows.card,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: const Key('open-contraception'),
            borderRadius: radius,
            onTap: widget.enabled ? _open : null,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: CiclaColors.lilacSoft,
                      borderRadius: BorderRadius.circular(CiclaRadius.sm),
                    ),
                    child: Icon(
                      contraceptiveIcon(current?.methodCode ?? ''),
                      size: 20,
                      color: CiclaColors.lilac,
                    ),
                  ),
                  const SizedBox(width: CiclaSpace.sm + 2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ANTICONCEPTIVO',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: CiclaColors.muted),
                        ),
                        const SizedBox(height: 2),
                        if (!loading && !failed && current != null) ...[
                          Text(
                            contraceptiveLabel(
                              current.methodDisplayName,
                              current.methodName,
                            ),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Desde el ${dateLabel(current.selectedAt.toLocal())}',
                            style: CiclaText.secondary,
                          ),
                        ] else
                          Text(
                            loading
                                ? 'Consultando tu método…'
                                : failed || widget.loadCurrent == null
                                ? 'Ver método e historial'
                                : 'Elegí tu método actual',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: CiclaColors.muted,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
