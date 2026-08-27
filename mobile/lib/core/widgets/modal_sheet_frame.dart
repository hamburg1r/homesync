import 'package:flutter/material.dart';

/// Padding for modal bottom sheets so content clears the status bar.
///
/// [SafeArea] alone is unreliable when [showModalBottomSheet] uses
/// `isScrollControlled: true`.
class ModalSheetFrame extends StatelessWidget {
  const ModalSheetFrame({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(24, 16, 24, 24),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final viewPadding = MediaQuery.viewPaddingOf(context);
    final viewInsets = MediaQuery.viewInsetsOf(context);
    return Padding(
      padding: EdgeInsets.only(
        left: padding.left,
        top: padding.top + viewPadding.top,
        right: padding.right,
        bottom: padding.bottom + viewInsets.bottom,
      ),
      child: child,
    );
  }
}
