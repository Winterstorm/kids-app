import 'dart:math';

import 'package:flutter/painting.dart';

enum AnimalKind { duck, cat, dog, bird, cow }

extension AnimalKindX on AnimalKind {
  /// Sound asset (see tool/scene_sounds.dart).
  String get voice => 'voice_$name';

  Color get fur => switch (this) {
    AnimalKind.duck => const Color(0xFFFFF4C9),
    AnimalKind.cat => const Color(0xFFFFC38F),
    AnimalKind.dog => const Color(0xFFD9B08C),
    AnimalKind.bird => const Color(0xFFA9CFEA),
    AnimalKind.cow => const Color(0xFFFFFFFF),
  };

  Color get shirt => switch (this) {
    AnimalKind.duck => const Color(0xFFA0C4FF),
    AnimalKind.cat => const Color(0xFFCAFFBF),
    AnimalKind.dog => const Color(0xFFFFADAD),
    AnimalKind.bird => const Color(0xFFFFD6A5),
    AnimalKind.cow => const Color(0xFFBDB2FF),
  };
}

const _ink = Color(0xFF5E5868);
const _blush = Color(0x66F7A8B0);
const _beak = Color(0xFFFFB37A);

/// Pose for one frame of a character.
class AnimalPose {
  const AnimalPose({
    this.walkPhase = 0,
    this.wave = 0,
    this.talk = 0,
    this.facing = 1,
    this.lookAtViewer = 0,
  });

  /// Radians; drives leg swing and body bob.
  final double walkPhase;

  /// 0..1 amount of the greeting wave (raised arm swinging).
  final double wave;

  /// 0..1 mouth opening.
  final double talk;

  /// 1 = facing right, -1 = facing left.
  final double facing;

  /// 0..1 blend from profile-ish eyes to looking straight at the child.
  final double lookAtViewer;
}

/// Draws a humanized animal standing with its feet at [feet], [height] px tall.
/// With [headOnly] it draws just the head (for peeking out of bushes).
void paintAnimal(
  Canvas canvas,
  AnimalKind kind,
  Offset feet,
  double height,
  AnimalPose pose, {
  bool headOnly = false,
  double time = 0,
}) {
  final u = height / 100; // the character lives in a 100-unit tall box
  final fill = Paint()..color = kind.fur;
  final line = Paint()
    ..color = _ink
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.4 * u
    ..strokeCap = StrokeCap.round;

  canvas.save();
  canvas.translate(feet.dx, feet.dy);
  canvas.scale(u);

  final bob = headOnly ? 0.0 : -sin(pose.walkPhase * 2).abs() * 3;
  canvas.translate(0, bob);

  if (!headOnly) {
    // Legs.
    final swing = sin(pose.walkPhase) * 16;
    for (final s in [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(s * 9, -26);
      canvas.rotate(s * swing * pi / 180);
      final leg = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-5, 0, 10, 26),
        const Radius.circular(5),
      );
      canvas.drawRRect(leg, fill);
      canvas.drawRRect(leg, line);
      canvas.restore();
    }

    // Arms: the back one swings with the walk, the front one waves.
    void arm(double side, double angle) {
      canvas.save();
      canvas.translate(side * 20, -60);
      canvas.rotate(angle);
      final a = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-5, 0, 10, 26),
        const Radius.circular(5),
      );
      canvas.drawRRect(a, fill);
      canvas.drawRRect(a, line);
      canvas.restore();
    }

    final waveSide = pose.facing;
    // Positive rotation swings a hanging arm toward -x, so outward is -side.
    arm(-waveSide, waveSide * (0.2 + sin(pose.walkPhase) * 0.25));
    final raise = pi * 0.85 * pose.wave;
    final waggle = sin(time * 14) * 0.35 * pose.wave;
    arm(waveSide, -waveSide * (0.2 + raise + waggle));

    // Body with shirt.
    final body = Rect.fromCenter(
      center: const Offset(0, -45),
      width: 44,
      height: 42,
    );
    canvas.drawOval(body, Paint()..color = kind.shirt);
    canvas.drawOval(body, line);
  }

  // Head.
  canvas.save();
  canvas.translate(0, headOnly ? -30 : -80);
  _head(canvas, kind, pose, fill, line);
  canvas.restore();

  canvas.restore();
}

