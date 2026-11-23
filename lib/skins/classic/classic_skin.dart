import 'dart:math';

import 'package:flutter/material.dart';

import '../app_skin.dart';

/// Crisp geometric shapes with smiling faces over a slowly shifting pastel background.
class ClassicSkin extends AppSkin {
  const ClassicSkin();

  static const colors = <Color>[
    Color(0xFFFFB3BA), // pink
    Color(0xFFFFD6A5), // peach
    Color(0xFFFFE9A8), // butter
    Color(0xFFB5EAD7), // mint
    Color(0xFFBAE1FF), // baby blue
    Color(0xFFCDB4DB), // lilac
    Color(0xFFF1C0E8), // orchid
  ];

  static const backgrounds = <Color>[
    Color(0xFFFFF7EC),
    Color(0xFFEFF7FD),
    Color(0xFFF0F8F1),
    Color(0xFFFDF0F4),
    Color(0xFFF6F0FA),
    Color(0xFFFFFDF0),
  ];

  static const tapsPerBackgroundChange = 6;

  @override
  String get id => 'classic';

  @override
  int get spriteCount => ShapeKind.values.length;

  @override
  Widget buildBackground(BuildContext context, int tapCount) {
    final index = (tapCount ~/ tapsPerBackgroundChange) % backgrounds.length;
    return AnimatedContainer(
      duration: const Duration(seconds: 2),
      color: backgrounds[index],
    );
  }

  @override
  int get trailCount => ShapeKind.values.length;

  @override
  Widget buildTrail(int variant, int seed) {
    final color = colors[Random(seed).nextInt(colors.length)];
    return CustomPaint(
      painter: ShapePainter(
        kind: ShapeKind.values[variant % trailCount],
        color: color,
        withFace: false,
      ),
    );
  }

  @override
  Widget buildSprite(int variant, int seed) {
    final color = colors[Random(seed).nextInt(colors.length)];
    return CustomPaint(
      painter: ShapePainter(
        kind: ShapeKind.values[variant % spriteCount],
        color: color,
      ),
    );
  }
}

enum ShapeKind { circle, star, heart, triangle, flower }

/// Draws a filled shape with a simple smiling face in the middle.
class ShapePainter extends CustomPainter {
  ShapePainter({required this.kind, required this.color, this.withFace = true});

  final ShapeKind kind;
  final Color color;
  final bool withFace;

  static const _ink = Color(0xFF5B5560);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final fill = Paint()..color = color;
    final outline = Paint()
      ..color = Color.lerp(color, _ink, 0.45)!
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * (withFace ? 0.05 : 0.1)
      ..strokeJoin = StrokeJoin.round;

    final path = _pathFor(kind, c, r);
    canvas.drawPath(path, fill);
    canvas.drawPath(path, outline);
    if (withFace) {
      _drawFace(canvas, c, r * (kind == ShapeKind.triangle ? 0.55 : 0.7));
    }
  }

  Path _pathFor(ShapeKind kind, Offset c, double r) {
    switch (kind) {
      case ShapeKind.circle:
        return Path()..addOval(Rect.fromCircle(center: c, radius: r * 0.9));
      case ShapeKind.star:
        return _star(c, r * 0.95, r * 0.5, 5);
      case ShapeKind.triangle:
        final h = r * 0.95;
        return Path()
          ..moveTo(c.dx, c.dy - h)
          ..lineTo(c.dx + h * cos(pi / 6), c.dy + h * 0.6)
          ..lineTo(c.dx - h * cos(pi / 6), c.dy + h * 0.6)
          ..close();
      case ShapeKind.heart:
        final w = r * 0.95;
        return Path()
          ..moveTo(c.dx, c.dy + w * 0.85)
          ..cubicTo(
            c.dx - w * 1.3,
            c.dy + w * 0.05,
            c.dx - w * 0.75,
            c.dy - w * 1.05,
            c.dx,
            c.dy - w * 0.45,
          )
          ..cubicTo(
            c.dx + w * 0.75,
            c.dy - w * 1.05,
            c.dx + w * 1.3,
            c.dy + w * 0.05,
            c.dx,
            c.dy + w * 0.85,
          )
          ..close();
      case ShapeKind.flower:
        var path = Path();
        const petals = 6;
        for (var i = 0; i < petals; i++) {
          final a = 2 * pi * i / petals;
          final pc = c + Offset(cos(a), sin(a)) * r * 0.5;
          path = Path.combine(
            PathOperation.union,
            path,
            Path()..addOval(Rect.fromCircle(center: pc, radius: r * 0.42)),
          );
        }
        return Path.combine(
          PathOperation.union,
          path,
          Path()..addOval(Rect.fromCircle(center: c, radius: r * 0.5)),
        );
    }
  }

  Path _star(Offset c, double outer, double inner, int points) {
    final path = Path();
    for (var i = 0; i < points * 2; i++) {
      final rad = i.isEven ? outer : inner;
      final a = -pi / 2 + pi * i / points;
      final p = c + Offset(cos(a), sin(a)) * rad;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  void _drawFace(Canvas canvas, Offset c, double r) {
    final ink = Paint()..color = _ink;
    final eyeR = r * 0.1;
    canvas.drawCircle(c + Offset(-r * 0.28, -r * 0.12), eyeR, ink);
    canvas.drawCircle(c + Offset(r * 0.28, -r * 0.12), eyeR, ink);
    final smile = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.07
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: c + Offset(0, r * 0.05), radius: r * 0.3),
      pi * 0.2,
      pi * 0.6,
      false,
      smile,
    );
  }

  @override
  bool shouldRepaint(ShapePainter old) =>
      old.kind != kind || old.color != color;
}
