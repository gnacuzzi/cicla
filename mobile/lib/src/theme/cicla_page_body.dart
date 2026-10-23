import 'package:flutter/material.dart';

/// Keeps forms and personal information comfortable to read on wider screens.
class CiclaPageBody extends StatelessWidget {
  const CiclaPageBody({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SizedBox(width: double.infinity, child: child),
      ),
    ),
  );
}
