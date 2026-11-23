import 'dart:math';

import 'package:flutter/material.dart';

import '../hand_drawn.dart';
import 'meadow_palette.dart';

/// Static hand-painted landscape. Seeded randomness keeps it identical across repaints.
class MeadowBackgroundPainter extends CustomPainter {
  const MeadowBackgroundPainter();

  static const _seed = 7;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rnd = Random(_seed);
    final unit = size.shortestSide / 100; // keeps stroke widths proportional

    // Sky with faint horizontal brush strokes.
    final sky = Path()..addRect(Offset.zero & size);
    canvas.drawPath(sky, Paint()..color = MeadowPalette.sky);
    paintStrokes(
      canvas,
      sky,
      rnd,
      color: MeadowPalette.skyStroke,
      count: 120,
      length: 18 * unit,
      width: 2 * unit,
      angle: 0,
      angleJitter: 0.05,
    );

    // Clouds hugging the top corners.
    _cloud(canvas, rnd, Offset(w * 0.08, h * 0.16), unit * 16);
    _cloud(canvas, rnd, Offset(w * 0.9, h * 0.13), unit * 18);
    _cloud(canvas, rnd, Offset(w * 0.55, h * 0.07), unit * 9);

    // Back ridge.
    final back = Path()
      ..moveTo(0, h * 0.44)
      ..lineTo(w * 0.14, h * 0.36)
      ..lineTo(w * 0.47, h * 0.17)
      ..lineTo(w * 0.66, h * 0.33)
      ..lineTo(w * 0.86, h * 0.26)
      ..lineTo(w, h * 0.34)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    inked(
      canvas,
      back,
      rnd,
      fill: MeadowPalette.mountainBack,
      outline: MeadowPalette.mountainShade,
      outlineWidth: unit * 0.8,
      amplitude: unit * 0.6,
      step: unit * 4,
    );

    // Shaded right faces of the two peaks.
    final shadeA = Path()
      ..moveTo(w * 0.47, h * 0.17)
      ..lineTo(w * 0.66, h * 0.33)
      ..lineTo(w * 0.58, h * 0.5)
      ..close();
    final shadeB = Path()
      ..moveTo(w * 0.86, h * 0.26)
      ..lineTo(w, h * 0.34)
      ..lineTo(w, h * 0.5)
      ..close();
    for (final s in [shadeA, shadeB]) {
      inked(
        canvas,
        s,
        rnd,
        fill: MeadowPalette.mountainShade,
        amplitude: unit * 0.5,
        step: unit * 4,
      );
    }

    // Front hills.
    final front = Path()
      ..moveTo(0, h * 0.52)
      ..quadraticBezierTo(w * 0.25, h * 0.42, w * 0.5, h * 0.55)
      ..quadraticBezierTo(w * 0.75, h * 0.46, w, h * 0.54)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    inked(
      canvas,
      front,
      rnd,
      fill: MeadowPalette.mountainFront,
      outline: MeadowPalette.mountainShade,
      outlineWidth: unit * 0.8,
      amplitude: unit * 0.6,
      step: unit * 4,
    );

    // Diagonal brush texture over all the green.
    final hills = Path.combine(PathOperation.union, back, front);
    paintStrokes(
      canvas,
      hills,
      rnd,
      color: MeadowPalette.mountainStroke,
      count: 700,
      length: 2.2 * unit,
      width: 0.6 * unit,
      angle: pi / 2.4,
      angleJitter: 0.3,
    );

    // Scattered pines, smaller and paler far away.
    for (var i = 0; i < 14; i++) {
      final y = h * (0.42 + rnd.nextDouble() * 0.3);
      final depth = (y / h - 0.42) / 0.3; // 0 far .. 1 near
      _pine(
        canvas,
        rnd,
        Offset(rnd.nextDouble() * w, y),
        unit * (5 + depth * 6),
        depth,
      );
    }

