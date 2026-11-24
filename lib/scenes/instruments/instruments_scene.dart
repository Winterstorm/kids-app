import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../audio/audio_engine.dart';
import '../../input/input_normalizer.dart';
import '../../design/tokens.dart';
import '../common/fx.dart';

enum InstrumentKind { marimba, drum, guitar, flute, bell }

extension InstrumentKindX on InstrumentKind {
  int get noteCount => this == InstrumentKind.drum ? 5 : 8;

  String sound(int note) => 'inst_${name}_$note';

  /// Per-instrument loudness trim so all of them feel equally loud on a phone speaker.
  double get gain => this == InstrumentKind.drum ? 1.4 : 1.0;

  /// Relative size on screen; the guitar is the star.
  double get scale => this == InstrumentKind.guitar ? 1.25 : 1.0;
}

class _Pad {
  _Pad(this.kind, Random random) : notes = NotePicker(kind.noteCount, random);
  final InstrumentKind kind;
  final NotePicker notes;
  Offset center = Offset.zero;
  double size = 0;

  /// Spring-driven squash when hit.
  double bounce = 0;
  double bounceVel = 0;
  int hits = 0;

  /// Next string for strums (guitar only).
  int strumNote = 0;

  bool contains(Offset p, double slop) {
    final d = p - center;
    final rx = size * 0.5 + slop, ry = size * 0.62 + slop;
    return (d.dx * d.dx) / (rx * rx) + (d.dy * d.dy) / (ry * ry) <= 1;
  }
}

class _FingerOver {
  _FingerOver(this.pad, this.since, this.strumFrom);
  _Pad? pad;
  Duration since;
  Offset strumFrom;
}

/// Instrumentos sorpresa: five big illustrated instruments, each with its own timbre.
/// Every hit plays a random note from a major pentatonic (never the same twice in a row),
/// so anything sounds musical. Sliding over the guitar strums it.
class InstrumentsScene extends StatefulWidget {
  const InstrumentsScene({super.key, this.random});

  final Random? random;

  /// Minimum time before one finger can re-trigger while sliding between instruments.
  static const cooldown = Duration(milliseconds: 120);

  /// Finger travel over the guitar between two strummed strings.
  static const strumSpacing = 26.0;

  /// Touch margin around each instrument, in px.
  static const hitSlop = 18.0;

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
  final Map<int, _FingerOver> _over = {};
  final _particles = ParticleField(capacity: 120);
  double _time = 0;
  Size _layoutSize = Size.zero;

  /// Hits per instrument, in [InstrumentKind.values] order.
  @visibleForTesting
  List<int> get hitCounts => [for (final p in _pads) p.hits];

  @visibleForTesting
  Offset centerOf(InstrumentKind kind) => _pads[kind.index].center;

  @override
  void tick(double dt) {
    _time += dt;
    _particles.tick(dt);
    for (final p in _pads) {
      p.bounceVel += (-220 * p.bounce - 14 * p.bounceVel) * dt;
      p.bounce += p.bounceVel * dt;
    }
  }

  _Pad? _padAt(Offset pos) {
    // Smaller instruments win where hit areas overlap the big guitar.
    final sorted = [..._pads]..sort((a, b) => a.size.compareTo(b.size));
    for (final p in sorted) {
      if (p.contains(pos, InstrumentsScene.hitSlop)) return p;
    }
    return null;
  }

  void _strike(_Pad pad, {double volume = 0.6, Offset? at, int? note}) {
    final n = note ?? pad.notes.next();
    final pan = pad.center.dx / max(1, _layoutSize.width) * 1.2 - 0.6;
    _engine.hit(
      pad.kind.sound(n),
      volume: volume * pad.kind.gain * (0.85 + _random.nextDouble() * 0.15),
      pan: pan,
    );
    pad.hits++;
    pad.bounceVel += 9;
    final origin = at ?? pad.center;
    for (var i = 0; i < 4; i++) {
      final a = -pi / 2 + (_random.nextDouble() - 0.5) * 1.6;
      _particles.add(
        Particle(
          position: origin,
          velocity: Offset(cos(a), sin(a)) * (140 + _random.nextDouble() * 120),
          color: Color.lerp(
            Palette.accents[_random.nextInt(Palette.accents.length)],
            Palette.ink,
            0.25,
          )!,
          size: 26 + _random.nextDouble() * 12,
          life: 1.1,
          gravity: 120,
          shape: ParticleShape.note,
        ),
      );
    }
  }

  @override
  void onTouchDown(TouchPoint p) {
    if (p.isPalm) return;
    final pad = _padAt(p.position);
    _over[p.id] = _FingerOver(pad, p.startTime, p.position);
    if (pad != null) {
      HapticFeedback.lightImpact();
      _strike(pad, at: p.position);
    }
  }

