import 'package:flutter/material.dart';

/// Shows a small FAB when [controller] is scrolled past [threshold].
class ScrollToTopFab extends StatefulWidget {
  const ScrollToTopFab({
    super.key,
    required this.controller,
    this.threshold = 320,
  });

  final ScrollController controller;
  final double threshold;

  @override
  State<ScrollToTopFab> createState() => _ScrollToTopFabState();
}

class _ScrollToTopFabState extends State<ScrollToTopFab> {
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(covariant ScrollToTopFab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onScroll);
      widget.controller.addListener(_onScroll);
      _onScroll();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll() {
    if (!widget.controller.hasClients) return;
    final show = widget.controller.offset > widget.threshold;
    if (show != _visible && mounted) {
      setState(() => _visible = show);
    }
  }

  Future<void> _scrollToTop() async {
    if (!widget.controller.hasClients) return;
    await widget.controller.animateTo(
      0,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    // FAB expands to fill loose Stack constraints unless explicitly sized.
    const size = 40.0;
    return IgnorePointer(
      ignoring: !_visible,
      child: AnimatedOpacity(
        opacity: _visible ? 1 : 0,
        duration: const Duration(milliseconds: 200),
        child: SizedBox(
          width: size,
          height: size,
          child: FloatingActionButton.small(
            heroTag: null,
            tooltip: 'Back to top',
            onPressed: _visible ? _scrollToTop : null,
            child: const Icon(Icons.arrow_upward),
          ),
        ),
      ),
    );
  }
}

/// Stack wrapper: [builder] receives a [ScrollController]; FAB scrolls it to top.
class ScrollToTopScope extends StatefulWidget {
  const ScrollToTopScope({
    super.key,
    required this.builder,
    this.fabPadding = const EdgeInsets.only(right: 16, bottom: 16),
  });

  final Widget Function(ScrollController controller) builder;
  final EdgeInsets fabPadding;

  @override
  State<ScrollToTopScope> createState() => _ScrollToTopScopeState();
}

class _ScrollToTopScopeState extends State<ScrollToTopScope> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.builder(_controller),
        Positioned(
          right: widget.fabPadding.right,
          bottom: widget.fabPadding.bottom,
          child: ScrollToTopFab(controller: _controller),
        ),
      ],
    );
  }
}
