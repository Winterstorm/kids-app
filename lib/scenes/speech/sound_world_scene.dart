import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../audio/audio_engine.dart';
import '../../design/tokens.dart';
import '../../input/input_normalizer.dart';
import '../common/fx.dart';
import '../common/things.dart';
import '../common/timeline.dart';

/// A sound and the objects that start with it. Sounds follow the order children acquire
/// them (p, b, m first; then t, d, n; then k, g); only P exists for now.
class SoundWorld {
  const SoundWorld(this.sound, this.things, this.syllableOf);

  /// The sound itself, for logs and tests ('p').
  final String sound;
  final List<Thing> things;

  /// First syllable line of each object ('syl_pa' for pato).
  final String Function(Thing thing) syllableOf;

  /// The syllable the buddy repeats when touched.
  String get buddySyllable => syllableOf(things.first);

  static final p = SoundWorld(
    'p',
    const [Thing.pato, Thing.pelota, Thing.pan, Thing.pera, Thing.pez],
    (t) => switch (t) {
      Thing.pato || Thing.pan => 'syl_pa',
      _ => 'syl_pe',
    },
  );
}

/// How the buddy's face looks this frame.
class BuddyPose {
  const BuddyPose({
    this.puff = 0,
    this.open = 0,
    this.talk = 0,
    this.look = Offset.zero,
    this.blink = false,
    this.bounce = 0,
  });

  /// 0..1 cheeks filled with air, lips pressed (building up a "p").
  final double puff;

  /// 0..1 mouth popped open after the "p".
  final double open;

  /// 0..1 mouth moving while a word is said.
  final double talk;
  final Offset look;
  final bool blink;

  /// Squash-and-stretch spring value.
  final double bounce;
}

/// The sound buddy: a round lilac friend whose face shows how the sound is made. For P,
/// the lips press, the cheeks fill with air, and the lips pop open with a puff.
void paintSoundBuddy(Canvas c, Offset center, double radius, BuddyPose pose) {
  const body = Palette.lilac;
  final sx = 1 + pose.puff * 0.07 + pose.bounce * 0.06;
  final sy = 1 - pose.puff * 0.03 - pose.bounce * 0.06;
  final shape = placed(crayonCircles[1], center, radius, sx: sx, sy: sy);
  c.drawPath(shape.shift(FlatShadow.offset), Paint()..color = FlatShadow.color);
  c.drawPath(shape, Paint()..color = Palette.light(body));
  // Flat darker lower half for volume.
  c.save();
  c.clipPath(shape);
  c.drawOval(
    Rect.fromCenter(
      center: center + Offset(radius * 0.25, radius * 0.75),
      width: radius * 2.4,
      height: radius * 1.3,
    ),
    Paint()..color = Color.lerp(Palette.light(body), body, 0.5)!,
  );
  c.restore();
  c.drawOval(
    Rect.fromCenter(
      center: center + Offset(-radius * 0.45, -radius * 0.5),
      width: radius * 0.34,
      height: radius * 0.2,
    ),
    Paint()..color = const Color(0xCCFFFFFF),
  );
  c.drawPath(
    shape,
    Paint()
      ..color = Palette.inkFor(body)
      ..style = PaintingStyle.stroke
      ..strokeWidth = Line.width,
  );

  final ink = Paint()..color = Palette.ink;
  final look = pose.look * radius * 0.06;
  // Eyes (closed lines while blinking or straining to hold the air).
  for (final s in [-1.0, 1.0]) {
    final eye = center + Offset(s * radius * 0.32, -radius * 0.18) + look;
    if (pose.blink || pose.puff > 0.7) {
      c.drawLine(
        eye - Offset(radius * 0.08, 0),
        eye + Offset(radius * 0.08, 0),
        Paint()
          ..color = Palette.ink
          ..strokeWidth = max(2, radius * 0.045)
          ..strokeCap = StrokeCap.round,
      );
    } else {
      c.drawCircle(eye, radius * 0.085, ink);
      c.drawCircle(
        eye - Offset(radius * 0.03, radius * 0.03),
        radius * 0.03,
        Paint()..color = Colors.white,
      );
    }
    // Cheeks grow round and pink as they fill with air.
    final cheek =
        center + Offset(s * radius * (0.52 + pose.puff * 0.06), radius * 0.16);
    c.drawOval(
      Rect.fromCenter(
        center: cheek,
        width: radius * (0.3 + pose.puff * 0.16),
        height: radius * (0.17 + pose.puff * 0.12),
      ),
      Paint()
        ..color = Color.lerp(
          const Color(0x66FF7A8A),
          const Color(0xAAFF6F7F),
          pose.puff,
        )!,
    );
  }

  // Mouth: pressed lips while puffing, a round "O" when it pops, chatter while talking,
  // otherwise a small smile.
  final mouth = center + Offset(0, radius * 0.24) + look;
  final lip = Paint()
    ..color = Palette.ink
    ..style = PaintingStyle.stroke
    ..strokeWidth = max(2.5, radius * 0.05)
    ..strokeCap = StrokeCap.round;
  final open = max(pose.open, pose.talk * 0.6);
  if (open > 0.05) {
    final rect = Rect.fromCenter(
      center: mouth + Offset(0, radius * 0.04),
      width: radius * (0.2 + open * 0.1),
      height: radius * (0.08 + open * 0.2),
    );
    c.drawOval(rect, Paint()..color = const Color(0xFF7A3D55));
    c.drawOval(
      Rect.fromCenter(
        center: rect.bottomCenter - Offset(0, rect.height * 0.25),
        width: rect.width * 0.6,
        height: rect.height * 0.35,
      ),
      Paint()..color = const Color(0xFFFF8FA8),
    );
    c.drawOval(rect, lip);
  } else if (pose.puff > 0.05) {
    // Lips pressed together, slightly pursed.
    final w = radius * (0.22 - pose.puff * 0.06);
    c.drawLine(mouth - Offset(w / 2, 0), mouth + Offset(w / 2, 0), lip);
  } else {
    c.drawArc(
      Rect.fromCenter(
        center: mouth,
        width: radius * 0.26,
        height: radius * 0.18,
      ),
      0.25,
      pi - 0.5,
      false,
      lip,
    );
  }
}

