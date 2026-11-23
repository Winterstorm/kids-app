import 'dart:math';

import 'package:flutter/material.dart';

/// Wraps any sprite: pops in with an elastic bounce, wobbles, then fades away.
class ShapeBurst extends StatefulWidget {
  const ShapeBurst({
    super.key,
    required this.position,
    required this.size,
    required this.child,
    required this.onDone,
    this.duration = const Duration(milliseconds: 1600),
  });

  final Offset position;
  final double size;
  final Widget child;
  final VoidCallback onDone;
  final Duration duration;

  @override
  State<ShapeBurst> createState() => _ShapeBurstState();
}

class _ShapeBurstState extends State<ShapeBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) widget.onDone();
      })
      ..forward();
    _scale = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0, 0.45, curve: Curves.elasticOut),
    );
    _opacity = Tween<double>(begin: 1, end: 0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.7, 1, curve: Curves.easeIn),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: widget.position.dx - widget.size / 2,
      top: widget.position.dy - widget.size / 2,
      width: widget.size,
      height: widget.size,
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            final wobble =
                sin(_controller.value * pi * 6) *
                0.12 *
                (1 - _controller.value);
            return Opacity(
              opacity: _opacity.value,
              child: Transform.rotate(
                angle: wobble,
                child: Transform.scale(scale: _scale.value, child: child),
              ),
            );
          },
          child: RepaintBoundary(child: widget.child),
        ),
      ),
    );
  }
}
