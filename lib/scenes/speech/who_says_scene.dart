import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../audio/audio_engine.dart';
import '../../design/tokens.dart';
import '../../input/input_normalizer.dart';
import '../common/fx.dart';
import '../common/timeline.dart';
import '../common/villagers.dart';
import 'speech_backdrop.dart';

/// One animal on stage.
class StageAnimal {
  StageAnimal(this.kind);

  final AnimalKind kind;

  /// 0 hidden .. 1 in (pops in with an overshoot); goes back to 0 when leaving.
  double shown = 0;
  bool leaving = false;
  double enterDelay = 0;

  /// Seconds of the current hop / wave, or null.
  double? hop;
  double talk = 0;
  double wave = 0;

  /// A gentle sideways wiggle used as a hint when nobody answers.
  double wiggle = 0;

  double nextBlink = 2, blinkLeft = 0;
  double phase = 0;

  /// Hit area on screen, refreshed every frame.
  Rect bounds = Rect.zero;
}

/// "¿Quién dice muu?" (group 2, 18 months+): auditory discrimination. Two animals are on
/// stage; a real animal sound plays and the voice asks "¿Quién dice muu?". Touching the
/// right one makes it hop, say its sound and be named ("¡La vaca! La vaca dice muu.").
/// Touching the other one is never wrong: it waves, makes its own sound and introduces
/// itself ("Es el perro."), then the question comes again. If nobody answers for a
/// while, the right animal wiggles as a hint.
class WhoSaysScene extends StatefulWidget {
  const WhoSaysScene({super.key, this.random});

  final Random? random;

  static const hitSlop = 20.0;

  /// Seconds without an answer before the hint.
  static const hintAfter = 7.0;

  @override
  State<WhoSaysScene> createState() => WhoSaysSceneState();
}

