import 'dart:math';

import 'package:flutter/painting.dart';

import '../../design/tokens.dart';

enum AnimalKind { dog, cat, duck, bird, cow }

extension AnimalKindX on AnimalKind {
  /// Base sound name; variants `<voice>_0..2` are picked when bundled.
  String get voice => 'voice_$name';
}

class _Look {
  const _Look(this.fur, this.furShade, this.shirt, this.shirtTrim);
  final Color fur, furShade, shirt, shirtTrim;
}

const _looks = {
  AnimalKind.dog: _Look(
    Color(0xFFE8C39A),
    Color(0xFFA9805F),
    Palette.coral,
    Color(0xFFFFFFFF),
  ),
  AnimalKind.cat: _Look(
    Color(0xFFB9C4E0),
    Color(0xFF8E9CC4),
    Palette.mint,
    Color(0xFF4FB08F),
  ),
  AnimalKind.duck: _Look(
    Color(0xFFFFFBEF),
    Color(0xFFE6DCC4),
    Palette.sky,
    Color(0xFFFFFFFF),
  ),
  AnimalKind.bird: _Look(
    Color(0xFF9BD3F2),
    Color(0xFF6FAFD6),
    Palette.lemon,
    Palette.sun,
  ),
  AnimalKind.cow: _Look(
    Color(0xFFFFFFFF),
    Color(0xFFDCD6E0),
    Palette.lilac,
    Color(0xFF9C86C8),
  ),
};

const _ink = Palette.ink;
const _blush = Color(0xFFF7A8B8);
const _beak = Palette.sun;

/// Something a villager carries in its near hand.
enum VillagerItem { none, balloon, iceCream, flower }

/// Pose for one frame of a villager.
class VillagerPose {
  const VillagerPose({
    this.walkPhase = 0,
    this.moving = false,
    this.wave = 0,
    this.talk = 0,
    this.facingRight = true,
    this.facingViewer = true,
    this.blink = false,
    this.breathe = 0,
    this.headTilt = 0,
    this.sitting = false,
    this.item = VillagerItem.none,
  });

  /// Radians; drives leg steps and body bob.
  final double walkPhase;

  /// Walking right now (adds lean, step squash and head follow-through).
  final bool moving;

  /// 0..1 amount of the greeting wave.
  final double wave;

  /// 0..1 mouth opening.
  final double talk;
  final bool facingRight;

  /// False shows the back (walking away from the camera).
  final bool facingViewer;
  final bool blink;

  /// -1..1 breathing cycle; the body swells a little.
  final double breathe;

  /// Head tilt in radians (curious looks, listening while chatting).
  final double headTilt;
  final bool sitting;
  final VillagerItem item;
}

/// Draws an original chibi animal villager (big round head, small clothed body) with its
/// feet at [feet], [height] px tall. By default ([pixel]) paints are aliased with a
/// one-art-pixel outline, so it stays crisp when the scene is rendered at low resolution
/// and scaled up as pixel art. With `pixel: false` it is drawn smooth, with the regular
/// ink line width, for scenes that show it large.
void paintVillager(
  Canvas canvas,
  AnimalKind kind,
  Offset feet,
  double height,
  VillagerPose pose, {
  double time = 0,
  bool pixel = true,
}) {
  final look = _looks[kind]!;
  final u = height / 100;
  Paint fill(Color c) => Paint()
    ..color = c
    ..isAntiAlias = !pixel;
  final line = Paint()
    ..color = _ink
    ..style = PaintingStyle.stroke
    ..strokeWidth =
        (pixel ? 1.1 : Line.width) /
        u // one art pixel, or the regular ink line
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = !pixel;

  canvas.save();
  canvas.translate(feet.dx, feet.dy);
  canvas.scale(u * (pose.facingRight ? 1 : -1), u);

  canvas.drawOval(
    Rect.fromCenter(center: Offset.zero, width: 44, height: 10),
    fill(FlatShadow.color),
  );

  // Squash & stretch: a little squash on each footfall, a slow swell when breathing.
  final footfall = pose.moving ? sin(pose.walkPhase * 2).abs() : 0.0;
  final sy = (1 - 0.06 * (1 - footfall)) * (1 + 0.025 * pose.breathe);
  if (pose.moving) canvas.rotate(0.09); // lean into the walk
  canvas.scale(2 - sy, sy);
  final bob = -footfall * 3;
  canvas.translate(0, bob + (pose.sitting ? 8 : 0));

  if (pose.sitting) {
    // Legs stretched forward over the seat.
    for (final y in [-9.0, -4.0]) {
      final leg = RRect.fromRectAndRadius(
        Rect.fromLTWH(-4, y - 3, 20, 9),
        const Radius.circular(4),
      );
      canvas.drawRRect(leg, fill(look.furShade));
      canvas.drawRRect(leg, line);
    }
  } else {
    // Legs: short stubs that step.
    final step = pose.moving ? sin(pose.walkPhase) * 4 : 0.0;
    for (final (x, dy) in [(-8.0, step), (8.0, -step)]) {
      final lift = min(0.0, dy);
      final leg = RRect.fromRectAndRadius(
        Rect.fromLTWH(x - 5, -14 + lift, 10, 14),
        const Radius.circular(4),
      );
      canvas.drawRRect(leg, fill(look.furShade));
      canvas.drawRRect(leg, line);
    }
  }

  // Body / shirt.
  final body = RRect.fromRectAndRadius(
    const Rect.fromLTRB(-17, -38, 17, -10),
    const Radius.circular(10),
  );
  canvas.drawRRect(body, fill(look.shirt));
  canvas.drawRect(const Rect.fromLTRB(-16, -21, 16, -17), fill(look.shirtTrim));
  canvas.drawRRect(body, line);

  // Arms: the far one swings, the near one waves when greeting and holds the item.
  void arm(double x, double angle, {bool holds = false}) {
    canvas.save();
    canvas.translate(x, -34);
    canvas.rotate(angle);
    final a = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-4, 0, 8, 16),
      const Radius.circular(4),
    );
    canvas.drawRRect(a, fill(look.shirt));
    canvas.drawRRect(a, line);
    canvas.drawCircle(const Offset(0, 16), 4, fill(look.fur));
    if (holds && pose.item != VillagerItem.none) {
      canvas.translate(0, 16);
      canvas.rotate(-angle); // the item stays upright whatever the arm does
      _item(canvas, pose.item, fill, line, time);
    }
    canvas.restore();
  }

  final swing = pose.moving ? sin(pose.walkPhase) * 0.3 : 0.0;
  arm(-16, 0.3 + swing);
  final raise = 2.6 * pose.wave;
  final waggle = sin(time * 12) * 0.4 * pose.wave;
  // Holding something keeps the near arm a bit forward.
  final hold = pose.item == VillagerItem.none ? 0.0 : -0.5;
  arm(16, -0.3 + hold * (1 - pose.wave) - raise - waggle, holds: true);

  canvas.save();
  // Follow-through: the big head lags the body a little when walking.
  final lag = pose.moving ? sin(pose.walkPhase * 2 + 0.7) * 1.5 : 0.0;
  canvas.translate(0, -64 + lag);
  canvas.rotate(pose.headTilt);
  _head(canvas, kind, look, pose, fill, line);
  canvas.restore();

  canvas.restore();
}

