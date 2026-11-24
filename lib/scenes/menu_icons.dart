import 'dart:math';

import 'package:flutter/material.dart';

import '../skins/meadow/meadow_sprites.dart';
import '../design/tokens.dart';
import 'common/villagers.dart';
import 'instruments/instruments_scene.dart';

/// Animated miniature of each scene for the menu, so a child can recognize where each
/// button leads before being able to read.
class SceneIconPainter extends CustomPainter {
  SceneIconPainter(this.id, this.clock) : super(repaint: clock);

  final String id;

  /// Repeating 0..1 over one minute.
  final Animation<double> clock;

  double get _t => clock.value * 60;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    switch (id) {
      case 'free_play':
        _freePlay(canvas, size);
      case 'bubbles':
        _bubbles(canvas, size);
      case 'slime':
        _slime(canvas, size);
      case 'synth':
        _synth(canvas, size);
      case 'instruments':
        _instruments(canvas, size);
      case 'city':
        _city(canvas, size);
    }
    canvas.restore();
  }

  /// A finger taps and a duck pops out, as in the scene.
  void _freePlay(Canvas canvas, Size size) {
    final cycle = _t % 2.4;
    final c = size.center(Offset.zero);
    final s = size.shortestSide * 0.62;
    final pop = Curves.elasticOut.transform((cycle / 0.8).clamp(0, 1));
    canvas.save();
    canvas.translate(c.dx - s / 2, c.dy - s / 2 - 6);
    canvas.translate(s / 2, s / 2);
    canvas.scale(max(0.01, pop));
    canvas.translate(-s / 2, -s / 2);
    MeadowSpritePainter(
      sprite: MeadowSprite.duck,
      seed: 3,
    ).paint(canvas, Size(s, s));
    canvas.restore();
    final ring = (cycle / 0.6).clamp(0.0, 1.0);
    canvas.drawCircle(
      c + Offset(s * 0.28, s * 0.3),
      10 + ring * 24,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Palette.coral.withValues(alpha: 1 - ring),
    );
  }

  Paint _outline(Color c, [double width = Line.width]) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;

  /// A cluster of flat crayon bubbles bobbing in place; the middle one has a face and
  /// pops and regrows now and then.
  void _bubbles(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final u = size.shortestSide;
    const spots = [
      (-0.16, 0.08, 0.2, Palette.sky),
      (0.17, -0.06, 0.16, Palette.pink),
      (0.0, -0.24, 0.12, Palette.leaf),
      (0.24, 0.2, 0.1, Palette.sun),
      (-0.26, -0.18, 0.08, Palette.lilac),
    ];
    for (var k = 0; k < spots.length; k++) {
      final (dx, dy, r0, color) = spots[k];
      final cycle = (_t + k * 0.7) % 3.5;
      final grow = k == 0
          ? Motion.poke.transform((cycle / 0.7).clamp(0.0, 1.0))
          : 1.0;
      final r = u * r0 * grow;
      if (r < 1) continue;
      final squash =
          sin(_t * 2 * pi / Motion.idlePeriod + k) * Motion.idleSquash;
      final center = c + Offset(dx * u, dy * u + sin(_t * 1.6 + k) * u * 0.02);
      final shape = placed(
        crayonCircles[k % crayonCircles.length],
        center,
        r,
        sx: 1 + squash,
        sy: 1 - squash,
        angle: k.toDouble(),
      );
      canvas.drawPath(
        shape,
        Paint()..color = Palette.light(color).withValues(alpha: 0.55),
      );
      canvas.save();
      canvas.clipPath(shape);
      canvas.drawCircle(
        center + Offset(r * 0.35, r * 0.4),
        r * 0.85,
        Paint()..color = color.withValues(alpha: 0.4),
      );
      canvas.restore();
      canvas.drawPath(shape, _outline(Palette.inkFor(color)));
      canvas.drawOval(
        Rect.fromCenter(
          center: center + Offset(-r * 0.38, -r * 0.42),
          width: r * 0.42,
          height: r * 0.26,
        ),
        Paint()..color = const Color(0xE6FFFFFF),
      );
      if (k == 0) paintFace(canvas, center + Offset(0, r * 0.08), r * 1.1);
    }
  }

  /// A blob of toon-shaded slime with a face; a finger carves a groove that closes
  /// behind it.
  void _slime(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final u = size.shortestSide;
    final squash = sin(_t * 2 * pi / Motion.idlePeriod) * Motion.idleSquash;
    final blob = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: c,
        width: u * 0.8 * (1 + squash),
        height: u * 0.62 * (1 - squash),
      ),
      Radius.circular(u * 0.3),
    );
    canvas.drawRRect(
      blob.shift(FlatShadow.offset),
      Paint()..color = FlatShadow.color,
    );
    canvas.drawRRect(blob, Paint()..color = Palette.mint);
    // Toon shading: one flat darker band at the bottom, one flat light band on top.
    canvas.save();
    canvas.clipRRect(blob);
    canvas.drawRect(
      Rect.fromLTRB(blob.left, blob.bottom - u * 0.12, blob.right, blob.bottom),
      Paint()..color = Color.lerp(Palette.mint, Palette.ink, 0.18)!,
    );
    canvas.restore();
    canvas.drawRRect(blob, _outline(Palette.inkFor(Palette.mint)));
    canvas.drawOval(
      Rect.fromCenter(
        center: c + Offset(-u * 0.2, -u * 0.17),
        width: u * 0.22,
        height: u * 0.08,
      ),
      Paint()..color = const Color(0xE6FFFFFF),
    );
    paintFace(canvas, c + Offset(u * 0.12, -u * 0.04), u * 0.3);
    Offset along(double k) =>
        c + Offset(sin(k) * u * 0.27, u * 0.1 + cos(k * 1.7) * u * 0.08);
    const steps = 12;
    for (var i = 0; i < steps; i++) {
      final age = i / steps;
      final a = along(_t * 1.4 - age * 1.2);
      final b = along(_t * 1.4 - (i + 1) / steps * 1.2);
      final w = u * 0.09 * (1 - age);
      canvas.drawLine(a, b, _outline(Palette.inkFor(Palette.mint), w + 5));
      canvas.drawLine(a, b, _outline(Palette.paper, w));
    }
    final finger = along(_t * 1.4);
    canvas.drawCircle(finger, u * 0.05, Paint()..color = Palette.coral);
    canvas.drawCircle(
      finger,
      u * 0.05,
      _outline(Palette.inkFor(Palette.coral)),
    );
  }

  /// A smiling dot gliding along a warm, ink-outlined wave.
  void _synth(Canvas canvas, Size size) {
    final w = size.shortestSide * 0.8;
    final left = (size.width - w) / 2;
    final mid = size.height * 0.5;
    final amp = size.shortestSide * 0.16;
    double yAt(double x) =>
        mid + sin((x - left) / w * 2 * pi * 1.5 + _t * 2) * amp;
    final path = Path()..moveTo(left, yAt(left));
    for (var x = left; x <= left + w; x += 3) {
      path.lineTo(x, yAt(x));
    }
    canvas.drawPath(path, _outline(Palette.ink, 15));
    canvas.drawPath(
      path,
      _outline(Palette.coral, 10)
        ..shader = const LinearGradient(
          colors: [
            Palette.lilac,
            Palette.sky,
            Palette.leaf,
            Palette.sun,
            Palette.coral,
          ],
        ).createShader(Rect.fromLTWH(left, 0, w, size.height)),
    );
    final fx = left + w * (0.5 + 0.4 * sin(_t * 0.8));
    final f = Offset(fx, yAt(fx));
    final r = size.shortestSide * 0.1;
    canvas.drawCircle(f, r, Paint()..color = Palette.lemon);
    canvas.drawCircle(f, r, _outline(Palette.inkFor(Palette.lemon)));
    paintFace(canvas, f, r * 1.4);
  }

  void _instruments(Canvas canvas, Size size) {
    final s = size.shortestSide;
    for (final (kind, dx, scale, phase) in [
      (InstrumentKind.guitar, -0.17, 0.52, 0.0),
      (InstrumentKind.drum, 0.24, 0.36, 0.6),
    ]) {
      canvas.save();
      canvas.translate(size.width / 2 + dx * s, size.height * 0.5);
      // Each one "gets played" in turn.
      final bump = (_t + phase) % 1.2 < 0.15;
      canvas.scale(bump ? 1.08 : 1.0);
      canvas.rotate(sin(_t * 2 + phase) * 0.05);
      paintInstrument(canvas, kind, s * scale);
      canvas.restore();
    }
  }

  /// A tiny isometric plaza with a villager waving.
  void _city(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height * 0.62);
    final tw = size.shortestSide * 0.36, th = tw / 2;
    final slab = th * 0.35;
    final l = c + Offset(-tw * 1.5, 0), r = c + Offset(tw * 1.5, 0);
    final b = c + Offset(0, th * 1.5);
    canvas.drawPath(
      Path()
        ..moveTo(l.dx, l.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(b.dx, b.dy + slab)
        ..lineTo(l.dx, l.dy + slab)
        ..close(),
      Paint()..color = const Color(0xFFC79A74),
    );
    canvas.drawPath(
      Path()
        ..moveTo(r.dx, r.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(b.dx, b.dy + slab)
        ..lineTo(r.dx, r.dy + slab)
        ..close(),
      Paint()..color = const Color(0xFFAD8260),
    );
    for (var i = -1; i <= 1; i++) {
      for (var j = -1; j <= 1; j++) {
        final center = c + Offset((i - j) * tw / 2, (i + j) * th / 2);
        final diamond = Path()
          ..moveTo(center.dx, center.dy - th / 2)
          ..lineTo(center.dx + tw / 2, center.dy)
          ..lineTo(center.dx, center.dy + th / 2)
          ..lineTo(center.dx - tw / 2, center.dy)
          ..close();
        canvas.drawPath(
          diamond,
          Paint()
            ..color = (i + j).isEven
                ? Palette.light(Palette.leaf)
                : Palette.leaf,
        );
      }
    }
    paintVillager(
      canvas,
      AnimalKind.cat,
      c + const Offset(0, 6),
      size.shortestSide * 0.62,
      VillagerPose(wave: (sin(_t * 1.2) + 1) / 2 > 0.4 ? 1 : 0),
      time: _t,
    );
  }

  @override
  bool shouldRepaint(SceneIconPainter oldDelegate) => oldDelegate.id != id;
}

