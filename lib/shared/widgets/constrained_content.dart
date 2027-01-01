import 'package:flutter/material.dart';
import 'package:pocketcrm/core/utils/responsive.dart';

/// Wraps [child] in a horizontally centered [ConstrainedBox] that caps width
/// at [maxWidth] (defaults to [Responsive.contentMaxWidth]).
///
/// On phones the constraint is effectively infinite, so layouts
/// are unchanged. On tablets the content is horizontally centered
/// with comfortable reading width.
///
/// Content shorter than the screen stays at the top, so it doesn't move when
/// its height changes, such as when switching tabs.
class ConstrainedContent extends StatelessWidget {
  final Widget child;
  final double? maxWidth;

  const ConstrainedContent({super.key, required this.child, this.maxWidth});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxWidth ?? Responsive.contentMaxWidth(context),
        ),
        child: child,
      ),
    );
  }
}