void _item(
  Canvas canvas,
  VillagerItem item,
  Paint Function(Color) fill,
  Paint line,
  double time,
) {
  switch (item) {
    case VillagerItem.none:
      return;
    case VillagerItem.balloon:
      final sway = sin(time * 1.3) * 4;
      // Long string: the balloon floats above the (big) head, never over a face.
      final top = Offset(10 + sway, -112);
      canvas.drawLine(Offset.zero, top, line);
      final balloon = Rect.fromCenter(
        center: top + const Offset(0, -13),
        width: 24,
        height: 28,
      );
      canvas.drawOval(balloon, fill(Palette.coral));
      canvas.drawOval(balloon, line);
      canvas.drawRect(
        Rect.fromLTWH(balloon.left + 6, balloon.top + 6, 4, 6),
        fill(const Color(0xFFFFFFFF)),
      );
    case VillagerItem.iceCream:
      final cone = Path()
        ..moveTo(-6, -4)
        ..lineTo(6, -4)
        ..lineTo(0, 10)
        ..close();
      canvas.drawPath(cone, fill(Palette.sun));
      canvas.drawPath(cone, line);
      canvas.drawCircle(const Offset(0, -9), 8, fill(Palette.pink));
      canvas.drawCircle(const Offset(0, -9), 8, line);
      canvas.drawRect(
        const Rect.fromLTWH(-3, -14, 3, 3),
        fill(const Color(0xFFFFFFFF)),
      );
    case VillagerItem.flower:
      canvas.drawLine(Offset.zero, const Offset(2, -22), line);
      for (var k = 0; k < 5; k++) {
        final a = k / 5 * 2 * pi + time * 0.5;
        canvas.drawCircle(
          const Offset(2, -26) + Offset(cos(a), sin(a)) * 6,
          4.5,
          fill(Palette.lemon),
        );
      }
      canvas.drawCircle(const Offset(2, -26), 4, fill(Palette.coral));
  }
}

