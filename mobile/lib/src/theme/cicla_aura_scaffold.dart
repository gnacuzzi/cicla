import 'package:flutter/material.dart';

import 'cicla_aura.dart';
import 'cicla_theme.dart';

/// Page shell for the access flow (login, registration, password recovery):
/// hero aura, optional round back button, scrolling content and a footer
/// that stays at the bottom when there is room.
class CiclaAuraScaffold extends StatelessWidget {
  const CiclaAuraScaffold({
    super.key,
    required this.children,
    this.footer,
    this.showBack = false,
    this.onBack,
    this.scrollKey,
  });
  final List<Widget> children;
  final Widget? footer;
  final bool showBack;

  /// Back action; the button is disabled while it is null.
  final VoidCallback? onBack;
  final Key? scrollKey;

  @override
  Widget build(BuildContext context) {
    final top = showBack ? CiclaSpace.xs : CiclaSpace.xxl;
    return Scaffold(
      body: CiclaAuraBackground(
        child: SafeArea(
          child: Column(
            children: [
              if (showBack)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      CiclaSpace.md,
                      CiclaSpace.xs,
                      CiclaSpace.md,
                      0,
                    ),
                    child: CiclaBackButton(onPressed: onBack),
                  ),
                ),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: LayoutBuilder(
                      builder: (context, viewport) => SingleChildScrollView(
                        key: scrollKey,
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: EdgeInsets.fromLTRB(
                          CiclaSpace.lg,
                          top,
                          CiclaSpace.lg,
                          CiclaSpace.md,
                        ),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight:
                                (viewport.maxHeight - top - CiclaSpace.md)
                                    .clamp(0, double.infinity),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: children,
                              ),
                              if (footer != null)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: CiclaSpace.lg,
                                  ),
                                  child: footer,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Round white back button used over auras.
class CiclaBackButton extends StatelessWidget {
  const CiclaBackButton({super.key, required this.onPressed});
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      boxShadow: CiclaShadows.card,
    ),
    child: IconButton(
      tooltip: 'Volver',
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: CiclaColors.surface,
        disabledBackgroundColor: CiclaColors.surface,
        minimumSize: const Size(48, 48),
      ),
      icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
    ),
  );
}

/// "¿No tenés cuenta? Registrarme"-style line at the bottom of access screens.
class CiclaFooterPrompt extends StatelessWidget {
  const CiclaFooterPrompt({
    super.key,
    required this.prompt,
    required this.action,
    required this.onPressed,
  });
  final String prompt, action;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    alignment: WrapAlignment.center,
    children: [
      Text(prompt, style: CiclaText.body.copyWith(color: CiclaColors.muted)),
      TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          textStyle: const TextStyle(
            fontFamily: ciclaFontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        child: Text(action),
      ),
    ],
  );
}
