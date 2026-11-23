import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../audio/audio_engine.dart';
import '../../input/input_normalizer.dart';
import '../common/fx.dart';

enum InstrumentKind { marimba, flute, bell, drum }

extension on InstrumentKind {
  Color get color => switch (this) {
    InstrumentKind.marimba => const Color(0xFFFFD6A5),
    InstrumentKind.flute => const Color(0xFF9BF6FF),
    InstrumentKind.bell => const Color(0xFFFDFFB6),
    InstrumentKind.drum => const Color(0xFFFFADAD),
  };

  int get noteCount => this == InstrumentKind.drum ? 5 : 8;

  String sound(int note) => 'inst_${name}_$note';
}

class _Pad {
  _Pad(this.kind, Random random) : notes = NotePicker(kind.noteCount, random);
  final InstrumentKind kind;
  final NotePicker notes;
  Rect rect = Rect.zero;

  /// Spring-driven "squash" when hit.
  double bounce = 0;
  double bounceVel = 0;
  int hits = 0;
}

/// Instrumentos sorpresa: four big instruments, each with its own timbre. Every hit plays
/// a random note from a major pentatonic (never the same one twice in a row), so any
/// sequence of hits sounds musical.
class InstrumentsScene extends StatefulWidget {
  const InstrumentsScene({super.key, this.random});

  final Random? random;

  /// Minimum time before one finger can re-trigger while sliding across pads.
  static const cooldown = Duration(milliseconds: 120);

  @override
  State<InstrumentsScene> createState() => InstrumentsSceneState();
}