void _head(
  Canvas canvas,
  AnimalKind kind,
  _Look look,
  VillagerPose pose,
  Paint Function(Color) fill,
  Paint line,
) {
  const r = 30.0;

  // Ears, horns and crests sit behind the head.
  switch (kind) {
    case AnimalKind.dog:
      for (final s in [-1.0, 1.0]) {
        final ear = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(s * 29, 4), width: 14, height: 30),
          const Radius.circular(7),
        );
        canvas.drawRRect(ear, fill(look.furShade));
        canvas.drawRRect(ear, line);
      }
    case AnimalKind.cat:
      for (final s in [-1.0, 1.0]) {
        final ear = Path()
          ..moveTo(s * 27, -10)
          ..lineTo(s * 23, -38)
          ..lineTo(s * 4, -26)
          ..close();
        canvas.drawPath(ear, fill(look.fur));
        canvas.drawPath(ear, line);
        final inner = Path()
          ..moveTo(s * 21, -16)
          ..lineTo(s * 20, -31)
          ..lineTo(s * 10, -24)
          ..close();
        canvas.drawPath(inner, fill(_blush));
      }
    case AnimalKind.cow:
      for (final s in [-1.0, 1.0]) {
        final horn = Path()
          ..moveTo(s * 12, -24)
          ..quadraticBezierTo(s * 22, -34, s * 18, -42)
          ..lineTo(s * 22, -26)
          ..close();
        canvas.drawPath(horn, fill(const Color(0xFFFFF1C9)));
        canvas.drawPath(horn, line);
        final ear = Rect.fromCenter(
          center: Offset(s * 35, -6),
          width: 18,
          height: 10,
        );
        canvas.drawOval(ear, fill(look.fur));
        canvas.drawOval(ear, line);
      }
    case AnimalKind.bird:
      final crest = Path()
        ..moveTo(-6, -27)
        ..quadraticBezierTo(0, -46, 12, -40)
        ..quadraticBezierTo(4, -36, 6, -27)
        ..close();
      canvas.drawPath(crest, fill(look.furShade));
      canvas.drawPath(crest, line);
    case AnimalKind.duck:
      final tuft = Path()
        ..moveTo(-2, -28)
        ..quadraticBezierTo(2, -40, 8, -36);
      canvas.drawPath(tuft, line);
  }

  // Head: slightly wide, like a rice ball.
  final head = Rect.fromCenter(
    center: Offset.zero,
    width: r * 2.15,
    height: r * 1.9,
  );
  canvas.drawOval(head, fill(look.fur));
  if (kind == AnimalKind.cow) {
    canvas.save();
    canvas.clipPath(Path()..addOval(head));
    canvas.drawCircle(
      const Offset(-18, -14),
      11,
      fill(const Color(0xFF8A6F63)),
    );
    canvas.drawCircle(const Offset(24, 10), 8, fill(const Color(0xFF8A6F63)));
    canvas.restore();
  }
  canvas.drawOval(head, line);

  if (!pose.facingViewer) {
    // Back of the head: a little hair swirl, no face.
    canvas.drawArc(
      Rect.fromCenter(center: const Offset(0, -6), width: 14, height: 10),
      0,
      pi * 1.5,
      false,
      line,
    );
    return;
  }

  // Face, turned a little toward the walking direction (+x after the mirror flip).
  const q = 4.0;
  for (final x in [-11.0, 13.0]) {
    if (pose.blink) {
      canvas.drawRect(Rect.fromLTWH(x + q - 4, -2, 8, 2.5), fill(_ink));
    } else {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x + q, -2), width: 6, height: 9),
        fill(_ink),
      );
      canvas.drawRect(
        Rect.fromLTWH(x + q - 1, -5, 2, 2),
        fill(const Color(0xFFFFFFFF)),
      );
    }
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(x + q + (x < 0 ? -5 : 5), 10),
        width: 9,
        height: 5,
      ),
      fill(_blush),
    );
  }

  final open = pose.talk;
  switch (kind) {
    case AnimalKind.duck:
    case AnimalKind.bird:
      final w = kind == AnimalKind.duck ? 20.0 : 11.0;
      final top = Rect.fromCenter(
        center: const Offset(q, 9),
        width: w,
        height: 7,
      );
      if (open > 0.05) {
        final low = Rect.fromCenter(
          center: Offset(q, 13 + open * 3),
          width: w * 0.8,
          height: 5,
        );
        canvas.drawOval(low, fill(const Color(0xFFF28C4B)));
        canvas.drawOval(low, line);
      }
      canvas.drawOval(top, fill(_beak));
      canvas.drawOval(top, line);
    case AnimalKind.cow:
      final muzzle = Rect.fromCenter(
        center: const Offset(q, 15),
        width: 30,
        height: 15 + open * 4,
      );
      canvas.drawOval(muzzle, fill(const Color(0xFFF7C3CC)));
      canvas.drawOval(muzzle, line);
      for (final x in [-6.0, 6.0]) {
        canvas.drawRect(Rect.fromLTWH(x + q - 1.5, 13, 3, 3), fill(_ink));
      }
    case AnimalKind.dog:
    case AnimalKind.cat:
      final dog = kind == AnimalKind.dog;
      canvas.drawOval(
        Rect.fromCenter(
          center: const Offset(q, 7),
          width: dog ? 9 : 5,
          height: dog ? 6 : 4,
        ),
        fill(dog ? _ink : const Color(0xFFE98A97)),
      );
      if (!dog) {
        for (final s in [-1.0, 1.0]) {
          canvas.drawLine(Offset(q + s * 10, 10), Offset(q + s * 24, 8), line);
        }
      }
      if (open > 0.05) {
        canvas.drawOval(
          Rect.fromCenter(
            center: const Offset(q, 15),
            width: 9,
            height: 4 + 7 * open,
          ),
          fill(const Color(0xFFE98A97)),
        );
      } else {
        canvas.drawLine(const Offset(q - 3, 13), const Offset(q + 3, 13), line);
      }
  }
}