void _head(
  Canvas canvas,
  AnimalKind kind,
  AnimalPose pose,
  Paint fill,
  Paint line,
) {
  const r = 26.0;
  final look = pose.lookAtViewer;
  final eyeShift = pose.facing * 6 * (1 - look);

  // Ears / crest behind the head.
  switch (kind) {
    case AnimalKind.cat:
      for (final s in [-1.0, 1.0]) {
        final ear = Path()
          ..moveTo(s * 22, -10)
          ..lineTo(s * 18, -34)
          ..lineTo(s * 4, -22)
          ..close();
        canvas.drawPath(ear, fill);
        canvas.drawPath(ear, line);
      }
    case AnimalKind.dog:
      for (final s in [-1.0, 1.0]) {
        final ear = Rect.fromCenter(
          center: Offset(s * 24, -2),
          width: 14,
          height: 32,
        );
        canvas.drawOval(ear, Paint()..color = const Color(0xFFA9805F));
        canvas.drawOval(ear, line);
      }
    case AnimalKind.cow:
      for (final s in [-1.0, 1.0]) {
        canvas.drawLine(Offset(s * 12, -22), Offset(s * 20, -34), line);
        final ear = Rect.fromCenter(
          center: Offset(s * 28, -10),
          width: 16,
          height: 9,
        );
        canvas.drawOval(ear, fill);
        canvas.drawOval(ear, line);
      }
    case AnimalKind.bird:
      final crest = Path()
        ..moveTo(-4, -24)
        ..quadraticBezierTo(2, -40, 10, -34)
        ..quadraticBezierTo(4, -30, 4, -24);
      canvas.drawPath(crest, fill);
      canvas.drawPath(crest, line);
    case AnimalKind.duck:
      break;
  }

  canvas.drawCircle(Offset.zero, r, fill);
  if (kind == AnimalKind.cow) {
    canvas.drawCircle(
      const Offset(-12, -10),
      7,
      Paint()..color = const Color(0xFF8A7F8E),
    );
  }
  canvas.drawCircle(Offset.zero, r, line);

  // Eyes and blush.
  final eye = Paint()..color = _ink;
  for (final s in [-1.0, 1.0]) {
    canvas.drawCircle(Offset(s * 9 + eyeShift, -4), 3.2, eye);
    canvas.drawCircle(
      Offset(s * 9 + eyeShift + 1, -5),
      1,
      Paint()..color = const Color(0xFFFFFFFF),
    );
    canvas.drawCircle(
      Offset(s * 15 + eyeShift, 6),
      4.5,
      Paint()..color = _blush,
    );
  }

  // Snout / beak and mouth.
  final mouthY = 10.0;
  final open = pose.talk;
  switch (kind) {
    case AnimalKind.duck:
    case AnimalKind.bird:
      final beak = Rect.fromCenter(
        center: Offset(eyeShift, mouthY),
        width: kind == AnimalKind.duck ? 18 : 11,
        height: 7 + open * 8,
      );
      canvas.drawOval(beak, Paint()..color = _beak);
      canvas.drawOval(beak, line);
    case AnimalKind.cow:
      final snout = Rect.fromCenter(
        center: Offset(eyeShift, 12),
        width: 26,
        height: 14 + open * 4,
      );
      canvas.drawOval(snout, Paint()..color = const Color(0xFFF7C3CC));
      canvas.drawOval(snout, line);
    case AnimalKind.cat:
    case AnimalKind.dog:
      canvas.drawCircle(Offset(eyeShift, 5), 3, eye);
      if (kind == AnimalKind.cat) {
        for (final s in [-1.0, 1.0]) {
          canvas.drawLine(
            Offset(s * 8 + eyeShift, 7),
            Offset(s * 22 + eyeShift, 4),
            line..strokeWidth = 1.2,
          );
        }
        line.strokeWidth = 2.4;
      }
      if (open > 0.05) {
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(eyeShift, 13),
            width: 8,
            height: 8 * open,
          ),
          Paint()..color = const Color(0xFFE98A97),
        );
      } else {
        canvas.drawArc(
          Rect.fromCenter(center: Offset(eyeShift, 9), width: 10, height: 8),
          0.2,
          pi - 0.4,
          false,
          line,
        );
      }
  }
}
