import 'dart:math';

import 'package:flutter/material.dart';

import '../../design/tokens.dart';

/// Dusk sky of the speech world (group 2), with two soft hills.
void paintDuskBackdrop(Canvas canvas, Size size) {
  final rect = Offset.zero & size;
  canvas.drawRect(
    rect,
    Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFF6DCEB), Palette.paper],
      ).createShader(rect),
  );
  final h = size.height, w = size.width;
  for (final (base, amp, phase, color, outlined) in [
    (0.78, 0.03, 0.5, Palette.light(Palette.pink), false),
    (0.88, 0.025, 2.0, Palette.light(Palette.lilac), true),
  ]) {
    final path = Path()..moveTo(0, h);
    for (var x = 0.0; x <= w + 12; x += 12) {
      path.lineTo(x, h * base + sin(x / w * pi * 2 + phase) * h * amp);
    }
    path
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
    if (outlined) {
      canvas.drawPath(
        path,
        Paint()
          ..color = Palette.inkFor(Palette.lilac)
          ..style = PaintingStyle.stroke
          ..strokeWidth = Line.width,
      );
    }
  }
}
