import 'dart:math';

import 'package:flutter/material.dart';

import '../skins/meadow/meadow_sprites.dart';
import 'common/fx.dart';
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
      case 'mesh':
        _mesh(canvas, size);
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
        ..color = Colors.white.withValues(alpha: 1 - ring),
    );
  }

  void _bubbles(Canvas canvas, Size size) {
    for (var k = 0; k < 6; k++) {
      final speed = 0.18 + (k % 3) * 0.06;
      final y = size.height * (1.15 - ((_t * speed + k / 6) % 1) * 1.3);
      final x = size.width * (0.15 + (k * 0.37) % 0.7) + sin(_t * 1.5 + k) * 6;
      final r = size.shortestSide * (0.07 + (k % 3) * 0.035);
      final rect = Rect.fromCircle(center: Offset(x, y), radius: r);
      canvas.drawOval(
        rect,
        Paint()..color = pastel[k % pastel.length].withValues(alpha: 0.45),
      );
      canvas.drawOval(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white,
      );
      canvas.drawCircle(
        Offset(x - r * 0.35, y - r * 0.35),
        r * 0.18,
        Paint()..color = Colors.white,
      );
    }
  }

  /// A grid that bulges where an invisible finger pulls it.
  void _mesh(Canvas canvas, Size size) {
    const n = 7;
    final pull =
        Offset(sin(_t * 1.2), cos(_t * 0.9)) * size.shortestSide * 0.12;
    final focus = size.center(Offset.zero);
    Offset node(int i, int j) {
      final rest = Offset(
        size.width * (0.1 + 0.8 * i / (n - 1)),
        size.height * (0.1 + 0.8 * j / (n - 1)),
      );
      final d = (rest - focus).distance / size.shortestSide;
      return rest + pull * exp(-d * d * 8);
    }

    final line = Paint()
      ..color = const Color(0xFF8E9CC4)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < n; i++) {
      final h = Path()..moveTo(node(0, i).dx, node(0, i).dy);
      final v = Path()..moveTo(node(i, 0).dx, node(i, 0).dy);
      for (var k = 1; k < n; k++) {
        h.lineTo(node(k, i).dx, node(k, i).dy);
        v.lineTo(node(i, k).dx, node(i, k).dy);
      }
      canvas.drawPath(h, line);
      canvas.drawPath(v, line);
    }
    canvas.drawCircle(
      focus + pull,
      12,
      Paint()..color = const Color(0xCCFFADAD),
    );
  }

  /// A glowing finger gliding along a rainbow wave.
  void _synth(Canvas canvas, Size size) {
    final path = Path();
    for (var x = 0.0; x <= size.width; x += 4) {
      final y =
          size.height * 0.5 +
          sin(x / size.width * 2 * pi * 1.5 + _t * 2) * size.height * 0.18;
      x == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round
        ..shader = const LinearGradient(
          colors: [
            Color(0xFFA0C4FF),
            Color(0xFFBDB2FF),
            Color(0xFFFFC6FF),
            Color(0xFFFFADAD),
          ],
        ).createShader(Offset.zero & size),
    );
    final fx = size.width * (0.5 + 0.38 * sin(_t * 0.8));
    final fy =
        size.height * 0.5 +
        sin(fx / size.width * 2 * pi * 1.5 + _t * 2) * size.height * 0.18;
    canvas.drawCircle(
      Offset(fx, fy),
      26,
      Paint()
        ..shader = RadialGradient(
          colors: [Colors.white, Colors.white.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: Offset(fx, fy), radius: 26)),
    );
    canvas.drawCircle(Offset(fx, fy), 9, Paint()..color = Colors.white);
  }

  void _instruments(Canvas canvas, Size size) {
    final s = size.shortestSide;
    for (final (kind, dx, scale, phase) in [
      (InstrumentKind.guitar, -0.18, 0.62, 0.0),
      (InstrumentKind.drum, 0.22, 0.42, 0.6),
    ]) {
      canvas.save();
      canvas.translate(size.width / 2 + dx * size.width, size.height * 0.48);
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
                ? const Color(0xFFCDEBC0)
                : const Color(0xFFBFE3B0),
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
      decoration: const BoxDecoration(
        color: Color(0xF2FFFFFF),
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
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
    const ink = Color(0xFF6B6470);
    final stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeJoin = StrokeJoin.round;
    final wall = RRect.fromRectAndRadius(
      const Rect.fromLTRB(30, 46, 70, 76),
      const Radius.circular(4),
    );
    canvas.drawRRect(wall, Paint()..color = const Color(0xFFFFF1D6));
    canvas.drawRRect(wall, stroke);
    final roof = Path()
      ..moveTo(22, 50)
      ..lineTo(50, 24)
      ..lineTo(78, 50)
      ..close();
    canvas.drawPath(roof, Paint()..color = const Color(0xFFFF8FA3));
    canvas.drawPath(roof, stroke);
    final door = RRect.fromRectAndCorners(
      const Rect.fromLTRB(44, 58, 56, 76),
      topLeft: const Radius.circular(6),
      topRight: const Radius.circular(6),
    );
    canvas.drawRRect(door, Paint()..color = const Color(0xFFB07A55));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HousePainter oldDelegate) => false;
}
