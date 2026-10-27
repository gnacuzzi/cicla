import 'package:flutter/material.dart';

import 'cicla_theme.dart';

enum CiclaBannerTone { info, error }

/// Inline message inside a form or a section, with optional follow-ups.
class CiclaBanner extends StatelessWidget {
  const CiclaBanner({
    super.key,
    required this.message,
    this.tone = CiclaBannerTone.info,
    this.icon,
    this.children = const [],
  });
  final String message;
  final CiclaBannerTone tone;
  final IconData? icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final error = tone == CiclaBannerTone.error;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(CiclaSpace.md),
      decoration: BoxDecoration(
        color: error ? CiclaColors.errorSoft : CiclaColors.surfaceSoft,
        borderRadius: BorderRadius.circular(CiclaRadius.md),
        border: error ? null : Border.all(color: CiclaColors.borderStrong),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icon ??
                    (error ? Icons.error_outline : Icons.info_outline_rounded),
                size: 20,
                color: error ? CiclaColors.error : CiclaColors.primaryStrong,
              ),
              const SizedBox(width: CiclaSpace.sm),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    message,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      fontWeight: FontWeight.w600,
                      color: error ? CiclaColors.onErrorSoft : CiclaColors.text,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (children.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 20 + CiclaSpace.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: children,
              ),
            ),
        ],
      ),
    );
  }
}
