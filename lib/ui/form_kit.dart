import 'package:flutter/material.dart';
import 'app_scaffold.dart';

/// Scroll padding for a focused text field: at least 24 px of air plus the keyboard height,
/// so the caret and the field's error line are never hidden behind the keyboard.
EdgeInsets fieldScrollPadding(BuildContext context) => EdgeInsets.fromLTRB(
    24, 24, 24, 24 + MediaQuery.viewInsetsOf(context).bottom);

/// Scrollable form body: never a fixed-height Column. Content is at least as tall as the
/// viewport (so it can centre or push a footer down) but scrolls when the keyboard or a large
/// text scale takes the room. Drag dismisses the keyboard.
class FormScroll extends StatelessWidget {
  final List<Widget> children;
  final double top;
  final CrossAxisAlignment crossAxisAlignment;
  final MainAxisAlignment mainAxisAlignment;
  final ScrollController? controller;
  const FormScroll({
    super.key,
    required this.children,
    this.top = 8,
    this.crossAxisAlignment = CrossAxisAlignment.stretch,
    this.mainAxisAlignment = MainAxisAlignment.start,
    this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final pad = AppScaffold.listPadding(context, top: top);
    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        controller: controller,
        padding: pad,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: ConstrainedBox(
          constraints: BoxConstraints(
              minHeight:
                  (c.maxHeight - pad.vertical).clamp(0, double.infinity)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: mainAxisAlignment,
            crossAxisAlignment: crossAxisAlignment,
            children: children,
          ),
        ),
      ),
    );
  }
}
