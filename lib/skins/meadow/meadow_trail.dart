import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../hand_drawn.dart';
import 'meadow_palette.dart';

enum MeadowTrail { daisy, petal, leaf, dot }

/// Tiny hand-drawn bits (daisies, petals, leaves) left behind by a dragging finger.
class MeadowTrailPainter extends CustomPainter {
  MeadowTrailPainter({required this.kind, required this.seed});

  final MeadowTrail kind;
  final int seed;

  static const variantsPerKind = 6;
  static final Map<int, ui.Picture> _cache = {};

  static ui.Picture pictureFor(MeadowTrail kind, int seed) {
    final s = seed % variantsPerKind;
    return _cache.putIfAbsent(kind.index * variantsPerKind + s, () {
      final recorder = ui.PictureRecorder();
      MeadowTrailPainter(kind: kind, seed: s)._drawUnits(Canvas(recorder));
      return recorder.endRecording();
    });
  }

  static void warmUp() {
    for (final kind in MeadowTrail.values) {
      for (var s = 0; s < variantsPerKind; s++) {
        pictureFor(kind, s);
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.shortestSide / 100;
    canvas.save();
    canvas.translate((size.width - 100 * k) / 2, (size.height - 100 * k) / 2);
    canvas.scale(k);
    canvas.drawPicture(pictureFor(kind, seed));
    canvas.restore();
  }

  /// Draws in a 100x100 unit box. Outlines are thicker than on big sprites so they read when small.
  void _drawUnits(Canvas canvas) {
    final rnd = Random(seed);
    const c = Offset(50, 50);
    switch (kind) {
      case MeadowTrail.daisy:
        var petals = Path();
        for (var i = 0; i < 6; i++) {
          final a = 2 * pi * i / 6;
          petals = Path.combine(
            PathOperation.union,
            petals,
            Path()..addOval(
              Rect.fromCircle(
                center: c + Offset(cos(a), sin(a)) * 24,
                radius: 16,
              ),
            ),
          );
        }
        inked(
          canvas,
          petals,
          rnd,
          fill: MeadowPalette.flowerWhite,
          outline: MeadowPalette.ink,
          outlineWidth: 4,
          step: 8,
        );
        inked(
          canvas,
          Path()..addOval(Rect.fromCircle(center: c, radius: 14)),
          rnd,
          fill: MeadowPalette.flowerCenter,
          outline: MeadowPalette.ink,
          outlineWidth: 3.5,
          step: 8,
        );
      case MeadowTrail.petal:
        final color =
            MeadowPalette.petals[rnd.nextInt(MeadowPalette.petals.length)];
        final petal = Path()
          ..moveTo(50, 12)
          ..quadraticBezierTo(84, 50, 50, 88)
          ..quadraticBezierTo(16, 50, 50, 12)
          ..close();
        inked(
          canvas,
          petal,
          rnd,
          fill: color,
          outline: MeadowPalette.ink,
          outlineWidth: 4,
          step: 8,
        );
      case MeadowTrail.leaf:
        final leaf = Path()
          ..moveTo(18, 70)
          ..quadraticBezierTo(30, 18, 84, 26)
          ..quadraticBezierTo(76, 80, 18, 70)
          ..close();
        inked(
          canvas,
          leaf,
          rnd,
          fill: MeadowPalette.stem,
          outline: MeadowPalette.ink,
          outlineWidth: 4,
          step: 8,
        );
        canvas.drawLine(
          const Offset(22, 68),
          const Offset(70, 34),
          Paint()
            ..color = MeadowPalette.ink
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round,
        );
      case MeadowTrail.dot:
        final color =
            MeadowPalette.birds[rnd.nextInt(MeadowPalette.birds.length)];
        inked(
          canvas,
          Path()..addOval(Rect.fromCircle(center: c, radius: 26)),
          rnd,
          fill: color,
          outline: MeadowPalette.ink,
          outlineWidth: 4,
          step: 8,
        );
    }
  }

  @override
  bool shouldRepaint(MeadowTrailPainter old) =>
      old.kind != kind || old.seed != seed;
}
