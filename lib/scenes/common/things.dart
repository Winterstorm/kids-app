import 'dart:math';

import 'package:flutter/material.dart';

import '../../design/tokens.dart';
import '../../skins/hand_drawn.dart';

/// Everyday objects that scenes name aloud ("¡Pelota!"). Each one is drawn flat with an
/// ink outline (docs/visual-guide.md) and has its own little "thing it does" when
/// touched: the ball bounces, the duck hops and flaps, the bread squishes and steams,
/// the pear swings, the fish leaps and flips.
enum Thing {
  pelota,
  pato,
  pan,
  pera,
  pez;

  /// Spoken line ids (tool/voice_lines.dart): the excited name and the calm repetition.
  String get word => 'word_$name';
  String get phrase => 'phrase_$name';

  /// Seconds the touch action lasts.
  double get actionSeconds => switch (this) {
    Thing.pelota => 1.3,
    Thing.pato => 1.2,
    Thing.pan => 1.0,
    Thing.pera => 1.6,
    Thing.pez => 1.3,
  };
}

/// Where a thing is in its life on screen.
class ThingPose {
  const ThingPose({this.action, this.time = 0, this.look = Offset.zero});

  /// 0..1 progress of the touch action, or null when idle.
  final double? action;

  /// Scene clock in seconds, for idle breathing and small idle motions.
  final double time;

  /// Where the faces look (unit-ish direction).
  final Offset look;
}

/// Unit size: things are drawn in a box about 100 tall, with the origin at the middle of
/// their base (where the shadow sits).
const thingHeight = 100.0;

/// Center of a thing's body in unit coordinates, for hit tests and effects.
const thingCenter = Offset(0, -46);

/// Paints [thing] at [base] (middle of its resting point) scaled so it is [size] tall.
void paintThing(
  Canvas canvas,
  Thing thing,
  Offset base,
  double size,
  ThingPose pose,
) {
  final k = size / thingHeight;
  final a = pose.action;
  final m = _motion(thing, a, pose.time);

  // Flat shadow on the ground; it shrinks as the thing rises.
  final rise = (-m.offset.dy / 60).clamp(0.0, 1.0);
  canvas.drawOval(
    Rect.fromCenter(
      center: base,
      width: size * (0.78 - rise * 0.3),
      height: size * (0.14 - rise * 0.05),
    ),
    Paint()..color = FlatShadow.color,
  );

  canvas.save();
  canvas.translate(base.dx, base.dy);
  canvas.scale(k);
  canvas.translate(m.offset.dx, m.offset.dy);
  // Rotate and squash about the pivot (bottom for squashes, stem for the pear).
  canvas.translate(m.pivot.dx, m.pivot.dy);
  canvas.rotate(m.angle);
  canvas.scale(m.sx, m.sy);
  canvas.translate(-m.pivot.dx, -m.pivot.dy);
  switch (thing) {
    case Thing.pelota:
      _ball(canvas);
    case Thing.pato:
      _duck(canvas, a, pose);
    case Thing.pan:
      _bread(canvas, pose);
    case Thing.pera:
      _pear(canvas, a, pose.time);
    case Thing.pez:
      _fish(canvas, a, pose.time);
  }
  canvas.restore();
}

class _Motion {
  const _Motion({
    this.offset = Offset.zero,
    this.angle = 0,
    this.sx = 1,
    this.sy = 1,
    this.pivot = Offset.zero,
  });
  final Offset offset;
  final double angle, sx, sy;
  final Offset pivot;
}

