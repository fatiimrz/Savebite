import 'package:flutter/material.dart';

// Grows its child slightly when a mouse hovers over it (web/desktop).
// On touch devices there's no hover, so it simply does nothing.
class HoverScale extends StatefulWidget {
  final Widget child;
  final double scale;

  const HoverScale({super.key, required this.child, this.scale = 1.02});

  @override
  State<HoverScale> createState() => _HoverScaleState();
}

class _HoverScaleState extends State<HoverScale> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: AnimatedScale(
        scale: _hovering ? widget.scale : 1.0,
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}