/// A little cloud of air from a "p".
class _Puff {
  _Puff(this.position, this.velocity);
  Offset position, velocity;
  double age = 0;
  static const life = 1.1;
}

/// "El mundo de un sonido" (group 2): focused stimulation on one sound. Every object in
/// the scene starts with it; touching one makes it do its thing and the buddy names it
/// with the sound on its lips: "¡Pato!… pa… pa… pato". The buddy shows how the sound is
/// made (lips pressed, cheeks full, pop!) with a puff of air on each "pa". Touching the
/// buddy makes it play with the sound alone: "pa, pa, pa".
class SoundWorldScene extends StatefulWidget {
  const SoundWorldScene({super.key, this.random, this.world});

  final Random? random;
  final SoundWorld? world;

  static const hitSlop = 24.0;

  @override
  State<SoundWorldScene> createState() => SoundWorldSceneState();
}

class SoundWorldSceneState extends State<SoundWorldScene>
    with TickerProviderStateMixin, SceneTicker, SceneInput {
  late final Random _random = widget.random ?? Random();
  late final SoundWorld world = widget.world ?? SoundWorld.p;
  final _engine = AudioEngine.instance;
  final _timeline = Timeline();
  final _sparks = ParticleField(capacity: 100);
  final List<_Puff> _puffs = [];
  String? _lastQuack;

  late final List<ThingSlot> slots = [
    for (final (i, t) in world.things.indexed)
      ThingSlot(t)..enterDelay = 0.2 + i * 0.15,
  ];

  /// Lines said so far, newest last (for tests).
  @visibleForTesting
  final List<String> spoken = [];

  // Buddy state.
  Offset buddyCenter = Offset.zero;
  double buddyRadius = 0;
  double _puff = 0, _puffTarget = 0, _open = 0, _talk = 0;
  double _bounce = 0, _bounceVel = 0;
  double _nextBlink = 2, _blinkLeft = 0;
  Offset? _lookAt;

  double get _time => _timeline.now;

  @override
  void tick(double dt) {
    _timeline.tick(dt);
    for (final s in slots) {
      if (s.enterDelay > 0) {
        s.enterDelay -= dt;
      } else {
        s.shown = min(1, s.shown + dt * 2.5);
      }
      s.dragCooldown = max(0, s.dragCooldown - dt);
      final at = s.actionTime;
      if (at != null) {
        s.actionTime = at + dt;
        if (s.actionTime! >= s.thing.actionSeconds) s.actionTime = null;
      }
    }
    _puff += (_puffTarget - _puff) * min(1.0, dt * 14);
    _open = max(0, _open - dt * 2.8);
    _talk = max(0, _talk - dt * 1.8);
    _bounceVel += (-_bounce * 180 - _bounceVel * 11) * dt;
    _bounce += _bounceVel * dt;
    _nextBlink -= dt;
    _blinkLeft = max(0, _blinkLeft - dt);
    if (_nextBlink <= 0) {
      _blinkLeft = 0.13;
      _nextBlink = 2.5 + _random.nextDouble() * 3;
    }
    for (final p in _puffs) {
      p.age += dt;
      p.position += p.velocity * dt;
      p.velocity *= pow(0.25, dt).toDouble();
    }
    _puffs.removeWhere((p) => p.age > _Puff.life);
    _sparks.tick(dt);
  }

  void _say(String line, {double talk = 1}) {
    spoken.add(line);
    _engine.say(line);
    _talk = talk;
  }

  /// Lips press and cheeks fill for [build] seconds, then pop with the syllable.
  void _pop(String syllable, double at, {double build = 0.22}) {
    _timeline.after(at - build, () => _puffTarget = 1);
    _timeline.after(at, () {
      _puffTarget = 0;
      _puff = 0.3;
      _open = 1;
      _bounceVel -= 6;
      spoken.add(syllable);
      _engine.say(syllable);
      _sendPuff();
    });
  }

  void _sendPuff() {
    final mouth = buddyCenter + Offset(0, buddyRadius * 0.3);
    final target = _lookAt ?? mouth + const Offset(0, 100);
    final dir = Offset.fromDirection((target - mouth).direction);
    _puffs.add(_Puff(mouth + dir * buddyRadius * 0.15, dir * 260));
  }

  ThingSlot? _slotAt(Offset p) {
    for (final s in slots) {
      if (s.shown < 0.5) continue;
      if ((s.center - p).distance <= s.radius + SoundWorldScene.hitSlop) {
        return s;
      }
    }
    return null;
  }

  bool _onBuddy(Offset p) =>
      (p - buddyCenter).distance <= buddyRadius + SoundWorldScene.hitSlop;

  /// "¡Pato!… pa… pa… pato": the object acts, then the buddy names it with the sound.
  void _touchThing(ThingSlot s) {
    HapticFeedback.lightImpact();
    s.actionTime = 0;
    _lookAt = s.center;
    _burst(s.center, s.radius);
    _timeline.clear();
    _puffTarget = 0;
    var t = 0.12;
    if (s.thing == Thing.pato) {
      final quack = _engine.variant('voice_duck', _random, avoid: _lastQuack);
      _lastQuack = quack;
      _engine.hit(quack, volume: 0.7);
      t += 0.7;
    }
    _timeline.after(t, () => _say(s.thing.word));
    final syllable = world.syllableOf(s.thing);
    _pop(syllable, t + 1.05);
    _pop(syllable, t + 1.65);
    _timeline.after(t + 2.3, () => _say('soft_${s.thing.name}', talk: 0.8));
  }

  /// "pa, pa, pa": the buddy plays with the sound alone.
  void _touchBuddy() {
    HapticFeedback.lightImpact();
    _bounceVel += 8;
    _timeline.clear();
    _puffTarget = 0;
    _lookAt = null;
    for (var k = 0; k < 3; k++) {
      _pop(world.buddySyllable, 0.3 + k * 0.55);
    }
  }

  void _burst(Offset at, double radius) {
    for (var i = 0; i < 6; i++) {
      final a = _random.nextDouble() * 2 * pi;
      _sparks.add(
        Particle(
          position: at + Offset(cos(a), sin(a)) * radius * 0.9,
          velocity: Offset(cos(a), sin(a)) * (60 + _random.nextDouble() * 50),
          color: Palette.accents[_random.nextInt(Palette.accents.length)],
          size: 7 + _random.nextDouble() * 5,
          life: 0.7,
        ),
      );
    }
  }

  @override
  void onTouchDown(TouchPoint p) {
    if (p.isPalm) return;
    final s = _slotAt(p.position);
    if (s != null) {
      s.dragCooldown = 1.5;
      _touchThing(s);
    } else if (_onBuddy(p.position)) {
      _touchBuddy();
    }
  }

  @override
  void onTap(TouchPoint p) {
    if (_slotAt(p.position) != null || _onBuddy(p.position)) return;
    _burst(p.position, 4);
    _engine.hit(_engine.variant('pop', _random), volume: 0.2, speed: 1.3);
  }

  @override
  void onDragUpdate(TouchPoint p) {
    final s = _slotAt(p.position);
    if (s != null && s.dragCooldown == 0) {
      s.dragCooldown = 1.5;
      _touchThing(s);
    }
  }

  @override
  void onPalm(PalmEvent palm) {
    // Everyone jumps; the buddy gives a single happy "pa".
    HapticFeedback.mediumImpact();
    for (final s in slots) {
      s.actionTime = 0;
    }
    _timeline.clear();
    _lookAt = null;
    _pop(world.buddySyllable, 0.25);
  }

  // ---- Rendering -------------------------------------------------------------------

  /// Object spots (fractions of the screen) around the buddy, by orientation.
  static const _landscapeSpots = [
    Offset(0.13, 0.48),
    Offset(0.24, 0.9),
    Offset(0.5, 0.3),
    Offset(0.76, 0.9),
    Offset(0.87, 0.48),
  ];
  static const _portraitSpots = [
    Offset(0.27, 0.27),
    Offset(0.73, 0.27),
    Offset(0.2, 0.84),
    Offset(0.5, 0.92),
    Offset(0.8, 0.84),
  ];

  void _paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    _paintSky(canvas, size);
    final landscape = size.width > size.height;
    final spots = landscape ? _landscapeSpots : _portraitSpots;
    final thingSize = landscape
        ? min(size.width * 0.15, size.height * 0.27)
        : min(size.width * 0.3, size.height * 0.14);
    buddyRadius = landscape ? size.height * 0.18 : size.width * 0.2;
    buddyCenter = landscape
        ? Offset(size.width * 0.5, size.height * 0.64)
        : Offset(size.width * 0.5, size.height * 0.53);

    for (final (i, s) in slots.indexed) {
      final f = spots[i % spots.length];
      final base = Offset(f.dx * size.width, f.dy * size.height);
      final pop = Curves.elasticOut.transform(s.shown.clamp(0.0, 1.0));
      if (pop <= 0.01) continue;
      final k = thingSize * pop;
      s.center = base + thingCenter * (k / thingHeight);
      s.radius = k * 0.5;
      paintThing(
        canvas,
        s.thing,
        base,
        k,
        ThingPose(action: s.action, time: _time + i * 1.3),
      );
    }

    final look = _lookAt == null
        ? Offset.zero
        : Offset.fromDirection((_lookAt! - buddyCenter).direction);
    paintSoundBuddy(
      canvas,
      buddyCenter,
      buddyRadius,
      BuddyPose(
        puff: _puff,
        open: _open,
        talk: _talk * (0.5 + 0.5 * sin(_time * 22)).abs(),
        look: look,
        blink: _blinkLeft > 0,
        bounce: _bounce,
      ),
    );

    for (final p in _puffs) {
      _paintPuff(canvas, p, buddyRadius);
    }
    _sparks.paint(canvas);
  }

  void _paintPuff(Canvas canvas, _Puff p, double scale) {
    final t = p.age / _Puff.life;
    final r = scale * (0.12 + t * 0.2);
    final alpha = t < 0.6 ? 1.0 : 1 - (t - 0.6) / 0.4;
    // A round, symmetric cloud: a ring of equal bumps around a center, so it reads as
    // a soft puff from any angle.
    var cloud = Path()..addOval(Rect.fromCircle(center: p.position, radius: r));
    for (var k = 0; k < 7; k++) {
      final a = k / 7 * 2 * pi + p.age * 0.6;
      cloud = Path.combine(
        PathOperation.union,
        cloud,
        Path()..addOval(
          Rect.fromCircle(
            center: p.position + Offset(cos(a), sin(a)) * r * 0.85,
            radius: r * 0.42,
          ),
        ),
      );
    }
    canvas.drawPath(
      cloud,
      Paint()..color = Colors.white.withValues(alpha: 0.95 * alpha),
    );
    canvas.drawPath(
      cloud,
      Paint()
        ..color = Palette.inkFor(Palette.lilac).withValues(alpha: 0.6 * alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  /// Dusk sky of the speech world, with two soft hills.
  void _paintSky(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF6DCEB), Palette.paper],
        ).createShader(rect),
    );
    final h = size.height, w = size.width;
    for (final (base, amp, phase, color, outlined) in [
      (0.78, 0.03, 0.5, Palette.light(Palette.pink), false),
      (0.88, 0.025, 2.0, Palette.light(Palette.lilac), true),
    ]) {
      final path = Path()..moveTo(0, h);
      for (var x = 0.0; x <= w + 12; x += 12) {
        path.lineTo(x, h * base + sin(x / w * pi * 2 + phase) * h * amp);
      }
      path
        ..lineTo(w, h)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
      if (outlined) {
        canvas.drawPath(
          path,
          Paint()
            ..color = Palette.inkFor(Palette.lilac)
            ..style = PaintingStyle.stroke
            ..strokeWidth = Line.width,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return InputNormalizer(
      handler: this,
      child: CustomPaint(
        painter: CallbackPainter(_paint, repaint: frame),
        size: Size.infinite,
      ),
    );
  }
}