class WhoSaysSceneState extends State<WhoSaysScene>
    with TickerProviderStateMixin, SceneTicker, SceneInput {
  late final Random _random = widget.random ?? Random();
  final _engine = AudioEngine.instance;
  final _timeline = Timeline();
  final _sparks = ParticleField(capacity: 120);
  final Map<AnimalKind, String> _lastSound = {};

  final List<StageAnimal> animals = [];
  AnimalKind? _lastTarget;

  /// The animal being asked about this round.
  AnimalKind? target;

  /// True from the question until the right animal is found.
  bool asking = false;
  double _waiting = 0;

  /// Lines said so far, newest last (for tests).
  @visibleForTesting
  final List<String> spoken = [];

  double get _time => _timeline.now;

  @override
  void initState() {
    super.initState();
    _newRound();
  }

  void _newRound() {
    final kinds = AnimalKind.values.toList()..shuffle(_random);
    // Never ask about the same animal twice in a row.
    final t = kinds.firstWhere((k) => k != _lastTarget);
    final other = kinds.firstWhere((k) => k != t);
    _lastTarget = t;
    target = t;
    final pair = [t, other]..shuffle(_random);
    animals
      ..clear()
      ..addAll([
        for (final (i, k) in pair.indexed)
          StageAnimal(k)
            ..enterDelay = 0.2 + i * 0.25
            ..phase = _random.nextDouble() * 2 * pi,
      ]);
    asking = false;
    _timeline.after(1.4, _ask);
  }

  /// The real sound first, then the question.
  void _ask() {
    final t = target;
    if (t == null) return;
    asking = true;
    _waiting = 0;
    _playSound(t);
    _timeline.after(1.2, () => _say('ask_${t.name}'));
  }

  void _playSound(AnimalKind kind) {
    final sound = _engine.variant(kind.voice, _random, avoid: _lastSound[kind]);
    _lastSound[kind] = sound;
    _engine.hit(sound, volume: 0.8);
  }

  void _say(String line) {
    spoken.add(line);
    _engine.say(line);
  }

  @override
  void tick(double dt) {
    _timeline.tick(dt);
    for (final a in animals) {
      if (a.enterDelay > 0) {
        a.enterDelay -= dt;
      } else if (a.leaving) {
        a.shown = max(0, a.shown - dt * 3);
      } else {
        a.shown = min(1, a.shown + dt * 2.2);
      }
      final h = a.hop;
      if (h != null) a.hop = h + dt > 0.8 ? null : h + dt;
      a.talk = max(0, a.talk - dt * 1.2);
      a.wave = max(0, a.wave - dt * 0.6);
      a.wiggle = max(0, a.wiggle - dt * 0.8);
      a.nextBlink -= dt;
      a.blinkLeft = max(0, a.blinkLeft - dt);
      if (a.nextBlink <= 0) {
        a.blinkLeft = 0.13;
        a.nextBlink = 2.2 + _random.nextDouble() * 3;
      }
    }
    if (asking) {
      _waiting += dt;
      if (_waiting > WhoSaysScene.hintAfter) {
        // Hint: the right animal wiggles and the question comes again.
        _waiting = 0;
        final right = animals.where((a) => a.kind == target).firstOrNull;
        right?.wiggle = 1;
        _ask();
      }
    }
    if (animals.isNotEmpty && animals.every((a) => a.leaving && a.shown == 0)) {
      _newRound();
    }
    _sparks.tick(dt);
  }

  StageAnimal? _animalAt(Offset p) {
    for (final a in animals) {
      if (a.shown < 0.6 || a.leaving) continue;
      if (a.bounds.inflate(WhoSaysScene.hitSlop).contains(p)) return a;
    }
    return null;
  }

  void _touch(StageAnimal a) {
    HapticFeedback.lightImpact();
    a.hop = 0;
    a.talk = 1;
    if (a.kind == target && asking) {
      // Found it: celebrate, name it with its sound, then the next pair comes in.
      asking = false;
      _timeline.clear();
      _playSound(a.kind);
      a.wave = 1;
      _burst(a.bounds.topCenter - const Offset(0, 12), 12);
      _timeline
        ..after(0.9, () => _say('found_${a.kind.name}'))
        ..after(4.2, () {
          for (final x in animals) {
            x.leaving = true;
          }
        });
    } else if (asking) {
      // Not this one: it introduces itself, then the question comes again.
      _timeline.clear();
      _playSound(a.kind);
      a.wave = 0.8;
      _waiting = 0;
      final t = target!;
      _timeline
        ..after(0.9, () => _say('this_${a.kind.name}'))
        ..after(2.6, () => _say('ask_${t.name}'));
    } else {
      // Between rounds a touch just gets a sound and a hop.
      _playSound(a.kind);
    }
  }

  void _burst(Offset at, int count) {
    for (var i = 0; i < count; i++) {
      final ang = -pi / 2 + (_random.nextDouble() - 0.5) * 2.2;
      _sparks.add(
        Particle(
          position: at,
          velocity:
              Offset(cos(ang), sin(ang)) * (90 + _random.nextDouble() * 90),
          color: i.isEven ? Palette.coral : Palette.sun,
          size: 9 + _random.nextDouble() * 6,
          life: 1.0,
          gravity: 120,
          shape: i.isEven ? ParticleShape.petal : ParticleShape.dot,
        ),
      );
    }
  }

  @override
  void onTouchDown(TouchPoint p) {
    if (p.isPalm) return;
    final a = _animalAt(p.position);
    if (a != null) _touch(a);
  }

  @override
  void onTap(TouchPoint p) {
    if (_animalAt(p.position) != null) return;
    _burst(p.position, 4);
    _engine.hit(_engine.variant('pop', _random), volume: 0.2, speed: 1.3);
  }

  // ---- Rendering -------------------------------------------------------------------

  void _paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    paintDuskBackdrop(canvas, size);
    final landscape = size.width > size.height;
    final height = landscape
        ? size.height * 0.6
        : min(size.width * 0.52, size.height * 0.34);
    // Feet on the front hill.
    final feetY = size.height * (landscape ? 0.86 : 0.85);
    for (final (i, a) in animals.indexed) {
      final x = size.width * (i == 0 ? 0.3 : 0.7);
      final pop = a.leaving
          ? Curves.easeIn.transform(a.shown)
          : Curves.elasticOut.transform(a.shown.clamp(0.0, 1.0));
      if (pop <= 0.01) {
        a.bounds = Rect.zero;
        continue;
      }
      final h = height * pop;
      final hop = a.hop == null ? 0.0 : sin(pi * (a.hop! / 0.8)) * h * 0.14;
      final wiggle = sin(_time * 18) * a.wiggle * h * 0.04;
      final feet = Offset(x + wiggle, feetY - hop);
      a.bounds = Rect.fromLTRB(
        feet.dx - h * 0.38,
        feet.dy - h * 1.02,
        feet.dx + h * 0.38,
        feet.dy,
      );
      final t = _time + a.phase;
      paintVillager(
        canvas,
        a.kind,
        feet,
        h,
        VillagerPose(
          wave: a.wave > 0 ? 1 : 0,
          talk: a.talk * (0.5 + 0.5 * sin(_time * 18)).abs(),
          facingRight: i == 0,
          blink: a.blinkLeft > 0,
          breathe: sin(t * 1.2),
          headTilt: a.wiggle > 0 ? sin(_time * 9) * 0.12 : sin(t * 0.7) * 0.04,
        ),
        time: t,
        pixel: false,
      );
    }
    _sparks.paint(canvas);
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
