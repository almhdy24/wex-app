import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../core/design/palette.dart';
import 'app_top_bar.dart';

/// [AppTopBar] on a solid background that adds a 1 px divider once the screen has scrolled.
/// The divider's slot is always reserved, so nothing jumps when it appears.
class ScrollDividerBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final bool showBack;
  final ValueListenable<bool> scrolled;
  const ScrollDividerBar(
      {super.key,
      required this.title,
      required this.scrolled,
      this.showBack = true});

  @override
  Size get preferredSize => const Size.fromHeight(56 + 1);

  @override
  Widget build(BuildContext context) => Column(children: [
        Expanded(child: AppTopBar(title: title, showBack: showBack)),
        ValueListenableBuilder<bool>(
          valueListenable: scrolled,
          builder: (context, on, _) => on
              ? ColoredBox(
                  key: const ValueKey('header-divider'),
                  color: context.wex.line,
                  child: const SizedBox(height: 1, width: double.infinity))
              : const SizedBox(height: 1),
        ),
      ]);
}
