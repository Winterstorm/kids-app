import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../hand_drawn.dart';
import 'meadow_palette.dart';

enum MeadowSprite { duck, bird, flower, cloud, sun }

/// Hand-drawn critters and things, painted in a 100x100 unit box and scaled to fit.
class MeadowSpritePainter extends CustomPainter {
  MeadowSpritePainter({required this.sprite, required this.seed});

  final MeadowSprite sprite;
  final int seed;

  static const _outline = 2.2;

  /// Recorded vector drawings keyed by sprite and seed. Building the hand-drawn paths
  /// (unions, resampling, strokes) is the expensive part, so each one is done once.
  static final Map<int, ui.Picture> _cache = {};

  /// Number of distinct looks per sprite; seeds are folded into this range to bound the cache.
  static const variantsPerSprite = 8;

  static ui.Picture pictureFor(MeadowSprite sprite, int seed) {
    final s = seed % variantsPerSprite;
    return _cache.putIfAbsent(sprite.index * variantsPerSprite + s, () {
      final recorder = ui.PictureRecorder();
      MeadowSpritePainter(sprite: sprite, seed: s)._drawUnits(Canvas(recorder));
      return recorder.endRecording();
    });
  }

  /// Records every sprite variant up front so the first taps don't stutter.
  static void warmUp() {
    for (final sprite in MeadowSprite.values) {
      for (var s = 0; s < variantsPerSprite; s++) {
        pictureFor(sprite, s);
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.shortestSide / 100;
    canvas.save();
    canvas.translate((size.width - 100 * k) / 2, (size.height - 100 * k) / 2);
    canvas.scale(k);
    canvas.drawPicture(pictureFor(sprite, seed));
    canvas.restore();
  }

  /// Draws the sprite in a 100x100 unit box.
  void _drawUnits(Canvas canvas) {
    final rnd = Random(seed);
    switch (sprite) {
      case MeadowSprite.duck:
        _duck(canvas, rnd);
      case MeadowSprite.bird:
        _bird(canvas, rnd);
      case MeadowSprite.flower:
        _flower(canvas, rnd);
      case MeadowSprite.cloud:
        _cloud(canvas, rnd);
      case MeadowSprite.sun:
        _sun(canvas, rnd);
    }
  }

  void _duck(Canvas canvas, Random rnd) {
    // Legs and feet.
    final leg = Paint()
      ..color = MeadowPalette.beak
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;
    for (final x in [36.0, 54.0]) {
      canvas.drawLine(Offset(x, 80), Offset(x, 90), leg);
      inked(
        canvas,
        Path()..addOval(
          Rect.fromCenter(center: Offset(x + 4, 91), width: 12, height: 5),
        ),
        rnd,
        fill: MeadowPalette.beak,
        outline: MeadowPalette.ink,
        outlineWidth: 1.4,
      );
    }

    // Body + neck + head as one silhouette so the outline is continuous.
    var body = Path()
      ..addOval(
        Rect.fromCenter(center: const Offset(44, 66), width: 70, height: 38),
      );
    body = Path.combine(
      PathOperation.union,
      body,
      Path()
        ..addRRect(RRect.fromLTRBR(56, 26, 76, 66, const Radius.circular(10))),
    );
    body = Path.combine(
      PathOperation.union,
      body,
      Path()
        ..addOval(Rect.fromCircle(center: const Offset(66, 28), radius: 13)),
    );
    body = Path.combine(
      PathOperation.union,
      body,
      Path()
        ..moveTo(14, 62)
        ..lineTo(6, 50)
        ..lineTo(22, 56)
        ..close(),
    );
    inked(
      canvas,
      body,
      rnd,
      fill: MeadowPalette.duckBody,
      outline: MeadowPalette.ink,
      outlineWidth: _outline,
      texture: MeadowPalette.cloudShade,
      textureCount: 10,
    );

    // Wing.
    _stroke(
      canvas,
      Path()
        ..moveTo(26, 62)
        ..quadraticBezierTo(38, 80, 56, 66),
      1.8,
    );

    // Beak.
    inked(
      canvas,
      Path()
        ..moveTo(77, 26)
        ..lineTo(96, 31)
        ..lineTo(77, 36)
        ..close(),
      rnd,
      fill: MeadowPalette.beak,
      outline: MeadowPalette.ink,
      outlineWidth: 1.6,
    );

    // Cap with brim.
    inked(
      canvas,
      Path()
        ..moveTo(54, 22)
        ..arcToPoint(const Offset(78, 20), radius: const Radius.circular(12))
        ..close(),
      rnd,
      fill: MeadowPalette.cap,
      outline: MeadowPalette.ink,
      outlineWidth: 1.6,
    );
    inked(
      canvas,
      Path()
        ..addRRect(RRect.fromLTRBR(70, 17, 90, 21, const Radius.circular(2))),
      rnd,
      fill: MeadowPalette.capBrim,
      outline: MeadowPalette.ink,
      outlineWidth: 1.4,
    );

    // Eye and blush.
    canvas.drawCircle(
      const Offset(70, 30),
      2.2,
      Paint()..color = MeadowPalette.ink,
    );
    canvas.drawCircle(
      const Offset(68, 37),
      3.5,
      Paint()..color = MeadowPalette.blush,
    );
  }

  void _bird(Canvas canvas, Random rnd) {
    final color = MeadowPalette.birds[rnd.nextInt(MeadowPalette.birds.length)];
    final leg = Paint()
      ..color = MeadowPalette.beak
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(42, 82), const Offset(40, 92), leg);
    canvas.drawLine(const Offset(58, 82), const Offset(60, 92), leg);

    var body = Path()
      ..addOval(
        Rect.fromCenter(center: const Offset(50, 58), width: 66, height: 56),
      );
    body = Path.combine(
      PathOperation.union,
      body,
      Path()
        ..moveTo(20, 56)
        ..lineTo(6, 44)
        ..lineTo(14, 64)
        ..close(),
    );
    inked(
      canvas,
      body,
      rnd,
      fill: color,
      outline: MeadowPalette.ink,
      outlineWidth: _outline,
      texture: Colors.white24,
      textureCount: 10,
    );
    inked(
      canvas,
      Path()..addOval(
        Rect.fromCenter(center: const Offset(54, 70), width: 36, height: 24),
      ),
      rnd,
      fill: MeadowPalette.duckBody,
    );

    // Big round eye like the reference bird.
    inked(
      canvas,
      Path()..addOval(Rect.fromCircle(center: const Offset(62, 46), radius: 9)),
      rnd,
      fill: Colors.white,
      outline: MeadowPalette.ink,
      outlineWidth: 1.6,
    );
    canvas.drawCircle(
      const Offset(64, 46),
      3.6,
      Paint()..color = MeadowPalette.ink,
    );

    inked(
      canvas,
      Path()
        ..moveTo(78, 48)
        ..lineTo(92, 53)
        ..lineTo(78, 58)
        ..close(),
      rnd,
      fill: MeadowPalette.beak,
      outline: MeadowPalette.ink,
      outlineWidth: 1.4,
    );
    canvas.drawCircle(
      const Offset(70, 60),
      3.5,
      Paint()..color = MeadowPalette.blush,
    );
  }

  void _flower(Canvas canvas, Random rnd) {
    final petalColor =
        MeadowPalette.petals[rnd.nextInt(MeadowPalette.petals.length)];
    _stroke(
      canvas,
      Path()
        ..moveTo(50, 96)
        ..quadraticBezierTo(46, 75, 50, 55),
      4,
      color: MeadowPalette.stem,
    );
    inked(
      canvas,
      Path()
        ..moveTo(49, 80)
        ..quadraticBezierTo(66, 64, 74, 74)
        ..quadraticBezierTo(64, 88, 49, 80)
        ..close(),
      rnd,
      fill: MeadowPalette.stem,
      outline: MeadowPalette.ink,
      outlineWidth: 1.4,
    );

    var petals = Path();
    for (var i = 0; i < 6; i++) {
      final a = 2 * pi * i / 6 + rnd.nextDouble() * 0.2;
      petals = Path.combine(
        PathOperation.union,
        petals,
        Path()..addOval(
          Rect.fromCircle(
            center: const Offset(50, 38) + Offset(cos(a), sin(a)) * 23,
            radius: 11,
          ),
        ),
      );
    }
    inked(
      canvas,
      petals,
      rnd,
      fill: petalColor,
      outline: MeadowPalette.ink,
      outlineWidth: _outline,
      texture: Colors.white30,
      textureCount: 10,
    );
    inked(
      canvas,
      Path()
        ..addOval(Rect.fromCircle(center: const Offset(50, 38), radius: 12)),
      rnd,
      fill: MeadowPalette.flowerCenter,
      outline: MeadowPalette.ink,
      outlineWidth: 1.6,
    );
    _face(canvas, const Offset(50, 38), 10);
  }

  void _cloud(Canvas canvas, Random rnd) {
    var path = Path();
    for (final (x, y, r) in [
      (28.0, 56.0, 17.0),
      (48.0, 44.0, 22.0),
      (70.0, 54.0, 18.0),
      (50.0, 62.0, 18.0),
    ]) {
      path = Path.combine(
        PathOperation.union,
        path,
        Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r)),
      );
    }
    inked(
      canvas,
      path,
      rnd,
      fill: MeadowPalette.cloud,
      outline: MeadowPalette.ink,
      outlineWidth: _outline,
      texture: MeadowPalette.cloudShade,
      textureCount: 10,
    );
    _face(canvas, const Offset(50, 54), 16);
  }

  void _sun(Canvas canvas, Random rnd) {
    for (var i = 0; i < 10; i++) {
      final a = 2 * pi * i / 10;
      final ray = Path()
        ..addOval(
          Rect.fromCenter(
            center: const Offset(50, 50) + Offset(cos(a), sin(a)) * 38,
            width: 12,
            height: 12,
          ),
        );
      inked(
        canvas,
        ray,
        rnd,
        fill: MeadowPalette.sunRay,
        outline: MeadowPalette.ink,
        outlineWidth: 1.4,
      );
    }
    inked(
      canvas,
      Path()
        ..addOval(Rect.fromCircle(center: const Offset(50, 50), radius: 27)),
      rnd,
      fill: MeadowPalette.sun,
      outline: MeadowPalette.ink,
      outlineWidth: _outline,
      texture: Colors.white38,
      textureCount: 10,
    );
    _face(canvas, const Offset(50, 50), 20);
  }

  void _face(Canvas canvas, Offset c, double r) {
    final ink = Paint()..color = MeadowPalette.ink;
    canvas.drawCircle(c + Offset(-r * 0.35, -r * 0.15), r * 0.11, ink);
    canvas.drawCircle(c + Offset(r * 0.35, -r * 0.15), r * 0.11, ink);
    final blush = Paint()..color = MeadowPalette.blush;
    canvas.drawCircle(c + Offset(-r * 0.6, r * 0.15), r * 0.16, blush);
    canvas.drawCircle(c + Offset(r * 0.6, r * 0.15), r * 0.16, blush);
    canvas.drawArc(
      Rect.fromCircle(center: c + Offset(0, r * 0.02), radius: r * 0.3),
      pi * 0.2,
      pi * 0.6,
      false,
      Paint()
        ..color = MeadowPalette.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.09
        ..strokeCap = StrokeCap.round,
    );
  }

  void _stroke(
    Canvas canvas,
    Path path,
    double width, {
    Color color = MeadowPalette.ink,
  }) {
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(MeadowSpritePainter old) =>
      old.sprite != sprite || old.seed != seed;
}
