import 'dart:math';

import 'package:flutter/painting.dart';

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
    Color(0xFFFF9AA2),
    Color(0xFFFFFFFF),
  ),
  AnimalKind.cat: _Look(
    Color(0xFFB9C4E0),
    Color(0xFF8E9CC4),
    Color(0xFFB5EAD7),
    Color(0xFF6FB59A),
  ),
  AnimalKind.duck: _Look(
    Color(0xFFFFFBEF),
    Color(0xFFE6DCC4),
    Color(0xFF8FB8F0),
    Color(0xFFFFFFFF),
  ),
  AnimalKind.bird: _Look(
    Color(0xFF9BD3F2),
    Color(0xFF6FAFD6),
    Color(0xFFFFE08A),
    Color(0xFFF2B94F),
  ),
  AnimalKind.cow: _Look(
    Color(0xFFFFFFFF),
    Color(0xFFDCD6E0),
    Color(0xFFC7B6E3),
    Color(0xFF9C86C8),
  ),
};

const _ink = Color(0xFF4A4458);
const _blush = Color(0xFFF7A8B8);
const _beak = Color(0xFFFFB067);

/// Pose for one frame of a villager.
class VillagerPose {
  const VillagerPose({
    this.walkPhase = 0,
    this.wave = 0,
    this.talk = 0,
    this.facingRight = true,
    this.facingViewer = true,
  });

  /// Radians; drives leg steps and body bob.
  final double walkPhase;

  /// 0..1 amount of the greeting wave.
  final double wave;

  /// 0..1 mouth opening.
  final double talk;
  final bool facingRight;

  /// False shows the back (walking away from the camera).
  final bool facingViewer;
}

/// Draws an original chibi animal villager (big round head, small clothed body) with its
/// feet at [feet], [height] px tall. Paints are aliased so it stays crisp when the scene
/// is rendered at low resolution and scaled up as pixel art.
void paintVillager(
  Canvas canvas,
  AnimalKind kind,
  Offset feet,
  double height,
  VillagerPose pose, {
  double time = 0,
}) {
  final look = _looks[kind]!;
  final u = height / 100;
  Paint fill(Color c) => Paint()
    ..color = c
    ..isAntiAlias = false;
  final line = Paint()
    ..color = _ink
    ..style = PaintingStyle.stroke
    ..strokeWidth =
        1.1 /
        u // about one art pixel
    ..isAntiAlias = false;

  canvas.save();
  canvas.translate(feet.dx, feet.dy);
  canvas.scale(u * (pose.facingRight ? 1 : -1), u);

  canvas.drawOval(
    Rect.fromCenter(center: Offset.zero, width: 44, height: 10),
    fill(const Color(0x33000000)),
  );
  final bob = -(sin(pose.walkPhase * 2).abs()) * 3;
  canvas.translate(0, bob);

  // Legs: short stubs that step.
  final step = sin(pose.walkPhase) * 4;
  for (final (x, dy) in [(-8.0, step), (8.0, -step)]) {
    final lift = min(0.0, dy);
    final leg = RRect.fromRectAndRadius(
      Rect.fromLTWH(x - 5, -14 + lift, 10, 14),
      const Radius.circular(4),
    );
    canvas.drawRRect(leg, fill(look.furShade));
    canvas.drawRRect(leg, line);
  }

  // Body / shirt.
  final body = RRect.fromRectAndRadius(
    const Rect.fromLTRB(-17, -38, 17, -10),
    const Radius.circular(10),
  );
  canvas.drawRRect(body, fill(look.shirt));
  canvas.drawRect(const Rect.fromLTRB(-16, -21, 16, -17), fill(look.shirtTrim));
  canvas.drawRRect(body, line);

  // Arms: the far one swings, the near one waves when greeting.
  void arm(double x, double angle) {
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
    canvas.restore();
  }

  arm(-16, 0.3 + sin(pose.walkPhase) * 0.3);
  final raise = 2.6 * pose.wave;
  final waggle = sin(time * 12) * 0.4 * pose.wave;
  arm(16, -0.3 - raise - waggle);

  canvas.save();
  canvas.translate(0, -64);
  _head(canvas, kind, look, pose, fill, line);
  canvas.restore();

  canvas.restore();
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
    canvas.drawOval(
      Rect.fromCenter(center: Offset(x + q, -2), width: 6, height: 9),
      fill(_ink),
    );
    canvas.drawRect(
      Rect.fromLTWH(x + q - 1, -5, 2, 2),
      fill(const Color(0xFFFFFFFF)),
    );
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
