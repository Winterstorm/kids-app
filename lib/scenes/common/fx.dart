import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Drives a scene's simulation from a [Ticker]: calls [tick] each frame with the elapsed
/// seconds (clamped so a hiccup never explodes the physics) and repaints via [frame].
mixin SceneTicker<T extends StatefulWidget>
    on State<T>, TickerProviderStateMixin<T> {
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  /// Bumped every frame; pass it as `repaint:` to scene painters.
  final ValueNotifier<int> frame = ValueNotifier(0);

  void tick(double dt);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      final dt = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 1 / 20);
      _last = elapsed;
      tick(dt);
      frame.value++;
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    frame.dispose();
    super.dispose();
  }
}

/// A finger trail whose points fade out on their own after [life] seconds.
class FadingTrail {
  FadingTrail({
    required this.color,
    this.width = 22,
    this.life = 1.6,
    this.outline,
  });

  final Color color;

  /// Optional ink edge drawn around the stroke (see docs/visual-guide.md).
  final Color? outline;
  final double width;
  final double life;
  final List<(Offset, double)> points = [];
  bool open = true;

  /// Max points kept; old ones are recycled to bound drawing cost.
  static const maxPoints = 120;

  void add(Offset p) {
    if (points.isNotEmpty && (points.last.$1 - p).distance < 4) return;
    points.add((p, 0));
    if (points.length > maxPoints) points.removeAt(0);
  }

  void tick(double dt) {
    for (var i = 0; i < points.length; i++) {
      points[i] = (points[i].$1, points[i].$2 + dt);
    }
    points.removeWhere((p) => p.$2 > life);
  }

  bool get dead => !open && points.isEmpty;

  void paint(Canvas canvas) {
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final edge = outline;
    if (edge != null) {
      for (var i = 1; i < points.length; i++) {
        final fade = (1 - points[i].$2 / life).clamp(0.0, 1.0);
        paint
          ..color = edge.withValues(alpha: fade)
          ..strokeWidth = width * (0.4 + 0.6 * fade) + 6;
        canvas.drawLine(points[i - 1].$1, points[i].$1, paint);
      }
    }
    for (var i = 1; i < points.length; i++) {
      final fade = 1 - points[i].$2 / life;
      paint
        ..color = color.withValues(alpha: color.a * fade.clamp(0, 1))
        ..strokeWidth = width * (0.4 + 0.6 * fade);
      canvas.drawLine(points[i - 1].$1, points[i].$1, paint);
    }
  }
}

enum ParticleShape { dot, leaf, drop, petal, bubble, note }

class Particle {
  Particle({
    required this.position,
    required this.velocity,
    required this.color,
    required this.size,
    required this.life,
    this.shape = ParticleShape.dot,
    this.gravity = 0,
    this.spin = 0,
  });

  Offset position;
  Offset velocity;
  final Color color;
  final double size;
  final double life;
  final ParticleShape shape;
  final double gravity;
  final double spin;
  double age = 0;

  double get t => (age / life).clamp(0, 1);
}

/// Bounded particle pool: adding beyond [capacity] recycles the oldest particle,
/// so the screen never saturates no matter how hard it is smashed.
class ParticleField {
  ParticleField({this.capacity = 160});

  final int capacity;
  final List<Particle> particles = [];

  void add(Particle p) {
    particles.add(p);
    if (particles.length > capacity) particles.removeAt(0);
  }

  void tick(double dt) {
    for (final p in particles) {
      p.age += dt;
      p.velocity += Offset(0, p.gravity * dt);
      p.position += p.velocity * dt;
    }
    particles.removeWhere((p) => p.age >= p.life);
  }

  void paint(Canvas canvas) {
    final paint = Paint();
    for (final p in particles) {
      // Pop in quickly, fade out over the last 40% of life.
      final grow = Curves.easeOutBack.transform(min(1.0, p.t / 0.15));
      final fade = p.t < 0.6 ? 1.0 : 1 - (p.t - 0.6) / 0.4;
      final s = p.size * grow;
      paint.color = p.color.withValues(alpha: p.color.a * fade);
      canvas.save();
      canvas.translate(p.position.dx, p.position.dy);
      canvas.rotate(p.spin * p.age);
      switch (p.shape) {
        case ParticleShape.dot:
          canvas.drawCircle(Offset.zero, s / 2, paint);
        case ParticleShape.leaf:
          canvas.drawOval(
            Rect.fromCenter(center: Offset.zero, width: s, height: s * 0.5),
            paint,
          );
        case ParticleShape.drop:
          canvas.drawOval(
            Rect.fromCenter(center: Offset.zero, width: s * 0.35, height: s),
            paint,
          );
        case ParticleShape.petal:
          for (var k = 0; k < 5; k++) {
            canvas.rotate(2 * pi / 5);
            canvas.drawOval(
              Rect.fromCenter(
                center: Offset(0, -s * 0.28),
                width: s * 0.36,
                height: s * 0.5,
              ),
              paint,
            );
          }
        case ParticleShape.note:
          // Eighth note: tilted head, stem and a little flag.
          canvas.save();
          canvas.translate(-s * 0.15, s * 0.25);
          canvas.rotate(-0.35);
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset.zero,
              width: s * 0.42,
              height: s * 0.3,
            ),
            paint,
          );
          canvas.restore();
          canvas.drawRect(
            Rect.fromLTWH(s * 0.03, -s * 0.45, s * 0.07, s * 0.72),
            paint,
          );
          canvas.drawPath(
            Path()
              ..moveTo(s * 0.1, -s * 0.45)
              ..quadraticBezierTo(s * 0.4, -s * 0.3, s * 0.3, -s * 0.05)
              ..quadraticBezierTo(s * 0.28, -s * 0.25, s * 0.1, -s * 0.28)
              ..close(),
            paint,
          );
        case ParticleShape.bubble:
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3;
          canvas.drawCircle(Offset.zero, s / 2, paint);
          paint.style = PaintingStyle.fill;
          canvas.drawCircle(
            Offset(-s * 0.15, -s * 0.15),
            s * 0.08,
            paint..color = const Color(0xFFFFFFFF).withValues(alpha: fade),
          );
      }
      canvas.restore();
    }
  }
}

/// Soft pastel palette shared by the new scenes.
const pastel = [
  Color(0xFFFFADAD),
  Color(0xFFFFD6A5),
  Color(0xFFFDFFB6),
  Color(0xFFCAFFBF),
  Color(0xFF9BF6FF),
  Color(0xFFA0C4FF),
  Color(0xFFBDB2FF),
  Color(0xFFFFC6FF),
];

/// Wraps a paint callback as a [CustomPainter] that repaints on [repaint].
class CallbackPainter extends CustomPainter {
  CallbackPainter(this.onPaint, {super.repaint});
  final void Function(Canvas canvas, Size size) onPaint;

  @override
  void paint(Canvas canvas, Size size) => onPaint(canvas, size);

  @override
  bool shouldRepaint(CallbackPainter oldDelegate) => true;
}