class InstrumentsSceneState extends State<InstrumentsScene>
    with TickerProviderStateMixin, SceneTicker, SceneInput {
  late final Random _random = widget.random ?? Random();
  final _engine = AudioEngine.instance;
  late final List<_Pad> _pads = [
    for (final k in InstrumentKind.values) _Pad(k, _random),
  ];

  /// Pad each finger is currently over, and when it last triggered.
  final Map<int, (_Pad?, Duration)> _over = {};
  final _particles = ParticleField(capacity: 120);

  @visibleForTesting
  List<int> get hitCounts => [for (final p in _pads) p.hits];

  @override
  void tick(double dt) {
    _particles.tick(dt);
    for (final p in _pads) {
      // Damped spring back to rest.
      p.bounceVel += (-220 * p.bounce - 14 * p.bounceVel) * dt;
      p.bounce += p.bounceVel * dt;
    }
  }

  _Pad? _padAt(Offset pos) {
    for (final p in _pads) {
      if (p.rect.contains(pos)) return p;
    }
    return null;
  }

  void _strike(_Pad pad, {double volume = 0.6, Offset? at}) {
    final note = pad.notes.next();
    final pan = pad.rect.center.dx / max(1, _layoutSize.width) * 1.2 - 0.6;
    // Micro-variation of dynamics keeps repeated hits lively.
    _engine.hit(
      pad.kind.sound(note),
      volume: volume * (0.85 + _random.nextDouble() * 0.15),
      pan: pan,
    );
    pad.hits++;
    pad.bounceVel += 9;
    final origin = at ?? pad.rect.center;
    for (var i = 0; i < 5; i++) {
      final a = -pi / 2 + (_random.nextDouble() - 0.5) * 1.6;
      _particles.add(
        Particle(
          position: origin,
          velocity: Offset(cos(a), sin(a)) * (140 + _random.nextDouble() * 120),
          color: Color.lerp(pad.kind.color, Colors.white, 0.2)!,
          size: 18 + _random.nextDouble() * 12,
          life: 1.1,
          gravity: 120,
        ),
      );
    }
  }

  @override
  void onTouchDown(TouchPoint p) {
    if (p.isPalm) return;
    final pad = _padAt(p.position);
    _over[p.id] = (pad, p.startTime);
    if (pad != null) {
      HapticFeedback.lightImpact();
      _strike(pad, at: p.position);
    }
  }

  @override
  void onDragUpdate(TouchPoint p) {
    final prev = _over[p.id];
    if (prev == null) return;
    final pad = _padAt(p.position);
    if (pad == prev.$1) return;
    final now = p.startTime + p.duration;
    if (pad != null && now - prev.$2 >= InstrumentsScene.cooldown) {
      _strike(pad, volume: 0.5, at: p.position);
      _over[p.id] = (pad, now);
    } else {
      _over[p.id] = (pad, prev.$2);
    }
  }

  @override
  void onPalm(PalmEvent palm) {
    HapticFeedback.mediumImpact();
    for (final id in palm.pointerIds) {
      _over.remove(id);
    }
    // Every pad the palm covers plays at once: a soft chord.
    final area = Rect.fromCircle(center: palm.center, radius: palm.radius);
    final touched = _pads.where((p) => p.rect.overlaps(area)).toList();
    for (final pad in touched.isEmpty ? _pads : touched) {
      _strike(pad, volume: 0.4);
    }
  }

  @override
  void onTouchUp(TouchPoint p) => _over.remove(p.id);

  Size _layoutSize = Size.zero;

  void _layout(Size size) {
    if (size == _layoutSize) return;
    _layoutSize = size;
    final landscape = size.width > size.height;
    final cols = landscape ? 4 : 2;
    final rows = (_pads.length / cols).ceil();
    const gap = 20.0;
    final cw = (size.width - gap * (cols + 1)) / cols;
    final ch = (size.height - gap * (rows + 1)) / rows;
    for (var i = 0; i < _pads.length; i++) {
      final c = i % cols, r = i ~/ cols;
      _pads[i].rect = Rect.fromLTWH(
        gap + c * (cw + gap),
        gap + r * (ch + gap),
        cw,
        ch,
      );
    }
  }

  void _paint(Canvas canvas, Size size) {
    _layout(size);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFFFF8F0),
    );
    for (final pad in _pads) {
      final s = 1 + pad.bounce * 0.06;
      final r = pad.rect;
      canvas.save();
      canvas.translate(r.center.dx, r.center.dy);
      canvas.scale(s, 2 - s);
      final local = Rect.fromCenter(
        center: Offset.zero,
        width: r.width,
        height: r.height,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          local.shift(const Offset(0, 8)),
          const Radius.circular(36),
        ),
        Paint()..color = Color.lerp(pad.kind.color, Colors.black, 0.12)!,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(local, const Radius.circular(36)),
        Paint()..color = pad.kind.color,
      );
      _icon(canvas, pad.kind, min(local.width, local.height) * 0.55);
      canvas.restore();
    }
    _particles.paint(canvas);
  }

  void _icon(Canvas canvas, InstrumentKind kind, double size) {
    final u = size / 100;
    final ink = Paint()
      ..color = const Color(0xFF6B6470)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4 * u
      ..strokeCap = StrokeCap.round;
    canvas.save();
    canvas.scale(u);
    switch (kind) {
      case InstrumentKind.marimba:
        for (var i = 0; i < 5; i++) {
          final h = 80.0 - i * 10;
          final bar = RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(-40.0 + i * 20, 0),
              width: 14,
              height: h,
            ),
            const Radius.circular(6),
          );
          canvas.drawRRect(
            bar,
            Paint()..color = pastel[(i + 1) % pastel.length],
          );
          canvas.drawRRect(bar, ink);
        }
      case InstrumentKind.flute:
        canvas.rotate(-pi / 5);
        final body = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 110, height: 18),
          const Radius.circular(9),
        );
        canvas.drawRRect(body, Paint()..color = const Color(0xFFFFFFFF));
        canvas.drawRRect(body, ink);
        for (var i = 0; i < 4; i++) {
          canvas.drawCircle(
            Offset(-15.0 + i * 15, 0),
            3.5,
            Paint()..color = const Color(0xFF6B6470),
          );
        }
        // Little notes floating out of the end.
        canvas.drawCircle(
          const Offset(66, -16),
          5,
          Paint()..color = const Color(0xFF6B6470),
        );
      case InstrumentKind.bell:
        final bell = Path()
          ..moveTo(-40, 30)
          ..quadraticBezierTo(-30, 20, -28, -10)
          ..quadraticBezierTo(-24, -42, 0, -42)
          ..quadraticBezierTo(24, -42, 28, -10)
          ..quadraticBezierTo(30, 20, 40, 30)
          ..close();
        canvas.drawPath(bell, Paint()..color = const Color(0xFFFFE49A));
        canvas.drawPath(bell, ink);
        canvas.drawCircle(
          const Offset(0, 38),
          8,
          Paint()..color = const Color(0xFFFFC09A),
        );
        canvas.drawCircle(const Offset(0, 38), 8, ink);
      case InstrumentKind.drum:
        final body = Rect.fromLTRB(-45, -20, 45, 35);
        canvas.drawRect(body, Paint()..color = const Color(0xFFFFC6FF));
        canvas.drawLine(body.topLeft, body.bottomLeft, ink);
        canvas.drawLine(body.topRight, body.bottomRight, ink);
        final bottom = Rect.fromCenter(
          center: const Offset(0, 35),
          width: 90,
          height: 24,
        );
        canvas.drawArc(bottom, 0, pi, false, ink);
        final top = Rect.fromCenter(
          center: const Offset(0, -20),
          width: 90,
          height: 24,
        );
        canvas.drawOval(top, Paint()..color = const Color(0xFFFFFDF8));
        canvas.drawOval(top, ink);
    }
    canvas.restore();
  }

  @override
  Widget build(BuildContext context) {
    return InputNormalizer(
      handler: this,
      holdAsTap: null,
      child: CustomPaint(
        painter: CallbackPainter(_paint, repaint: frame),
        size: Size.infinite,
      ),
    );
  }
}