/// Body motion for idle (slow breathing) and for the touch action [a] (0..1).
_Motion _motion(Thing thing, double? a, double time) {
  final breathe = sin(time * 2 * pi / Motion.idlePeriod);
  if (a == null) {
    return switch (thing) {
      // The fish never rests: it hovers and sways as if swimming.
      Thing.pez => _Motion(
        offset: Offset(0, -10 + sin(time * 1.6) * 3),
        angle: sin(time * 1.3) * 0.06,
        pivot: thingCenter,
      ),
      Thing.pera => _Motion(angle: breathe * 0.03, pivot: const Offset(0, -92)),
      _ => _Motion(sx: 1 + breathe * 0.015, sy: 1 - breathe * 0.015),
    };
  }
  final fade = 1 - a;
  switch (thing) {
    case Thing.pelota:
      // Two bounces, the second lower, squashing on each landing.
      final hops = a * 2;
      final h = sin(pi * (hops % 1)) * (hops < 1 ? 70 : 32);
      final landing = (hops % 1 < 0.12 || hops % 1 > 0.88) ? 1.0 : 0.0;
      final squash = landing * 0.16 * fade;
      return _Motion(
        offset: Offset(0, -h),
        sx: 1 + squash,
        sy: 1 - squash,
        angle: a * 2 * pi * 0.5,
        pivot: thingCenter,
      );
    case Thing.pato:
      // Crouch, hop, land with a little squash.
      final hop = a < 0.15 ? 0.0 : sin(pi * ((a - 0.15) / 0.6).clamp(0, 1));
      final crouch = a < 0.15
          ? sin(pi * a / 0.15) * 0.12
          : a > 0.75
          ? sin(pi * (a - 0.75) / 0.25) * 0.1
          : 0.0;
      return _Motion(
        offset: Offset(0, -hop * 38),
        sx: 1 + crouch,
        sy: 1 - crouch,
        angle: sin(a * pi * 4) * 0.08 * fade,
      );
    case Thing.pan:
      // Big soft squish that springs back.
      final s = sin(a * pi * 3) * exp(-a * 3) * 0.28;
      return _Motion(sx: 1 + s, sy: 1 - s);
    case Thing.pera:
      // Swings from its stem like a pendulum, slowly settling.
      return _Motion(
        angle: sin(a * pi * 4) * 0.45 * fade,
        pivot: const Offset(0, -92),
      );
    case Thing.pez:
      // Leaps in an arc and does a full flip.
      final h = sin(pi * a) * 55;
      return _Motion(
        offset: Offset(0, -10 - h),
        angle: Curves.easeInOut.transform(a) * 2 * pi,
        pivot: thingCenter,
      );
  }
}

// ---- Drawing ---------------------------------------------------------------------------

Paint _fill(Color c) => Paint()..color = c;

Paint _ink(Color c, [double width = Line.width]) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeJoin = StrokeJoin.round
  ..strokeCap = StrokeCap.round;

/// Outlines are roughened once per shape and cached (visual guide rule 3).
final Map<String, Path> _shapes = {};

Path _shape(String key, Path Function() build) => _shapes.putIfAbsent(
  key,
  () => roughen(
    build(),
    Random(key.hashCode),
    // Things are drawn about 1.5-3x their unit size, so keep the tremble subtle.
    step: Line.step * 2,
    amplitude: Line.wobble * 0.3,
  ),
);

/// Flat white highlight, upper left (light always comes from there).
void _shine(Canvas c, Offset at, double w, double h) {
  c.drawOval(
    Rect.fromCenter(center: at, width: w, height: h),
    _fill(const Color(0xCCFFFFFF)),
  );
}

void _ball(Canvas c) {
  const center = thingCenter;
  const r = 42.0;
  final body = _shape(
    'ball',
    () => Path()..addOval(Rect.fromCircle(center: center, radius: r)),
  );
  c.drawPath(body, _fill(Palette.coral));
  c.save();
  c.clipPath(body);
  // A wide lemon band and a sky cap, like a beach ball.
  final band = Path()
    ..moveTo(center.dx - r, center.dy - 6)
    ..quadraticBezierTo(center.dx, center.dy - 26, center.dx + r, center.dy - 6)
    ..lineTo(center.dx + r, center.dy + 14)
    ..quadraticBezierTo(center.dx, center.dy - 6, center.dx - r, center.dy + 14)
    ..close();
  c.drawPath(band, _fill(Palette.lemon));
  c.drawCircle(
    center + const Offset(0, r * 1.05),
    r * 0.55,
    _fill(Palette.sky),
  );
  c.restore();
  _shine(c, center + const Offset(-16, -20), 18, 11);
  c.drawPath(body, _ink(Palette.inkFor(Palette.coral)));
}

