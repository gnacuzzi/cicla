import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../theme/cicla_theme.dart';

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
      return ListTile(
        key: const Key('open-contraception'),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 14,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: CiclaColors.border),
        ),
        tileColor: CiclaColors.surface,
        leading: const Icon(
          Icons.medication_outlined,
          color: CiclaColors.primary,
        ),
        title: Text(
          'Anticonceptivos',
          style: editorialStyle.copyWith(fontSize: 23),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!loading && !failed && current != null) ...[
                Text(
                  current.methodDisplayName,
                  style: const TextStyle(
                    color: CiclaColors.text,
                    fontSize: 16,
                    height: 1.5,
                  ),
                ),
                if (current.methodName != null)
                  Text(
                    current.methodName!,
                    style: const TextStyle(
                      color: CiclaColors.muted,
                      height: 1.5,
                    ),
                  ),
              ] else
                Text(
                  loading
                      ? 'Consultando tu método…'
                      : failed || widget.loadCurrent == null
                      ? 'Ver método e historial'
                      : 'Elegí tu método actual',
                  style: const TextStyle(color: CiclaColors.muted, height: 1.5),
                ),
            ],
          ),
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: widget.enabled ? _open : null,
      );
    },
  );
}