/// The home button: a little house on a round white badge.
class HomeButtonFace extends StatelessWidget {
  const HomeButtonFace({super.key});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBF4),
        shape: BoxShape.circle,
        border: Border.all(color: Palette.ink, width: Line.width),
        boxShadow: const [
          BoxShadow(color: FlatShadow.color, offset: FlatShadow.offset),
        ],
      ),
      child: CustomPaint(painter: _HousePainter()),
    );
  }
}

class _HousePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final u = size.shortestSide / 100;
    canvas.save();
    canvas.scale(u);
    const ink = Palette.ink;
    final stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeJoin = StrokeJoin.round;
    final wall = RRect.fromRectAndRadius(
      const Rect.fromLTRB(30, 46, 70, 76),
      const Radius.circular(4),
    );
    canvas.drawRRect(wall, Paint()..color = Palette.lemon);
    canvas.drawRRect(wall, stroke);
    final roof = Path()
      ..moveTo(22, 50)
      ..lineTo(50, 24)
      ..lineTo(78, 50)
      ..close();
    canvas.drawPath(roof, Paint()..color = Palette.coral);
    canvas.drawPath(roof, stroke);
    final door = RRect.fromRectAndCorners(
      const Rect.fromLTRB(44, 58, 56, 76),
      topLeft: const Radius.circular(6),
      topRight: const Radius.circular(6),
    );
    canvas.drawRRect(door, Paint()..color = Palette.sky);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HousePainter oldDelegate) => false;
}