void _duck(Canvas c, double? a, ThingPose pose) {
  const yellow = Palette.lemon;
  final ink = _ink(Palette.inkFor(Palette.sun));
  // Feet.
  for (final x in [-12.0, 8.0]) {
    c.drawOval(
      Rect.fromCenter(center: Offset(x, -3), width: 18, height: 7),
      _fill(Palette.sun),
    );
  }
  final body = _shape(
    'duck_body',
    () => Path()
      ..addOval(
        Rect.fromCenter(center: const Offset(-4, -30), width: 82, height: 52),
      ),
  );
  // Little tail tuft on the left.
  final tail = _shape(
    'duck_tail',
    () => Path()
      ..moveTo(-40, -38)
      ..lineTo(-52, -54)
      ..lineTo(-30, -48)
      ..close(),
  );
  c.drawPath(tail, _fill(yellow));
  c.drawPath(tail, ink);
  c.drawPath(body, _fill(yellow));
  c.drawPath(body, ink);
  // Wing flaps during the action.
  final flap = a == null ? 0.0 : sin(a * pi * 8) * 0.6 * (1 - a);
  c.save();
  c.translate(-8, -34);
  c.rotate(-0.2 - flap);
  final wing = _shape(
    'duck_wing',
    () => Path()
      ..addOval(Rect.fromCenter(center: Offset.zero, width: 38, height: 22)),
  );
  c.drawPath(wing, _fill(Color.lerp(yellow, Palette.sun, 0.45)!));
  c.drawPath(wing, ink);
  c.restore();
  // Head with beak.
  const head = Offset(20, -66);
  final beak = _shape(
    'duck_beak',
    () => Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: head + const Offset(23, 4),
            width: 22,
            height: 11,
          ),
          const Radius.circular(6),
        ),
      ),
  );
  c.drawPath(beak, _fill(Palette.sun));
  c.drawPath(beak, _ink(Palette.inkFor(Palette.sun)));
  final headPath = _shape(
    'duck_head',
    () => Path()..addOval(Rect.fromCircle(center: head, radius: 21)),
  );
  c.drawPath(headPath, _fill(yellow));
  c.drawPath(headPath, ink);
  _shine(c, head + const Offset(-8, -9), 9, 6);
  // One dot eye (side view) and a blush.
  c.drawCircle(head + const Offset(7, -3), 3.4, _fill(Palette.ink));
  c.drawCircle(head + const Offset(5.8, -4.3), 1.1, _fill(Colors.white));
  c.drawOval(
    Rect.fromCenter(center: head + const Offset(4, 7), width: 9, height: 5),
    _fill(const Color(0x66FF7A8A)),
  );
}

void _bread(Canvas c, ThingPose pose) {
  const crust = Color(0xFFE9A95E);
  const top = Color(0xFFD48B44);
  final loaf = _shape(
    'bread',
    () => Path()
      ..moveTo(-44, -6)
      ..lineTo(-44, -38)
      ..cubicTo(-44, -84, 44, -84, 44, -38)
      ..lineTo(44, -6)
      ..quadraticBezierTo(44, 0, 38, 0)
      ..lineTo(-38, 0)
      ..quadraticBezierTo(-44, 0, -44, -6)
      ..close(),
  );
  c.drawPath(loaf, _fill(crust));
  c.save();
  c.clipPath(loaf);
  // Darker baked dome on top.
  c.drawOval(
    Rect.fromCenter(center: const Offset(0, -62), width: 96, height: 40),
    _fill(top),
  );
  // Light scoring cuts.
  for (final x in [-20.0, 0.0, 20.0]) {
    c.drawLine(
      Offset(x - 6, -70),
      Offset(x + 6, -58),
      _ink(const Color(0xFFF6D29C), 4),
    );
  }
  c.restore();
  _shine(c, const Offset(-22, -60), 14, 8);
  c.drawPath(loaf, _ink(Palette.inkFor(top)));
  // The bread is one of the things with a face (about 40 %).
  paintFace(c, const Offset(0, -26), 40, look: pose.look);
}

void _pear(Canvas c, double? a, double time) {
  const skin = Color(0xFFC9DE5C);
  final body = _shape('pear', () {
    final lower = Path()
      ..addOval(Rect.fromCircle(center: const Offset(0, -34), radius: 32));
    final upper = Path()
      ..addOval(Rect.fromCircle(center: const Offset(0, -66), radius: 19));
    final neck = Path()
      ..moveTo(-19, -66)
      ..quadraticBezierTo(-26, -48, -30, -40)
      ..lineTo(30, -40)
      ..quadraticBezierTo(26, -48, 19, -66)
      ..close();
    return Path.combine(
      PathOperation.union,
      Path.combine(PathOperation.union, lower, upper),
      neck,
    );
  });
  // Stem and leaf (the leaf flutters while it swings).
  c.drawLine(
    const Offset(0, -84),
    const Offset(3, -96),
    _ink(const Color(0xFF8A5A3C), 4.5),
  );
  final flutter = a == null ? sin(time * 1.2) * 0.05 : sin(a * pi * 6) * 0.3;
  c.save();
  c.translate(3, -92);
  c.rotate(-0.5 + flutter);
  final leaf = _shape(
    'pear_leaf',
    () => Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(10, -10, 24, -2)
      ..quadraticBezierTo(10, 8, 0, 0)
      ..close(),
  );
  c.drawPath(leaf, _fill(Palette.leaf));
  c.drawPath(leaf, _ink(Palette.inkFor(Palette.leaf), 2.4));
  c.restore();
  c.drawPath(body, _fill(skin));
  c.save();
  c.clipPath(body);
  // Flat darker side on the lower right.
  c.drawCircle(const Offset(18, -22), 26, _fill(const Color(0xFFB2C94A)));
  c.restore();
  _shine(c, const Offset(-12, -50), 12, 18);
  c.drawPath(body, _ink(Palette.inkFor(skin)));
}

