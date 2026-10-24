import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';
import '../theme/cicla_theme.dart';

class CycleSymptomFrequencyCard extends StatefulWidget {
  const CycleSymptomFrequencyCard({
    super.key,
    required this.frequencies,
    this.compact = false,
    this.emptyMessage = 'No registraste síntomas en este ciclo.',
  });
  final List<SymptomFrequency> frequencies;
  final String emptyMessage;
  final bool compact;

  @override
  State<CycleSymptomFrequencyCard> createState() =>
      _CycleSymptomFrequencyCardState();
}

class _CycleSymptomFrequencyCardState extends State<CycleSymptomFrequencyCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('cycle-symptom-frequencies'),
    padding: EdgeInsets.all(widget.compact ? 0 : 20),
    decoration: widget.compact
        ? null
        : BoxDecoration(
            color: CiclaColors.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: CiclaColors.border),
          ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Síntomas más frecuentes',
          style: editorialStyle.copyWith(fontSize: widget.compact ? 15 : 22),
        ),
        SizedBox(height: widget.compact ? 4 : 16),
        if (widget.frequencies.isEmpty)
          Text(
            widget.emptyMessage,
            style: const TextStyle(color: CiclaColors.muted, height: 1.6),
          ),
        for (final frequency
            in _expanded ? widget.frequencies : widget.frequencies.take(3))
          Padding(
            padding: EdgeInsets.symmetric(vertical: widget.compact ? 2 : 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.spa_outlined,
                  color: CiclaColors.success,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    frequency.symptom,
                    style: const TextStyle(
                      color: CiclaColors.text,
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '${frequency.days} ${frequency.days == 1 ? 'día' : 'días'}',
                  style: const TextStyle(
                    color: CiclaColors.muted,
                    fontSize: 13,
                    height: 1.6,
                  ),
                ),
              ],
            ),
          ),
        if (widget.frequencies.length > 3) ...[
          const SizedBox(height: 8),
          TextButton(
            key: const Key('toggle-cycle-frequencies'),
            onPressed: () => setState(() => _expanded = !_expanded),
            child: Text(
              _expanded
                  ? 'Ver menos'
                  : 'Ver todos (${widget.frequencies.length})',
            ),
          ),
        ],
      ],
    ),
  );
}
