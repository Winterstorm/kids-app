import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../skins/hand_drawn.dart';

/// Shared visual rules for every scene (see docs/visual-guide.md).

abstract final class Palette {
  /// Warm plum-brown ink for outlines and faces; never pure black.
  static const ink = Color(0xFF4A3B47);

  /// Warm paper background and its slightly darker band.
  static const paper = Color(0xFFFFF3E2);
  static const paperShade = Color(0xFFF7E2C6);

  static const sun = Color(0xFFFFB84C);
  static const coral = Color(0xFFFF8A73);
  static const pink = Color(0xFFFF9EC7);
  static const lilac = Color(0xFFB9A2F5);
  static const sky = Color(0xFF7CC8F2);
  static const mint = Color(0xFF72D8B4);
  static const leaf = Color(0xFFA6D96A);
  static const lemon = Color(0xFFFFE16B);

  /// Figure colors: saturated but soft, all readable on [paper].
  static const accents = [sun, coral, pink, lilac, sky, mint, leaf, lemon];

  /// Outline color for a figure filled with [accent]: the same hue, deeper.
  static Color inkFor(Color accent) => Color.lerp(accent, ink, 0.55)!;

  /// Lighter tone of [accent] for the lit side of a flat-shaded shape.
  static Color light(Color accent) =>
      Color.lerp(accent, const Color(0xFFFFFFFF), 0.45)!;
}

abstract final class Line {
  static const width = 3.0;

  /// Hand-drawn wobble amplitude (px) and resampling step (px) for outlines.
  static const wobble = 1.3;
  static const step = 7.0;
}

/// Flat drop shadow: the shape's silhouette, offset down, no blur.
abstract final class FlatShadow {
  static const offset = Offset(0, 5);
  static const color = Color(0x224A3B47);
}

abstract final class Motion {
  /// Breathing / idle sway period and amplitude (fraction of size).
  static const idlePeriod = 2.8;
  static const idleSquash = 0.04;

  /// Touch response: quick, overshooting, bouncy.
  static const poke = Curves.elasticOut;
  static const pokeDuration = Duration(milliseconds: 450);

  /// Spring used for squash & stretch (stiffness, damping).
  static const springK = 260.0;
  static const springDamping = 11.0;
}

/// Wobbly "crayon" circles of radius 100 centered at the origin, one per variant. Scale
/// them with [Path.transform]; built once so scenes never roughen paths per frame.
final List<Path> crayonCircles = List.generate(6, (i) {
  return roughen(
    Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: 100)),
    Random(100 + i),
    // Gentle at radius 100, so scaled-down shapes stay round and only tremble a little.
    // Long, shallow undulations: a hint of hand-drawn tremble, never a rough edge.
    step: Line.step * 3.5,
    amplitude: Line.wobble * 0.7,
  );
});

/// Returns [unit] (built at radius 100) scaled to [radius] and moved to [center], with
/// optional squash ([sx], [sy]) and rotation.
Path placed(
  Path unit,
  Offset center,
  double radius, {
  double sx = 1,
  double sy = 1,
  double angle = 0,
}) {
  final k = radius / 100;
  final m = Matrix4.identity()
    ..translateByDouble(center.dx, center.dy, 0, 1)
    ..rotateZ(angle)
    ..scaleByDouble(k * sx, k * sy, 1, 1);
  return unit.transform(m.storage);
}

enum Mood { happy, surprised, sleepy }

/// A minimal face: dot eyes, blush and a small mouth, sized to [size] (face width).
/// [look] shifts the eyes toward a direction (unit-ish offset); [blink] 0..1 closes them.
void paintFace(
  Canvas canvas,
  Offset center,
  double size, {
  Mood mood = Mood.happy,
  Offset look = Offset.zero,
  double blink = 0,
  Color blush = const Color(0x66FF7A8A),
}) {
  final eyeR = size * 0.075;
  final gap = size * 0.2;
  final eyeY = center.dy - size * 0.05;
  final ink = Paint()..color = Palette.ink;
  final shift = look * size * 0.05;
  for (final s in [-1.0, 1.0]) {
    final c = Offset(center.dx + s * gap, eyeY) + shift;
    if (blink > 0.5 || mood == Mood.sleepy) {
      canvas.drawLine(
        c - Offset(eyeR, 0),
        c + Offset(eyeR, 0),
        Paint()
          ..color = Palette.ink
          ..strokeWidth = max(1.5, eyeR * 0.6)
          ..strokeCap = StrokeCap.round,
      );
    } else {
      canvas.drawCircle(c, eyeR, ink);
      canvas.drawCircle(
        c - Offset(eyeR * 0.35, eyeR * 0.35),
        eyeR * 0.35,
        Paint()..color = const Color(0xFFFFFFFF),
      );
    }
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(center.dx + s * gap * 1.55, eyeY + size * 0.14),
        width: size * 0.18,
        height: size * 0.1,
      ),
      Paint()..color = blush,
    );
  }
  final mouth = Offset(center.dx, eyeY + size * 0.15) + shift;
  final stroke = Paint()
    ..color = Palette.ink
    ..style = PaintingStyle.stroke
    ..strokeWidth = max(1.5, size * 0.04)
    ..strokeCap = StrokeCap.round;
  switch (mood) {
    case Mood.surprised:
      canvas.drawCircle(mouth, size * 0.05, ink);
    case Mood.happy:
    case Mood.sleepy:
      canvas.drawArc(
        Rect.fromCenter(center: mouth, width: size * 0.16, height: size * 0.12),
        0.2,
        pi - 0.4,
        false,
        stroke,
      );
  }
}

/// Very subtle static paper grain laid over a scene. Rendered once into a picture.
class PaperGrain extends StatelessWidget {
  const PaperGrain({super.key, this.opacity = 1});

  final double opacity;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: Opacity(
          opacity: opacity,
          child: CustomPaint(painter: _GrainPainter(), size: Size.infinite),
        ),
      ),
    );
  }
}

class _GrainPainter extends CustomPainter {
  static ui.Picture? _cache;
  static Size _cachedSize = Size.zero;

  @override
  void paint(Canvas canvas, Size size) {
    if (_cache == null || _cachedSize != size) {
      final recorder = ui.PictureRecorder();
      final c = Canvas(recorder);
      final rnd = Random(7);
      final dark = Paint()..color = const Color(0x0D4A3B47);
      final light = Paint()..color = const Color(0x12FFFFFF);
      final count = (size.width * size.height / 90).round();
      for (var i = 0; i < count; i++) {
        final p = Offset(
          rnd.nextDouble() * size.width,
          rnd.nextDouble() * size.height,
        );
        c.drawCircle(
          p,
          0.6 + rnd.nextDouble() * 0.9,
          rnd.nextBool() ? dark : light,
        );
      }
      // A few short fibers, like cheap drawing paper.
      final fiber = Paint()
        ..color = const Color(0x0A4A3B47)
        ..strokeWidth = 0.8;
      for (var i = 0; i < count ~/ 40; i++) {
        final p = Offset(
          rnd.nextDouble() * size.width,
          rnd.nextDouble() * size.height,
        );
        final a = rnd.nextDouble() * pi;
        c.drawLine(
          p,
          p + Offset(cos(a), sin(a)) * (4 + rnd.nextDouble() * 8),
          fiber,
        );
      }
      _cache = recorder.endRecording();
      _cachedSize = size;
    }
    canvas.drawPicture(_cache!);
  }

  @override
  bool shouldRepaint(_GrainPainter oldDelegate) => false;
}