    // Meadow.
    final meadowTop = h * 0.78;
    final meadow = Path()
      ..moveTo(0, meadowTop)
      ..quadraticBezierTo(
        w * 0.5,
        meadowTop - h * 0.03,
        w,
        meadowTop + h * 0.01,
      )
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    inked(
      canvas,
      meadow,
      rnd,
      fill: MeadowPalette.meadow,
      amplitude: unit * 0.8,
      step: unit * 3,
    );

    // Big foreground pines on the meadow edge.
    _pine(canvas, rnd, Offset(w * 0.06, meadowTop + unit * 2), unit * 13, 1);
    _pine(canvas, rnd, Offset(w * 0.15, meadowTop + unit * 4), unit * 10, 1);
    _pine(canvas, rnd, Offset(w * 0.88, meadowTop + unit * 3), unit * 12, 1);

    // Grass blades.
    final blade = Paint()
      ..color = MeadowPalette.grass
      ..strokeWidth = unit * 0.7
      ..strokeCap = StrokeCap.round;
    canvas.save();
    canvas.clipPath(meadow);
    for (var i = 0; i < 380; i++) {
      final p = Offset(
        rnd.nextDouble() * w,
        meadowTop - h * 0.02 + rnd.nextDouble() * (h - meadowTop + h * 0.02),
      );
      final len = unit * (1.5 + rnd.nextDouble() * 2.5);
      canvas.drawLine(
        p,
        p + Offset((rnd.nextDouble() - 0.5) * unit, -len),
        blade,
      );
    }
    // Little white flowers.
    final petal = Paint()..color = MeadowPalette.flowerWhite;
    final center = Paint()..color = MeadowPalette.flowerCenter;
    for (var i = 0; i < 140; i++) {
      final p = Offset(
        rnd.nextDouble() * w,
        meadowTop + rnd.nextDouble() * (h - meadowTop),
      );
      final r = unit * (0.5 + rnd.nextDouble() * 0.7);
      canvas.drawCircle(p, r, petal);
      if (rnd.nextBool()) canvas.drawCircle(p, r * 0.4, center);
    }
    canvas.restore();
  }

  void _cloud(Canvas canvas, Random rnd, Offset c, double r) {
    var path = Path();
    for (final (dx, dy, k) in [
      (-1.0, 0.2, 0.7),
      (-0.35, -0.25, 0.9),
      (0.4, -0.1, 0.8),
      (1.0, 0.25, 0.6),
      (0.0, 0.35, 0.75),
    ]) {
      path = Path.combine(
        PathOperation.union,
        path,
        Path()..addOval(
          Rect.fromCircle(center: c + Offset(dx, dy) * r, radius: r * k),
        ),
      );
    }
    inked(
      canvas,
      path,
      rnd,
      fill: MeadowPalette.cloud,
      texture: MeadowPalette.cloudShade,
      textureCount: 14,
      textureLength: r * 0.15,
      amplitude: r * 0.03,
      step: r * 0.15,
    );
  }

  void _pine(Canvas canvas, Random rnd, Offset base, double s, double depth) {
    final color = Color.lerp(
      MeadowPalette.mountainShade,
      MeadowPalette.pine,
      depth,
    )!;
    final dark = Color.lerp(
      MeadowPalette.mountainShade,
      MeadowPalette.pineDark,
      depth,
    )!;
    final trunk = Paint()
      ..color = dark
      ..strokeWidth = s * 0.15
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(base, base - Offset(0, s * 0.5), trunk);
    for (var tier = 0; tier < 3; tier++) {
      final bottom = base.dy - s * (0.3 + tier * 0.45);
      final half = s * (0.55 - tier * 0.13);
      final tri = Path()
        ..moveTo(base.dx, bottom - s * 0.75)
        ..lineTo(base.dx + half, bottom)
        ..lineTo(base.dx - half, bottom)
        ..close();
      inked(
        canvas,
        tri,
        rnd,
        fill: color,
        outline: dark,
        outlineWidth: s * 0.04,
        amplitude: s * 0.03,
        step: s * 0.12,
      );
    }
  }

  @override
  bool shouldRepaint(MeadowBackgroundPainter oldDelegate) => false;
}