  @override
  void onDragUpdate(TouchPoint p) {
    final f = _over[p.id];
    if (f == null) return;
    final now = p.startTime + p.duration;
    final pad = _padAt(p.position);
    if (pad != f.pad) {
      if (pad != null && now - f.since >= InstrumentsScene.cooldown) {
        _strike(pad, volume: 0.5, at: p.position);
        f.since = now;
      }
      f.pad = pad;
      f.strumFrom = p.position;
      return;
    }
    // Sliding over the guitar strums consecutive strings in the direction of travel.
    if (pad != null && pad.kind == InstrumentKind.guitar) {
      final travel = p.position - f.strumFrom;
      if (travel.distance >= InstrumentsScene.strumSpacing) {
        final up = travel.dy < 0;
        pad.strumNote = (pad.strumNote + (up ? 7 : 1)) % 8;
        _strike(pad, volume: 0.45, at: p.position, note: pad.strumNote);
        f.strumFrom = p.position;
      }
    }
  }

  @override
  void onPalm(PalmEvent palm) {
    HapticFeedback.mediumImpact();
    for (final id in palm.pointerIds) {
      _over.remove(id);
    }
    final touched = _pads
        .where(
          (p) => (p.center - palm.center).distance < palm.radius + p.size * 0.6,
        )
        .toList();
    for (final pad in touched.isEmpty ? _pads : touched) {
      _strike(pad, volume: 0.4);
    }
  }

  @override
  void onTouchUp(TouchPoint p) => _over.remove(p.id);

  /// Fractional positions per instrument, in [InstrumentKind.values] order.
  static const _portrait = [
    Offset(0.27, 0.18),
    Offset(0.73, 0.2),
    Offset(0.5, 0.5),
    Offset(0.27, 0.82),
    Offset(0.73, 0.8),
  ];
  static const _landscape = [
    Offset(0.13, 0.32),
    Offset(0.32, 0.72),
    Offset(0.5, 0.36),
    Offset(0.68, 0.72),
    Offset(0.87, 0.32),
  ];

  void _layout(Size size) {
    if (size == _layoutSize) return;
    _layoutSize = size;
    final landscape = size.width > size.height;
    final spots = landscape ? _landscape : _portrait;
    final base = landscape ? size.height * 0.34 : size.width * 0.4;
    for (final pad in _pads) {
      final f = spots[pad.kind.index];
      pad
        ..center = Offset(f.dx * size.width, f.dy * size.height)
        ..size = base * pad.kind.scale;
    }
  }

