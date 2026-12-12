import 'dart:math';

import 'package:flutter/material.dart';

import '../skins/meadow/meadow_sprites.dart';
import '../design/tokens.dart';
import 'common/things.dart';
import 'common/villagers.dart';
import 'instruments/instruments_scene.dart';
import 'speech/sound_world_scene.dart';

/// Animated miniature of each scene for the menu, so a child can recognize where each
/// button leads before being able to read.
class SceneIconPainter extends CustomPainter {
  SceneIconPainter(this.id, this.clock, {this.tint = Palette.sun})
    : super(repaint: clock);

  final String id;

  /// World color, used by the placeholder egg.
  final Color tint;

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
      case 'learn_what':
        _whatIsThis(canvas, size);
      case 'speech_sound_world':
        _soundWorld(canvas, size);
      case 'speech_who_says':
        _whoSays(canvas, size);
      case 'learn_hide':
        _hide(canvas, size);
      case 'learn_count':
        _count(canvas, size);
      case 'learn_where':
        _whereIs(canvas, size);
      default:
        _egg(canvas, size);
    }
    canvas.restore();
  }

  /// Two objects on a rug; every few seconds one of them does its thing, as in the scene.
  void _whatIsThis(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rug = Rect.fromCenter(
      center: Offset(w * 0.5, h * 0.8),
      width: w * 0.9,
      height: h * 0.24,
    );
    canvas.drawOval(rug, Paint()..color = Palette.light(Palette.pink));
    canvas.drawOval(
      rug,
      Paint()
        ..color = Palette.inkFor(Palette.pink)
        ..style = PaintingStyle.stroke
        ..strokeWidth = Line.width,
    );
    final cycle = _t % 5;
    for (final (thing, x, start) in [
      (Thing.pera, 0.3, 0.0),
      (Thing.pelota, 0.7, 2.5),
    ]) {
      final local = cycle - start;
      final action = local >= 0 && local < thing.actionSeconds
          ? local / thing.actionSeconds
          : null;
      paintThing(
        canvas,
        thing,
        Offset(w * x, h * 0.8),
        h * 0.5,
        ThingPose(action: action, time: _t),
      );
    }
  }

  /// The sound buddy puffing up and popping a "p" toward a duck, every few seconds.
  void _soundWorld(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final cycle = _t % 3;
    final puff = cycle < 0.6 ? cycle / 0.6 : 0.0;
    final open = cycle >= 0.6 && cycle < 1.2 ? 1 - (cycle - 0.6) / 0.6 : 0.0;
    paintThing(
      canvas,
      Thing.pato,
      Offset(w * 0.76, h * 0.86),
      h * 0.4,
      ThingPose(time: _t),
    );
    if (open > 0) {
      final x = w * (0.45 + (1 - open) * 0.2);
      canvas.drawCircle(
        Offset(x, h * 0.62),
        w * (0.05 + (1 - open) * 0.04),
        Paint()..color = Colors.white.withValues(alpha: open),
      );
    }
    paintSoundBuddy(
      canvas,
      Offset(w * 0.36, h * 0.5),
      w * 0.28,
      BuddyPose(puff: puff, open: open, look: const Offset(1, 0.3)),
    );
  }

  /// A cow and a dog side by side; one of them waves now and then, as if answering.
  void _whoSays(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final cycle = _t % 4;
    for (final (kind, x, right, start) in [
      (AnimalKind.cow, 0.3, true, 0.0),
      (AnimalKind.dog, 0.72, false, 2.0),
    ]) {
      final local = cycle - start;
      final active = local >= 0 && local < 1.4;
      final hop = active
          ? sin(pi * (local / 1.4).clamp(0.0, 1.0)) * h * 0.06
          : 0.0;
      paintVillager(
        canvas,
        kind,
        Offset(w * x, h * 0.92 - hop),
        h * 0.62,
        VillagerPose(
          wave: active ? 1 : 0,
          talk: active ? (0.5 + 0.5 * sin(_t * 14)).abs() : 0,
          facingRight: right,
        ),
        time: _t,
        pixel: false,
      );
    }
  }

  /// The duck peeking out from behind a bush now and then.
  void _hide(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final cycle = _t % 3.2;
    final peek = cycle > 1.6 ? sin(pi * (cycle - 1.6) / 1.6) : 0.0;
    paintThing(
      canvas,
      Thing.pato,
      Offset(w * (0.5 + peek * 0.28), h * 0.86),
      h * 0.42,
      ThingPose(time: _t),
    );
    var bush = Path();
    for (final (dx, dy, r, v) in [
      (0.32, 0.6, 0.2, 0),
      (0.68, 0.6, 0.2, 1),
      (0.5, 0.48, 0.26, 2),
      (0.4, 0.72, 0.2, 3),
      (0.6, 0.72, 0.2, 4),
    ]) {
      bush = Path.combine(
        PathOperation.union,
        bush,
        placed(crayonCircles[v], Offset(w * dx, h * dy), w * r),
      );
    }
    canvas.drawPath(bush, Paint()..color = Palette.leaf);
    canvas.drawPath(
      bush,
      Paint()
        ..color = Palette.inkFor(Palette.leaf)
        ..style = PaintingStyle.stroke
        ..strokeWidth = Line.width,
    );
  }

  /// A ball and a duck under a question mark; one, then the other, acts.
  void _whereIs(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final pick = (_t / 2).floor() % 2;
    final local = _t % 2;
    final things = [Thing.pelota, Thing.pato];
    for (var i = 0; i < 2; i++) {
      final base = Offset(w * (0.3 + i * 0.4), h * 0.86);
      final s = h * 0.46;
      final active = i == pick && local > 0.6 && local < 1.6;
      paintThing(
        canvas,
        things[i],
        base,
        s,
        ThingPose(
          action: active ? ((local - 0.6) / 1.0).clamp(0.0, 1.0) : null,
          time: _t + i,
        ),
      );
    }
    // A question mark bubble over the pair.
    final c = Offset(w * 0.5, h * 0.2);
    final r = h * 0.14 * (1 + 0.05 * sin(_t * 3));
    canvas.drawCircle(c, r, Paint()..color = Colors.white);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = Palette.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = Line.width * 0.8,
    );
    final text = TextPainter(
      text: TextSpan(
        text: '?',
        style: TextStyle(
          color: Palette.ink,
          fontSize: r * 1.4,
          fontWeight: FontWeight.w800,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text.paint(canvas, c - Offset(text.width / 2, text.height / 2));
  }

  /// Three ducklings; numbers pop up over them one by one, then start again.
  void _count(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final shown = (_t % 4.8 / 1.2).floor(); // 0..3, then a pause on 3
    for (var i = 0; i < 3; i++) {
      final base = Offset(w * (0.22 + i * 0.28), h * 0.88);
      final s = h * 0.34;
      paintThing(canvas, Thing.pato, base, s, ThingPose(time: _t + i));
      if (i < shown) {
        final c = base + Offset(0, -s * 1.25);
        final r = s * 0.24;
        canvas.drawCircle(c, r, Paint()..color = Palette.sun);
        canvas.drawCircle(
          c,
          r,
          Paint()
            ..color = Palette.inkFor(Palette.sun)
            ..style = PaintingStyle.stroke
            ..strokeWidth = Line.width * 0.8,
        );
        final text = TextPainter(
          text: TextSpan(
            text: '${i + 1}',
            style: TextStyle(
              color: Palette.ink,
              fontSize: r * 1.35,
              fontWeight: FontWeight.w800,
              height: 1,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        text.paint(canvas, c - Offset(text.width / 2, text.height / 2));
      }
    }
  }

  /// Placeholder for a scene still being made: a sleepy egg that rocks now and then,
  /// as if something were about to hatch.
  void _egg(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // Each egg rocks on its own schedule (seeded by its color and position on screen).
    final seed = (tint.toARGB32() % 97) / 97 * 4;
    final phase = (_t + seed + id.length) % 4.2;
    final rock = phase < 0.9
        ? sin(phase / 0.9 * 4 * pi) * 0.14 * (1 - phase / 0.9)
        : 0.0;
    final bottom = Offset(w / 2, h * 0.86);
    canvas.save();
    canvas.translate(bottom.dx, bottom.dy);
    canvas.rotate(rock);
    canvas.translate(-bottom.dx, -bottom.dy);

    final ew = w * 0.56, top = h * 0.16, bot = h * 0.86;
    final mid = top + (bot - top) * 0.6;
    final cx = w / 2;
    const k = 0.56;
    final egg = Path()
      ..moveTo(cx, top)
      ..cubicTo(
        cx + ew / 2 * k,
        top,
        cx + ew / 2,
        mid - (mid - top) * k,
        cx + ew / 2,
        mid,
      )
      ..cubicTo(
        cx + ew / 2,
        mid + (bot - mid) * k,
        cx + ew / 2 * k,
        bot,
        cx,
        bot,
      )
      ..cubicTo(
        cx - ew / 2 * k,
        bot,
        cx - ew / 2,
        mid + (bot - mid) * k,
        cx - ew / 2,
        mid,
      )
      ..cubicTo(
        cx - ew / 2,
        mid - (mid - top) * k,
        cx - ew / 2 * k,
        top,
        cx,
        top,
      )
      ..close();
    canvas.drawPath(
      egg.shift(FlatShadow.offset),
      Paint()..color = FlatShadow.color,
    );
    canvas.drawPath(
      egg,
      Paint()..color = Color.lerp(Palette.paper, const Color(0xFFFFFFFF), 0.5)!,
    );
    // Soft spots in the world's color.
    canvas.save();
    canvas.clipPath(egg);
    final spot = Paint()..color = Palette.light(tint);
    for (final (fx, fy, r) in [
      (0.36, 0.3, 0.07),
      (0.62, 0.24, 0.05),
      (0.7, 0.62, 0.08),
      (0.3, 0.74, 0.06),
    ]) {
      canvas.drawCircle(Offset(w * fx, h * fy), w * r, spot);
    }
    canvas.restore();
    canvas.drawPath(
      egg,
      Paint()
        ..color = Palette.inkFor(tint)
        ..style = PaintingStyle.stroke
        ..strokeWidth = Line.width
        ..strokeJoin = StrokeJoin.round,
    );
    paintFace(canvas, Offset(cx, h * 0.55), w * 0.34, mood: Mood.sleepy);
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

/// Look of one menu page: its sky, two hill layers and the trail between icons.
class MenuWorld {
  const MenuWorld({
    required this.sky,
    required this.farHill,
    required this.nearHill,
    required this.nearInk,
    required this.trail,
    required this.accent,
  });

  final Color sky, farHill, nearHill, nearInk, trail;

  /// Signature color of the world (placeholder eggs, details).
  final Color accent;

  /// Group 1, sensory: warm peach sky over mint and green hills.
  static final meadow = MenuWorld(
    sky: const Color(0xFFFFE6C9),
    farHill: Palette.light(Palette.mint),
    nearHill: Palette.light(Palette.leaf),
    nearInk: Palette.inkFor(Palette.leaf),
    trail: const Color(0xFFE2B98C),
    accent: Palette.sun,
  );

  /// Group 2, speech and sounds: pink-lilac dusk.
  static final dusk = MenuWorld(
    sky: const Color(0xFFF6DCEB),
    farHill: Palette.light(Palette.pink),
    nearHill: Palette.light(Palette.lilac),
    nearInk: Palette.inkFor(Palette.lilac),
    trail: const Color(0xFFD9A5C8),
    accent: Palette.lilac,
  );

  /// Group 3, words, numbers and logic: clear blue day over sandy hills.
  static final daylight = MenuWorld(
    sky: const Color(0xFFD3ECFA),
    farHill: Palette.light(Palette.mint),
    nearHill: Palette.light(Palette.lemon),
    nearInk: Palette.inkFor(Palette.sun),
    trail: const Color(0xFFE0B878),
    accent: Palette.sky,
  );
}

/// Background for the whole strip of menu pages, scrolled with the [scroll] controller:
/// sky, drifting clouds and two hill layers whose colors blend from one world into the
/// next, a dotted crayon path through every icon, and a flat shadow under each icon that
/// shrinks as the icon floats up.
class MenuBackdropPainter extends CustomPainter {
  MenuBackdropPainter({
    required this.clock,
    required this.scroll,
    required this.pageWidth,
    required this.worlds,
    required this.centers,
    required this.iconSize,
    required this.bobPhase,
  }) : super(repaint: Listenable.merge([clock, scroll]));

  final Animation<double> clock;
  final ScrollController scroll;
  final double pageWidth;
  final List<MenuWorld> worlds;

  /// Icon centers in strip coordinates (page i spans i * pageWidth .. (i + 1) * pageWidth).
  final List<Offset> centers;
  final double iconSize;
  final double Function(int index) bobPhase;

  /// Same float as the icons (see _MenuIcon): 4 px at 1.1 rad/s.
  double _bob(int i, double t) => sin(t * 1.1 + bobPhase(i));

  static final Path _cloud = Path.combine(
    PathOperation.union,
    Path()
      ..addOval(Rect.fromCircle(center: const Offset(-40, 10), radius: 32))
      ..addOval(Rect.fromCircle(center: const Offset(40, 12), radius: 30)),
    Path()
      ..addOval(Rect.fromCircle(center: const Offset(0, -8), radius: 44))
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTRB(-70, 0, 70, 42),
          const Radius.circular(21),
        ),
      ),
  );

  Paint _stroke(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;

  double get _stripWidth => pageWidth * worlds.length;

  /// Horizontal gradient across the strip: each world's color at its page center.
  Shader _across(Color Function(MenuWorld w) pick, double h) {
    final n = worlds.length;
    return LinearGradient(
      colors: [for (final w in worlds) pick(w)],
      stops: n == 1 ? null : [for (var i = 0; i < n; i++) (i + 0.5) / n],
    ).createShader(Rect.fromLTWH(0, 0, _stripWidth, h));
  }

  /// [pick] of the world at strip position [x], blended near page edges.
  Color _at(double x, Color Function(MenuWorld w) pick) {
    final f = (x / pageWidth - 0.5).clamp(0.0, worlds.length - 1.0);
    final i = f.floor().clamp(0, worlds.length - 1);
    final j = min(i + 1, worlds.length - 1);
    return Color.lerp(pick(worlds[i]), pick(worlds[j]), f - i)!;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (worlds.isEmpty || pageWidth <= 0) return;
    final t = clock.value * 60;
    final w = size.width, h = size.height;
    final offset = scroll.hasClients && scroll.position.hasContentDimensions
        ? scroll.offset
        : 0.0;
    final stripW = _stripWidth;
    canvas.save();
    canvas.translate(-offset, 0);
    final view = Rect.fromLTWH(offset, 0, w, h);

    // Sky: world colors across, fading to paper toward the ground.
    canvas.drawRect(view, Paint()..shader = _across((w) => w.sky, h));
    canvas.drawRect(
      view,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Palette.paper.withValues(alpha: 0), Palette.paper],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    // Clouds drift slowly over the whole strip; they sit behind everything.
    for (var page = 0; page < worlds.length; page++) {
      for (final (y, speed, scale) in [(0.07, 5.0, 0.6), (0.5, 3.5, 0.45)]) {
        final span = stripW + 200;
        final x =
            span * ((t * speed / span + y * 2.3 + page / worlds.length) % 1) -
            100;
        if (x < view.left - 120 || x > view.right + 120) continue;
        final m = Matrix4.identity()
          ..translateByDouble(x, h * y, 0, 1)
          ..scaleByDouble(scale, scale, 1, 1);
        final cloud = _cloud.transform(m.storage);
        canvas.drawPath(cloud, Paint()..color = const Color(0xFFFFFBF4));
        canvas.drawPath(cloud, _stroke(const Color(0xFFEBCDAB), Line.width));
      }
    }

    // Two hill layers: the far one plain, the near one with an ink edge. The wave runs
    // in strip coordinates so it continues seamlessly from page to page.
    for (final (base, amp, freq, phase, far) in [
      (0.8, 0.03, 1.6, 0.8, true),
      (0.9, 0.025, 2.4, 2.2, false),
    ]) {
      final path = Path()..moveTo(view.left - 12, h);
      for (var x = view.left - 12; x <= view.right + 12; x += 12) {
        path.lineTo(
          x,
          h * base + sin(x / pageWidth * pi * freq + phase) * h * amp,
        );
      }
      path
        ..lineTo(view.right + 12, h)
        ..close();
      canvas.drawPath(
        path,
        Paint()..shader = _across((w) => far ? w.farHill : w.nearHill, h),
      );
      if (!far) {
        canvas.drawPath(
          path,
          _stroke(Colors.white, Line.width)
            ..shader = _across((w) => w.nearInk, h),
        );
      }
    }

    _paintPath(canvas, view);

    for (var i = 0; i < centers.length; i++) {
      if ((centers[i].dx - view.center.dx).abs() > w / 2 + iconSize) continue;
      // Shadow on the "ground" under each icon; smaller when the icon floats up.
      // The icon moves down when the sine is positive (screen y grows downward).
      final lift = (1 - _bob(i, t)) / 2; // 0 low .. 1 high
      final c = centers[i] + Offset(0, iconSize * 0.48);
      canvas.drawOval(
        Rect.fromCenter(
          center: c,
          width: iconSize * (0.62 - lift * 0.1),
          height: iconSize * (0.1 - lift * 0.02),
        ),
        Paint()..color = FlatShadow.color,
      );
    }
    canvas.restore();
  }

  /// Dotted crayon trail through every icon center (Catmull-Rom curve), like a map. It
  /// is one path across all pages, so the dots stay evenly spaced over page edges.
  void _paintPath(Canvas canvas, Rect view) {
    if (centers.length < 2) return;
    final pts = [centers.first, ...centers, centers.last];
    final path = Path()..moveTo(centers.first.dx, centers.first.dy);
    for (var i = 1; i < pts.length - 2; i++) {
      final p0 = pts[i - 1], p1 = pts[i], p2 = pts[i + 1], p3 = pts[i + 2];
      final c1 = p1 + (p2 - p0) / 6;
      final c2 = p2 - (p3 - p1) / 6;
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
    }
    final visible = view.inflate(8);
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 16) {
        final p = metric.getTangentForOffset(d)!.position;
        if (!visible.contains(p)) continue;
        // Skip dots hidden under an icon so the trail reads as going between them.
        if (centers.any((c) => (c - p).distance < iconSize * 0.42)) continue;
        canvas.drawCircle(p, 3.6, Paint()..color = _at(p.dx, (w) => w.trail));
      }
    }
  }

  @override
  bool shouldRepaint(MenuBackdropPainter oldDelegate) =>
      oldDelegate.iconSize != iconSize ||
      oldDelegate.centers != centers ||
      oldDelegate.pageWidth != pageWidth;
}

/// Round sun-colored button with a thick chevron, pointing right when [next].
class MenuArrowPainter extends CustomPainter {
  const MenuArrowPainter({required this.next});

  final bool next;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide * 0.42;
    final disc = placed(crayonCircles[3], c, r);
    canvas.drawPath(
      disc.shift(FlatShadow.offset),
      Paint()..color = FlatShadow.color,
    );
    canvas.drawPath(disc, Paint()..color = Palette.sun);
    canvas.drawPath(
      disc,
      Paint()
        ..color = Palette.inkFor(Palette.sun)
        ..style = PaintingStyle.stroke
        ..strokeWidth = Line.width,
    );
    final d = next ? 1.0 : -1.0;
    final chevron = Path()
      ..moveTo(c.dx - d * r * 0.22, c.dy - r * 0.42)
      ..lineTo(c.dx + d * r * 0.26, c.dy)
      ..lineTo(c.dx - d * r * 0.22, c.dy + r * 0.42);
    canvas.drawPath(
      chevron,
      Paint()
        ..color = const Color(0xFFFFFBF4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.26
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(MenuArrowPainter oldDelegate) => oldDelegate.next != next;
}