void _fish(Canvas c, double? a, double time) {
  const blue = Palette.sky;
  final ink = _ink(Palette.inkFor(blue));
  // Tail wags faster during the leap.
  final wag = sin(time * (a == null ? 5 : 14)) * (a == null ? 0.18 : 0.35);
  c.save();
  c.translate(-30, -46);
  c.rotate(wag);
  final tail = _shape(
    'fish_tail',
    () => Path()
      ..moveTo(4, 0)
      ..lineTo(-22, -18)
      ..quadraticBezierTo(-14, 0, -22, 18)
      ..close(),
  );
  c.drawPath(tail, _fill(Palette.lilac));
  c.drawPath(tail, _ink(Palette.inkFor(Palette.lilac)));
  c.restore();
  // Top fin, behind the body.
  final fin = _shape(
    'fish_fin',
    () => Path()
      ..moveTo(-8, -66)
      ..quadraticBezierTo(4, -84, 18, -67)
      ..close(),
  );
  c.drawPath(fin, _fill(Palette.lilac));
  c.drawPath(fin, _ink(Palette.inkFor(Palette.lilac)));
  final body = _shape(
    'fish',
    () => Path()
      ..addOval(
        Rect.fromCenter(center: const Offset(4, -46), width: 74, height: 46),
      ),
  );
  c.drawPath(body, _fill(blue));
  c.save();
  c.clipPath(body);
  for (final x in [-8.0, 6.0]) {
    c.drawLine(
      Offset(x, -70),
      Offset(x - 4, -22),
      _ink(Palette.light(blue), 5),
    );
  }
  c.restore();
  c.drawPath(body, ink);
  _shine(c, const Offset(-4, -58), 14, 7);
  // Eye and a small smile.
  c.drawCircle(const Offset(26, -50), 4, _fill(Palette.ink));
  c.drawCircle(const Offset(24.6, -51.4), 1.3, _fill(Colors.white));
  c.drawArc(
    Rect.fromCenter(center: const Offset(30, -40), width: 10, height: 7),
    0.3,
    pi - 0.9,
    false,
    _ink(Palette.ink, 2),
  );
}

/// One object placed in a scene, with its touch action and entrance state.
class ThingSlot {
  ThingSlot(this.thing);

  Thing thing;

  /// Touch action progress in seconds, or null when idle.
  double? actionTime;

  /// 0 hidden .. 1 fully in (entering pops in with an overshoot).
  double shown = 0;
  bool leaving = false;

  /// Delay before entering, to stagger a new set.
  double enterDelay = 0;

  /// Seconds left before a drag can trigger this object again.
  double dragCooldown = 0;

  /// Body circle on screen, refreshed every frame.
  Offset center = Offset.zero;
  double radius = 0;

  double? get action => actionTime == null
      ? null
      : (actionTime! / thing.actionSeconds).clamp(0.0, 1.0);
}

/// Soft daylight room: blue wall fading to paper, a low window of sky, and a floor.
void paintLearnRoom(Canvas canvas, Size size) {
  final rect = Offset.zero & size;
  canvas.drawRect(
    rect,
    Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFD3ECFA), Palette.paper],
      ).createShader(rect),
  );
  // A big rounded floor band in landscape, where the rugs sit in a row.
  if (size.width <= size.height) return;
  final floor = RRect.fromRectAndCorners(
    Rect.fromLTRB(-20, size.height * 0.62, size.width + 20, size.height + 40),
    topLeft: const Radius.circular(60),
    topRight: const Radius.circular(60),
  );
  canvas.drawRRect(floor, Paint()..color = const Color(0xFFFFE9B8));
  canvas.drawRRect(
    floor,
    Paint()
      ..color = Palette.inkFor(Palette.lemon)
      ..style = PaintingStyle.stroke
      ..strokeWidth = Line.width,
  );
}

const _rugColors = [Palette.pink, Palette.mint, Palette.lilac];

/// An oval rug under an object; [i] picks its color.
void paintRug(Canvas canvas, Offset base, double size, int i) {
  final color = _rugColors[i % _rugColors.length];
  final rug = Rect.fromCenter(
    center: base + Offset(0, size * 0.02),
    width: size * 1.15,
    height: size * 0.3,
  );
  canvas.drawOval(rug, Paint()..color = Palette.light(color));
  canvas.drawOval(
    rug,
    Paint()
      ..color = Palette.inkFor(color)
      ..style = PaintingStyle.stroke
      ..strokeWidth = Line.width,
  );
}