  void _paint(Canvas canvas, Size size) {
    _layout(size);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const RadialGradient(
          colors: [Palette.paper, Palette.paperShade],
          radius: 1.1,
        ).createShader(Offset.zero & size),
    );
    for (final pad in _pads) {
      // Soft floor shadow anchors each instrument.
      canvas.drawOval(
        Rect.fromCenter(
          center: pad.center + Offset(0, pad.size * 0.55),
          width: pad.size * 0.8,
          height: pad.size * 0.12,
        ),
        Paint()..color = FlatShadow.color,
      );
      final idle = sin(_time * 1.6 + pad.kind.index) * 0.02;
      final s = 1 + pad.bounce * 0.07 + idle;
      canvas.save();
      canvas.translate(pad.center.dx, pad.center.dy);
      canvas.scale(s, 2 - s);
      paintInstrument(
        canvas,
        pad.kind,
        pad.size,
        excite: pad.bounce.abs().clamp(0.0, 1.0),
        blink: ((_time + pad.kind.index * 0.9) % 4.2) < 0.12,
      );
      canvas.restore();
    }
    _particles.paint(canvas);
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

const _ink = Palette.ink;

/// Draws [kind] centered on the origin, fitting a box [size] px wide.
/// [excite] (0..1) makes its face look surprised right after a hit.
void paintInstrument(
  Canvas canvas,
  InstrumentKind kind,
  double size, {
  double excite = 0,
  bool blink = false,
}) {
  void face(Offset at, double width) => paintFace(
    canvas,
    at,
    width,
    mood: excite > 0.3 ? Mood.surprised : Mood.happy,
    blink: blink ? 1 : 0,
  );
  final ink = Paint()
    ..color = _ink
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.2
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  Paint fill(Color c) => Paint()..color = c;
  canvas.save();
  canvas.scale(size / 100);
  switch (kind) {
    case InstrumentKind.marimba:
      for (final y in [-14.0, 22.0]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(-48, y - 3, 48, y + 3),
            const Radius.circular(3),
          ),
          fill(const Color(0xFFD9A46E)),
        );
      }
      const bars = [
        Palette.coral,
        Palette.sun,
        Palette.lemon,
        Palette.leaf,
        Palette.sky,
        Palette.lilac,
      ];
      for (var i = 0; i < 6; i++) {
        final h = 62.0 - i * 6;
        final x = -40.0 + i * 16;
        final bar = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, 4), width: 13, height: h),
          const Radius.circular(5),
        );
        canvas.drawRRect(bar, fill(bars[i]));
        canvas.drawRRect(bar, ink);
        canvas.drawCircle(Offset(x, 4 - h / 2 + 6), 1.8, fill(_ink));
      }
      for (final (x, a) in [(18.0, 0.5), (34.0, 0.9)]) {
        canvas.save();
        canvas.translate(x, -30);
        canvas.rotate(a);
        canvas.drawLine(Offset.zero, const Offset(0, 30), ink);
        canvas.drawCircle(Offset.zero, 6, fill(Palette.pink));
        canvas.drawCircle(Offset.zero, 6, ink);
        canvas.restore();
      }
    case InstrumentKind.drum:
      final body = Path()
        ..moveTo(-42, -12)
        ..lineTo(-38, 32)
        ..quadraticBezierTo(0, 44, 38, 32)
        ..lineTo(42, -12)
        ..close();
      canvas.drawPath(body, fill(Palette.coral));
      final cords = Path()..moveTo(-40, -6);
      for (var i = 0; i < 5; i++) {
        cords.lineTo(-32.0 + i * 16, i.isEven ? 30 : -6);
      }
      canvas.drawPath(
        cords,
        Paint()
          ..color = _ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      canvas.drawPath(body, ink);
      final top = Rect.fromCenter(
        center: const Offset(0, -12),
        width: 84,
        height: 24,
      );
      canvas.drawOval(top, fill(const Color(0xFFFFFBF4)));
      canvas.drawOval(top, ink);
      face(const Offset(0, 14), 40);
      for (final (x, a) in [(-20.0, -0.6), (22.0, 0.6)]) {
        canvas.save();
        canvas.translate(x, -26);
        canvas.rotate(a);
        canvas.drawLine(Offset.zero, const Offset(0, -34), ink);
        canvas.drawCircle(const Offset(0, -34), 4.5, fill(Palette.sun));
        canvas.restore();
      }
    case InstrumentKind.guitar:
      canvas.rotate(-0.5);
      final body = Path.combine(
        PathOperation.union,
        Path()..addOval(
          Rect.fromCenter(center: const Offset(0, 22), width: 58, height: 52),
        ),
        Path()..addOval(
          Rect.fromCenter(center: const Offset(0, -6), width: 44, height: 40),
        ),
      );
      canvas.drawPath(body, fill(Palette.sun));
      canvas.drawPath(body, ink);
      canvas.drawCircle(const Offset(0, 0), 7, fill(_ink));
      const neck = Rect.fromLTRB(-5, -62, 5, -10);
      canvas.drawRect(neck, fill(const Color(0xFFB07A55)));
      canvas.drawRect(neck, ink);
      final head = RRect.fromRectAndRadius(
        const Rect.fromLTRB(-8, -78, 8, -60),
        const Radius.circular(4),
      );
      canvas.drawRRect(head, fill(const Color(0xFF8E5E40)));
      canvas.drawRRect(head, ink);
      canvas.drawRect(
        const Rect.fromLTRB(-10, 30, 10, 35),
        fill(const Color(0xFF8E5E40)),
      );
      final string = Paint()
        ..color = const Color(0xFFFFFDF8)
        ..strokeWidth = 1;
      for (final x in [-3.0, 0.0, 3.0]) {
        canvas.drawLine(Offset(x, -60), Offset(x, 32), string);
      }
      face(const Offset(0, 20), 30);
    case InstrumentKind.flute:
      canvas.rotate(-pi / 4);
      final body = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: 22, height: 100),
        const Radius.circular(10),
      );
      canvas.drawRRect(body, fill(Palette.sky));
      canvas.drawRRect(body, ink);
      final mouth = RRect.fromRectAndRadius(
        const Rect.fromLTRB(-9, -50, 9, -36),
        const Radius.circular(6),
      );
      canvas.drawRRect(mouth, fill(Palette.lilac));
      canvas.drawRRect(mouth, ink);
      for (var i = 0; i < 5; i++) {
        canvas.drawCircle(Offset(0, -20.0 + i * 12), 3.6, fill(_ink));
      }
    case InstrumentKind.bell:
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTRB(-6, -54, 6, -30),
          const Radius.circular(5),
        ),
        fill(const Color(0xFFB07A55)),
      );
      final bell = Path()
        ..moveTo(-40, 26)
        ..quadraticBezierTo(-30, 18, -28, -6)
        ..quadraticBezierTo(-24, -34, 0, -34)
        ..quadraticBezierTo(24, -34, 28, -6)
        ..quadraticBezierTo(30, 18, 40, 26)
        ..close();
      canvas.drawPath(bell, fill(Palette.lemon));
      canvas.drawPath(bell, ink);
      face(const Offset(0, 2), 36);
      canvas.drawLine(
        const Offset(-14, -20),
        const Offset(-18, 10),
        Paint()
          ..color = const Color(0xAAFFFFFF)
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(const Offset(0, 34), 7, fill(Palette.coral));
      canvas.drawCircle(const Offset(0, 34), 7, ink);
  }
  canvas.restore();
}
