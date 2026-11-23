import 'dart:math';

import 'package:flutter/material.dart';

/// Small particle left behind by a dragging finger: pops, drifts down while spinning, fades.
class TrailParticle extends StatefulWidget {
  const TrailParticle({
    super.key,
    required this.position,
    required this.size,
    required this.drift,
    required this.spin,
    required this.onDone,
    required this.child,
    this.duration = const Duration(milliseconds: 1100),
  });

  final Offset position;
  final double size;

  /// Total displacement over the particle's life (mostly downward, like a falling petal).
  final Offset drift;

  /// Total rotation in radians over the particle's life.
  final double spin;
  final VoidCallback onDone;
  final Widget child;
  final Duration duration;

  @override
  State<TrailParticle> createState() => _TrailParticleState();
}

class _TrailParticleState extends State<TrailParticle>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;
  late final Animation<double> _opacity;
  late final Animation<double> _travel;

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
      curve: const Interval(0, 0.25, curve: Curves.easeOutBack),
    );
    _opacity = Tween<double>(begin: 1, end: 0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.4, 1, curve: Curves.easeIn),
      ),
    );
    _travel = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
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
            final t = _travel.value;
            // Gentle side-to-side sway, like a petal falling.
            final sway = sin(t * pi * 2) * widget.size * 0.15;
            return Opacity(
              opacity: _opacity.value,
              child: Transform.translate(
                offset: widget.drift * t + Offset(sway, 0),
                child: Transform.rotate(
                  angle: widget.spin * t,
                  child: Transform.scale(scale: _scale.value, child: child),
                ),
              ),
            );
          },
          child: RepaintBoundary(child: widget.child),
        ),
      ),
    );
  }
}
