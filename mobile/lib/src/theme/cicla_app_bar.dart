import 'package:flutter/material.dart';

import 'cicla_theme.dart';

/// Header for screens opened on top of a tab: round back button and a
/// left-aligned title, over the page background.
PreferredSizeWidget ciclaAppBar(
  BuildContext context,
  String title, {
  bool canGoBack = true,
  List<Widget>? actions,
}) => AppBar(
  centerTitle: false,
  toolbarHeight: 64,
  automaticallyImplyLeading: false,
  leadingWidth: canGoBack ? 68 : 0,
  titleSpacing: canGoBack ? 4 : CiclaSpace.md + CiclaSpace.xxs,
  leading: canGoBack
      ? Center(
          child: DecoratedBox(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: CiclaShadows.card,
            ),
            child: BackButton(
              style: IconButton.styleFrom(
                backgroundColor: CiclaColors.surface,
                minimumSize: const Size(44, 44),
              ),
            ),
          ),
        )
      : null,
  title: Text(
    title,
    style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: 26),
  ),
  actions: actions,
);
