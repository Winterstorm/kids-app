import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../audio/audio_engine.dart';
import '../../input/input_normalizer.dart';
import '../../design/tokens.dart';
import '../common/fx.dart';
import '../common/villagers.dart';

enum WalkerState { walking, greeting, sitting, chatting, looking }

/// Little pixel icons that pop above a villager's head.
enum Emote { heart, note, star, dots }

typedef Tile = (int, int);

/// One villager strolling tile to tile along the street.
class Walker {
  Walker(this.kind, this.from) : to = from;

  final AnimalKind kind;
  Tile from;
  Tile to;

  /// 0..1 travel from [from] to [to].
  double progress = 0;
  WalkerState state = WalkerState.walking;
  double stateTime = 0;
  double idle = 0;
  double walkPhase = 0;
  (int, int) heading = (1, 0);

  /// Smoothed pose values so state changes never pop.
  double wave = 0, talk = 0;

  /// Per-villager offset so idle motions never sync up.
  double phase = 0;
  double nextBlink = 2, blinkLeft = 0;
  Emote? emote;
  double emoteLeft = 0, nextEmote = 6;

  /// Who this villager is chatting with.
  Walker? partner;
  double sitCooldown = 4, chatCooldown = 3;
  bool goingToSit = false;

  /// Seconds until this villager says its sound (staggers group greetings).
  double? voiceIn;

  /// Hit area in screen (logical) pixels, refreshed every frame.
  Rect bounds = Rect.zero;

  /// Smoothed [cell] used for drawing: rounds corners and eases stops.
  Offset? shown;

  /// Position in tile-center coordinates.
  Offset get cell {
    final a = Offset(from.$1 + 0.5, from.$2 + 0.5);
    final b = Offset(to.$1 + 0.5, to.$2 + 0.5);
    return Offset.lerp(a, b, progress)!;
  }
}

class _Bit {
  _Bit(this.pos, this.vel, this.color, this.heart);
  Offset pos, vel;
  final Color color;
  final bool heart;
  double age = 0;
  static const life = 1.4;
}

/// La Ciudad de los Animalitos: an isometric pixel-art street (seven tiles wide, running
/// diagonally across the whole screen, shops along its far side) where chibi animal
/// villagers stroll tile to tile. Touching one
/// makes it stop, face the child, wave and say its sound, then walk on. Swipes leave
/// pixel hearts and stars; a palm makes everyone nearby greet together.
class AnimalCityScene extends StatefulWidget {
  const AnimalCityScene({super.key, this.random});

  final Random? random;

  static const greetSeconds = 2.4;

  /// Extra hit margin around each villager, in logical px.
  static const hitSlop = 28.0;

  /// Tiles per second.
  static const walkSpeed = 0.9 * tempo;

  /// Global speed of the villagers' motion (walking, steps, idle and greeting
  /// animations). 1 = original; lowered so the city feels calm.
  static const tempo = 0.5;

  /// Street width in tiles (the j axis). Its length (the i axis) has no fixed end: it
  /// is drawn as far as the screen reaches, and villagers stay on the visible part.
  static const streetWidth = 7;
  static const tileW = 28.0, tileH = 14.0;
  static const wallH = 58.0;

  /// Villager height in art pixels.
  static const villagerH = 40.0;

  /// How long villagers sit, chat and look around, in seconds.
  static const sitSeconds = 4.5;
  static const chatSeconds = 3.0;
  static const lookSeconds = 1.4;

  @override
  State<AnimalCityScene> createState() => AnimalCitySceneState();
}

enum _Prop { fountain, tree, bench, lamp, flowers }

class AnimalCitySceneState extends State<AnimalCityScene>
    with TickerProviderStateMixin, SceneTicker, SceneInput {
  late final Random _random = widget.random ?? Random();
  final _engine = AudioEngine.instance;

  /// Props repeat along the street every few tiles; tile column 0 sits at the center of
  /// the screen, with the fountain on its crossing.
  static _Prop? _propAt(Tile t) {
    final (i, j) = t;
    if (j == 3 && i % 16 == 0) return _Prop.fountain;
    final k = i % 8;
    return switch ((k, j)) {
      (3, 1) || (7, 5) => _Prop.tree,
      (6, 1) || (2, 6) => _Prop.lamp,
      (4, 5) => _Prop.bench,
      (5, 6) || (1, 0) => _Prop.flowers,
      _ => null,
    };
  }

  /// Walkway tiles: the middle lane plus a crossing every 8 tiles.
  static bool _isPath(int i, int j) => j == 3 || i % 8 == 0;

  late final List<Walker> walkers = _initialWalkers();

  List<Walker> _initialWalkers() => [
    Walker(AnimalKind.dog, (-5, 3)),
    Walker(AnimalKind.cat, (4, 3)),
    Walker(AnimalKind.duck, (-2, 1)),
    Walker(AnimalKind.bird, (1, 5)),
    Walker(AnimalKind.cow, (6, 2)),
  ]..forEach((w) => w.phase = _random.nextDouble() * 2 * pi);
  final List<_Bit> _bits = [];
  final Map<AnimalKind, String> _lastVoice = {};
  double _time = 0;
  double _lastBit = 0;

  /// Logical px per art pixel, and the art-space origin (top corner of tile 0,0).
  double _px = 2;
  Offset _origin = Offset.zero;

  /// Size of the last painted frame; empty until the first layout.
  Size _screen = Size.zero;

  @override
  void tick(double dt) {
    _time += dt;
    for (final w in walkers) {
      _tickWalker(w, dt);
    }
    for (final b in _bits) {
      b.age += dt;
      b.pos += b.vel * dt;
    }
    _bits.removeWhere((b) => b.age > _Bit.life);
  }

  void _tickWalker(Walker w, double dt) {
    final target = w.cell;
    final shown = w.shown ?? target;
    // Exponential smoothing (~0.12 s): turns become curves, stops become soft.
    w.shown = shown + (target - shown) * (1 - exp(-dt / 0.12));
    w.stateTime += dt;
    w.sitCooldown -= dt;
    w.chatCooldown -= dt;
    final greeting = w.state == WalkerState.greeting;
    final done = switch (w.state) {
      WalkerState.greeting => w.stateTime > AnimalCityScene.greetSeconds,
      WalkerState.sitting => w.stateTime > AnimalCityScene.sitSeconds,
      WalkerState.chatting => w.stateTime > AnimalCityScene.chatSeconds,
      WalkerState.looking => w.stateTime > AnimalCityScene.lookSeconds,
      WalkerState.walking => false,
    };
    if (done) {
      if (w.state == WalkerState.sitting) w.sitCooldown = 12;
      if (w.state == WalkerState.chatting) w.chatCooldown = 8;
      w.state = WalkerState.walking;
      w.stateTime = 0;
      w.partner = null;
    }
    if (w.state == WalkerState.chatting) {
      // Take turns "talking" in little icons.
      final turn = (w.stateTime / 0.75).floor();
      final mine = turn.isEven == (w.kind.index < (w.partner?.kind.index ?? 0));
      if (mine && w.emote == null) {
        _showEmote(w, _random.nextBool() ? Emote.note : Emote.heart);
      }
    }

    // Blink every few seconds.
    w.nextBlink -= dt;
    w.blinkLeft = max(0, w.blinkLeft - dt);
    if (w.nextBlink <= 0) {
      w.blinkLeft = 0.13;
      w.nextBlink = 2.2 + _random.nextDouble() * 3;
    }
    // Now and then a small thought pops up.
    w.emoteLeft = max(0, w.emoteLeft - dt);
    if (w.emoteLeft == 0) w.emote = null;
    w.nextEmote -= dt;
    if (w.nextEmote <= 0 && w.state == WalkerState.walking) {
      _showEmote(w, Emote.values[_random.nextInt(Emote.values.length)]);
      w.nextEmote = 7 + _random.nextDouble() * 8;
    }
    if (w.state == WalkerState.walking) {
      if (w.from == w.to) {
        w.idle -= dt;
        if (w.idle <= 0) _chooseNext(w);
      } else {
        w.progress += AnimalCityScene.walkSpeed * dt;
        w.walkPhase += dt * 9 * AnimalCityScene.tempo;
        if (w.progress >= 1) {
          final leftover = w.progress - 1;
          w.from = w.to;
          w.progress = 0;
          _arrive(w);
          // Keep the extra distance so walking straight on has no hitch.
          if (w.to != w.from) w.progress = leftover;
        }
      }
    }
    final ease = min(1.0, dt * 6);
    final waving = greeting && w.stateTime < AnimalCityScene.greetSeconds - 0.4;
    w.wave += ((waving ? 1 : 0) - w.wave) * ease;
    w.talk = max(0, w.talk - dt * 1.6);

    final due = w.voiceIn;
    if (due != null) {
      w.voiceIn = due - dt;
      if (w.voiceIn! <= 0) {
        w.voiceIn = null;
        w.talk = 1;
        final sound = _engine.variant(
          w.kind.voice,
          _random,
          avoid: _lastVoice[w.kind],
        );
        _lastVoice[w.kind] = sound;
        _engine.hit(
          sound,
          volume: 0.85,
          // Tiny pitch variation so it never sounds identical twice; the cartoon,
          // toy and voice samples are already cute, so no big shift.
          speed: 0.97 + _random.nextDouble() * 0.1,
          pan: _screen.width > 0
              ? w.bounds.center.dx / _screen.width * 2 - 1
              : 0,
        );
      }
    }
  }

  static bool _isBench(Tile t) => _propAt(t) == _Prop.bench;

  static const _items = {
    AnimalKind.bird: VillagerItem.balloon,
    AnimalKind.duck: VillagerItem.iceCream,
    AnimalKind.cow: VillagerItem.flower,
  };

  /// Whether a villager standing on [t] is fully visible and clear of the home button.
  bool _onScreen(Tile t) {
    if (_screen.isEmpty) return t.$1.abs() <= 3;
    final feet = _iso(t.$1 + 0.5, t.$2 + 0.5) * _px;
    final head = feet.dy - AnimalCityScene.villagerH * _px;
    if (feet.dx < 48 || feet.dx > _screen.width - 48) return false;
    if (head < 8 || feet.dy > _screen.height - 12) return false;
    return !(feet.dx < 130 && head < 110);
  }

  static int _fromCenter(Tile t) => t.$1.abs() + (t.$2 - 3).abs();

  bool _free(Tile t, Walker self) {
    if (t.$2 < 0 || t.$2 >= AnimalCityScene.streetWidth) return false;
    if (!_onScreen(t)) {
      // A villager left off-screen (e.g. after a rotation) may still walk back in.
      final stranded = !_onScreen(self.from);
      if (!stranded || _fromCenter(t) >= _fromCenter(self.from)) return false;
    }
    final prop = _propAt(t);
    if (prop != null && !(prop == _Prop.bench && self.goingToSit)) return false;
    return !walkers.any((o) => o != self && (o.from == t || o.to == t));
  }

  void _chooseNext(Walker w) {
    final dirs = [(1, 0), (-1, 0), (0, 1), (0, -1)]..shuffle(_random);
    // Prefer to keep walking straight for calmer, readable paths.
    if (_random.nextDouble() < 0.55) {
      dirs
        ..remove(w.heading)
        ..insert(0, w.heading);
    }
    for (final d in dirs) {
      final t = (w.from.$1 + d.$1, w.from.$2 + d.$2);
      if (_free(t, w)) {
        w.to = t;
        w.heading = d;
        return;
      }
    }
    w.idle = 0.6;
  }

  void _showEmote(Walker w, Emote e) {
    w.emote = e;
    w.emoteLeft = 1.3;
  }

  /// Decides what a villager does on reaching a tile: sit, chat, look around or walk on.
  void _arrive(Walker w) {
    if (w.goingToSit && _isBench(w.from)) {
      w.goingToSit = false;
      w.state = WalkerState.sitting;
      w.stateTime = 0;
      return;
    }
    // Next to a bench and it's free: go sit.
    final (fi, fj) = w.from;
    final bench = [
      (fi + 1, fj),
      (fi - 1, fj),
      (fi, fj + 1),
      (fi, fj - 1),
    ].where(_isBench).firstOrNull;
    if (bench != null && w.sitCooldown <= 0 && _random.nextDouble() < 0.6) {
      w.goingToSit = true;
      if (_free(bench, w)) {
        w.to = bench;
        w.heading = (bench.$1 - fi, bench.$2 - fj);
        return;
      }
      w.goingToSit = false;
    }
    // A friend right next door who's not busy: stop and chat.
    if (w.chatCooldown <= 0) {
      for (final o in walkers) {
        if (o == w || o.state != WalkerState.walking || o.chatCooldown > 0) {
          continue;
        }
        final settled = o.from == o.to || o.progress < 0.2;
        final d = (o.from.$1 - w.from.$1).abs() + (o.from.$2 - w.from.$2).abs();
        if (!settled || d != 1 || _random.nextDouble() > 0.7) continue;
        o
          ..to = o.from
          ..progress = 0;
        for (final (a, b) in [(w, o), (o, w)]) {
          a
            ..state = WalkerState.chatting
            ..stateTime = 0
            ..partner = b
            ..heading = (b.from.$1 - a.from.$1, b.from.$2 - a.from.$2);
        }
        return;
      }
    }
    if (_random.nextDouble() < 0.15) {
      w.state = WalkerState.looking;
      w.stateTime = 0;
      return;
    }
    _chooseNext(w);
  }

  void _greet(Walker w, {double delay = 0}) {
    if (w.state == WalkerState.greeting && w.stateTime < 0.6) return;
    w.partner?.partner = null;
    w.partner = null;
    w.goingToSit = false;
    w.state = WalkerState.greeting;
    w.stateTime = 0;
    w.voiceIn = delay;
  }

  Walker? _walkerAt(Offset p) {
    // Front-most (largest depth) first: it is drawn on top.
    final sorted = [
      ...walkers,
    ]..sort((a, b) => (b.cell.dx + b.cell.dy).compareTo(a.cell.dx + a.cell.dy));
    for (final w in sorted) {
      if (w.bounds.inflate(AnimalCityScene.hitSlop).contains(p)) return w;
    }
    return null;
  }

  @override
  void onTouchDown(TouchPoint p) {
    if (p.isPalm) return;
    final w = _walkerAt(p.position);
    if (w != null) {
      HapticFeedback.lightImpact();
      _greet(w);
      _burst(p.position, 3, hearts: true);
    }
  }

  @override
  void onTap(TouchPoint p) {
    if (_walkerAt(p.position) != null) return;
    _burst(p.position, 4, hearts: false);
    _engine.hit(
      _engine.variant('pop', _random),
      volume: 0.3,
      speed: 0.9 + _random.nextDouble() * 0.5,
    );
  }

  @override
  void onDragUpdate(TouchPoint p) {
    if (_time - _lastBit < 0.06) return;
    _lastBit = _time;
    _burst(p.position, 1, hearts: _random.nextBool());
  }

  @override
  void onPalm(PalmEvent palm) {
    HapticFeedback.mediumImpact();
    final reach = max(palm.radius * 3, 220.0);
    final near = walkers
        .where((w) => (w.bounds.center - palm.center).distance < reach)
        .toList();
    final group = near.isEmpty ? walkers : near;
    for (var i = 0; i < group.length; i++) {
      _greet(group[i], delay: i * 0.3);
    }
    _burst(palm.center, 8, hearts: true);
  }

  /// Pixel hearts or stars rising from a screen point.
  void _burst(Offset screen, int count, {required bool hearts}) {
    final art = screen / _px;
    for (var i = 0; i < count; i++) {
      _bits.add(
        _Bit(
          art + Offset((_random.nextDouble() - 0.5) * 10, 0),
          Offset(
            (_random.nextDouble() - 0.5) * 16,
            -18 - _random.nextDouble() * 14,
          ),
          hearts
              ? Palette.coral
              : Palette.accents[_random.nextInt(Palette.accents.length)],
          hearts,
        ),
      );
    }
    if (_bits.length > 80) _bits.removeRange(0, _bits.length - 80);
  }

  // ---- Rendering -------------------------------------------------------------------

  Offset _iso(double i, double j) =>
      _origin +
      Offset(
        (i - j) * AnimalCityScene.tileW / 2,
        (i + j) * AnimalCityScene.tileH / 2,
      );

  static Paint _p(Color c) => Paint()
    ..color = c
    ..isAntiAlias = false;

  /// Tile columns (i) that reach the screen, from the last layout.
  int _iLo = -4, _iHi = 4;

  void _paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    _screen = size;
    const n = AnimalCityScene.streetWidth;
    const tw = AnimalCityScene.tileW, th = AnimalCityScene.tileH;
    // Same scale the old 7x7 plaza had, so the street is as wide as that square was.
    const worldW = n * tw;
    const worldH = AnimalCityScene.wallH + 10 + n * th + 8;
    _px = min(size.width / (worldW + 12), size.height / (worldH + 40));
    final artW = (size.width / _px).ceil();
    final artH = (size.height / _px).ceil();
    // Street center (column 0, middle lane) at the screen center, nudged down so the
    // shops above it and the slab below it are balanced vertically.
    const center = Offset(-3 * tw / 2, 4 * th / 2);
    const wallsAbove = (AnimalCityScene.wallH - 6) / 2;
    _origin = Offset(
      (artW / 2 - center.dx).floorToDouble(),
      (artH / 2 + wallsAbove - center.dy).floorToDouble(),
    );
    // Columns whose tiles can touch the screen (screen x = origin + (i - j) * tw / 2).
    _iLo = ((-tw - _origin.dx) / (tw / 2)).floor() - 1;
    _iHi = ((artW + tw - _origin.dx) / (tw / 2)).ceil() + n;

    // 1. Ground, walls and floor as one low-resolution pixel image.
    final recorder = ui.PictureRecorder();
    _paintGround(Canvas(recorder), artW.toDouble(), artH.toDouble());
    final picture = recorder.endRecording();
    final image = picture.toImageSync(artW, artH);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, artW.toDouble(), artH.toDouble()),
      Rect.fromLTWH(0, 0, artW * _px, artH * _px),
      Paint()..filterQuality = FilterQuality.none,
    );
    image.dispose();
    picture.dispose();

    // 2. Props and villagers, depth-sorted. Each is its own little pixel sprite placed
    //    at a sub-pixel screen position, so movement is smooth while the look stays
    //    pixel art.
    final items = <(double, void Function())>[
      for (var i = _iLo; i <= _iHi; i++)
        for (var j = 0; j < n; j++)
          if (_propAt((i, j)) case final prop?)
            (i + j + 1.0, () => _propSprite(canvas, (i, j), prop)),
      for (final wk in walkers)
        // +0.01 keeps a villager sitting on the bench in front of it.
        (_depth(wk) + 0.01, () => _walkerSprite(canvas, wk)),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    for (final item in items) {
      item.$2();
    }

    // 3. Hearts and stars, in screen space so they float smoothly.
    for (final bit in _bits) {
      final fade = 1 - bit.age / _Bit.life;
      final paint = _p(bit.color.withValues(alpha: fade));
      final rects = bit.heart
          ? const [
              Rect.fromLTWH(-2, -1, 2, 2),
              Rect.fromLTWH(1, -1, 2, 2),
              Rect.fromLTWH(-2, 0, 5, 2),
              Rect.fromLTWH(-1, 2, 3, 1),
              Rect.fromLTWH(0, 3, 1, 1),
            ]
          : const [Rect.fromLTWH(-1, -2, 1, 5), Rect.fromLTWH(-3, 0, 5, 1)];
      for (final r in rects) {
        final art = r.shift(bit.pos);
        canvas.drawRect(
          Rect.fromLTWH(
            art.left * _px,
            art.top * _px,
            art.width * _px,
            art.height * _px,
          ),
          paint,
        );
      }
    }
  }

  double _depth(Walker w) {
    final c = w.shown ?? w.cell;
    return c.dx + c.dy;
  }

  /// Renders [draw] (anchored at its local origin) into a small pixel image and places it
  /// so that the anchor lands on [artAnchor], which may be fractional.
  void _sprite(
    Canvas screen,
    Offset artAnchor,
    Size box,
    Offset anchorInBox,
    void Function(Canvas c) draw, {
    ui.Image? cached,
  }) {
    var image = cached;
    ui.Picture? picture;
    if (image == null) {
      final recorder = ui.PictureRecorder();
      final c = Canvas(recorder)..translate(anchorInBox.dx, anchorInBox.dy);
      draw(c);
      picture = recorder.endRecording();
      image = picture.toImageSync(box.width.toInt(), box.height.toInt());
    }
    final topLeft = (artAnchor - anchorInBox) * _px;
    screen.drawImageRect(
      image,
      Offset.zero & box,
      topLeft & (box * _px),
      Paint()..filterQuality = FilterQuality.none,
    );
    if (cached == null) {
      image.dispose();
      picture?.dispose();
    }
  }

  static const _propBox = Size(44, 56);
  static const _propAnchor = Offset(22, 48);
  static const _walkerBox = Size(72, 124);
  static const _walkerAnchor = Offset(36, 112);

  /// Static props never change, so their sprites are rendered once.
  final Map<_Prop, ui.Image> _propCache = {};

  @override
  void dispose() {
    for (final image in _propCache.values) {
      image.dispose();
    }
    super.dispose();
  }

  void _propSprite(Canvas screen, Tile t, _Prop prop) {
    final anchor = _iso(t.$1 + 0.5, t.$2 + 0.5);
    final animated = prop == _Prop.fountain || prop == _Prop.lamp;
    if (!animated && !_propCache.containsKey(prop)) {
      final recorder = ui.PictureRecorder();
      final c = Canvas(recorder)..translate(_propAnchor.dx, _propAnchor.dy);
      _paintProp(c, prop);
      final picture = recorder.endRecording();
      _propCache[prop] = picture.toImageSync(
        _propBox.width.toInt(),
        _propBox.height.toInt(),
      );
      picture.dispose();
    }
    _sprite(
      screen,
      anchor,
      _propBox,
      _propAnchor,
      (c) => _paintProp(c, prop),
      cached: animated ? null : _propCache[prop],
    );
  }

  void _walkerSprite(Canvas screen, Walker w) {
    final cell = w.shown ?? w.cell;
    final sitting = w.state == WalkerState.sitting;
    // On the bench, the seat is a little above the tile.
    final anchor = _iso(cell.dx, cell.dy) + Offset(0, sitting ? -5 : 0);
    _sprite(
      screen,
      anchor,
      _walkerBox,
      _walkerAnchor,
      (c) => _paintWalker(c, w),
    );
    const hgt = AnimalCityScene.villagerH;
    w.bounds = Rect.fromLTRB(
      (anchor.dx - hgt * 0.38) * _px,
      (anchor.dy - hgt * 1.02) * _px,
      (anchor.dx + hgt * 0.38) * _px,
      (anchor.dy + 2) * _px,
    );
  }

  void _paintGround(Canvas c, double w, double h) {
    const n = AnimalCityScene.streetWidth;
    c.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFE6C9), Palette.paper],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );
    _paintClouds(c, w);
    _paintWalls(c, w);

    // Slab side along the near edge (the street "floats" like a diorama).
    const slab = 6.0;
    final a = _iso(_iLo.toDouble(), n.toDouble());
    final b = _iso(_iHi + 1.0, n.toDouble());
    c.drawPath(
      Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(b.dx, b.dy + slab)
        ..lineTo(a.dx, a.dy + slab)
        ..close(),
      _p(const Color(0xFFC79A74)),
    );

    final visible = Rect.fromLTWH(0, 0, w, h).inflate(AnimalCityScene.tileW);
    for (var i = _iLo; i <= _iHi; i++) {
      for (var j = 0; j < n; j++) {
        if (!visible.contains(_iso(i + 0.5, j + 0.5))) continue;
        final color = _isPath(i, j)
            ? const Color(0xFFF2D7B0)
            : (i + j).isEven
            ? Palette.light(Palette.leaf)
            : Color.lerp(Palette.leaf, Palette.paper, 0.25)!;
        _tile(c, i, j, color);
      }
    }
  }

  void _tile(Canvas c, int i, int j, Color color) {
    final a = _iso(i.toDouble(), j.toDouble());
    final b = _iso(i + 1.0, j.toDouble());
    final d = _iso(i + 1.0, j + 1.0);
    final e = _iso(i.toDouble(), j + 1.0);
    final path = Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy)
      ..lineTo(d.dx, d.dy)
      ..lineTo(e.dx, e.dy)
      ..close();
    c.drawPath(path, _p(color));
    // Thin grout lines on the far edges.
    final grout = _p(Color.lerp(color, Palette.ink, 0.15)!)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    c.drawLine(a, b, grout);
    c.drawLine(a, e, grout);
  }

  void _paintClouds(Canvas c, double w) {
    final cloud = _p(const Color(0xFFFFFFFF));
    for (var k = 0; k < 3; k++) {
      final x = ((_time * (3 + k) + k * 90) % (w + 60)) - 30;
      final y = 10.0 + k * 14;
      c.drawRect(Rect.fromLTWH(x.roundToDouble(), y, 22, 5), cloud);
      c.drawRect(Rect.fromLTWH(x.roundToDouble() + 5, y - 4, 10, 4), cloud);
    }
  }

  /// A row of building facades rising from the far edge of the street, repeating a
  /// fixed pattern so every column always shows the same shop.
  void _paintWalls(Canvas c, double w) {
    // (width, height, color, door, awning); widths add up to [period] tiles.
    const block = [
      (2.5, 58.0, Palette.sky, true, true),
      (2.5, 46.0, Palette.lemon, false, false),
      (2.0, 52.0, Palette.pink, false, false),
      (2.0, 50.0, Palette.mint, true, false),
      (2.5, 58.0, Palette.lilac, true, true),
      (2.5, 44.0, Palette.sun, false, false),
    ];
    const period = 14.0;
    // Facade x for column u is origin + u * tileW / 2.
    const half = AnimalCityScene.tileW / 2;
    final uLo = (-_origin.dx - AnimalCityScene.tileW) / half;
    final uHi = (w - _origin.dx + AnimalCityScene.tileW) / half;
    var u = (uLo / period).floor() * period;
    while (u < uHi) {
      for (final (width, hgt, color, door, awning) in block) {
        if (u + width > uLo && u < uHi) {
          _facade(
            c,
            (x, v) => _iso(x, 0) - Offset(0, v),
            u,
            u + width,
            hgt,
            color,
            door,
            awning,
            shade: 0,
          );
        }
        u += width;
      }
    }
  }

  void _facade(
    Canvas c,
    Offset Function(double u, double v) at,
    double a,
    double b,
    double height,
    Color color,
    bool door,
    bool awning, {
    required double shade,
  }) {
    Path quad(double u0, double u1, double v0, double v1) => Path()
      ..moveTo(at(u0, v0).dx, at(u0, v0).dy)
      ..lineTo(at(u1, v0).dx, at(u1, v0).dy)
      ..lineTo(at(u1, v1).dx, at(u1, v1).dy)
      ..lineTo(at(u0, v1).dx, at(u0, v1).dy)
      ..close();
    final wall = Color.lerp(Palette.light(color), Palette.ink, shade)!;
    c.drawPath(quad(a, b, 0, height), _p(wall));
    c.drawPath(
      quad(a, b, 0, height),
      _p(Palette.ink.withValues(alpha: 0.55))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    c.drawPath(
      quad(a, b, height - 4, height),
      _p(Color.lerp(wall, Palette.ink, 0.35)!),
    );
    final glass = _p(const Color(0xFFEAF7FF));
    final frame = _p(Color.lerp(wall, Palette.ink, 0.3)!);
    // Windows on upper floors, centered in each tile-wide bay.
    for (var u = a + 0.25; u + 0.5 <= b; u += 1) {
      for (var v = 24.0; v + 10 < height - 6; v += 16) {
        c.drawPath(quad(u - 0.04, u + 0.54, v - 1, v + 11), frame);
        c.drawPath(quad(u, u + 0.5, v, v + 10), glass);
      }
    }
    if (door) {
      final mid = (a + b) / 2;
      c.drawPath(quad(mid - 0.3, mid + 0.3, 0, 18), frame);
      c.drawPath(
        quad(mid - 0.24, mid + 0.24, 0, 16),
        _p(const Color(0xFF9C7457)),
      );
    }
    if (awning) {
      for (var k = 0; k < 6; k++) {
        final u0 = a + (b - a) * k / 6, u1 = a + (b - a) * (k + 1) / 6;
        c.drawPath(
          quad(u0, u1, 19, 24),
          _p(k.isEven ? Palette.coral : const Color(0xFFFFFFFF)),
        );
      }
    }
  }

  /// Draws [prop] with its tile center at the canvas origin.
  void _paintProp(Canvas c, _Prop prop) {
    const x = 0.0, y = 0.0;
    switch (prop) {
      case _Prop.tree:
        c.drawOval(
          Rect.fromCenter(center: Offset(x, y), width: 16, height: 6),
          _p(FlatShadow.color),
        );
        c.drawRect(
          Rect.fromLTWH(x - 2, y - 12, 4, 12),
          _p(const Color(0xFF9C7457)),
        );
        c.drawCircle(Offset(x, y - 22), 11, _p(Palette.leaf));
        c.drawCircle(Offset(x - 5, y - 26), 7, _p(Palette.light(Palette.leaf)));
        c.drawCircle(
          Offset(x + 4, y - 16),
          6,
          _p(Palette.inkFor(Palette.leaf)),
        );
      case _Prop.fountain:
        c.drawOval(
          Rect.fromCenter(center: Offset(x, y), width: 26, height: 13),
          _p(const Color(0xFFD6CFC7)),
        );
        c.drawOval(
          Rect.fromCenter(center: Offset(x, y), width: 20, height: 9),
          _p(Palette.sky),
        );
        c.drawRect(
          Rect.fromLTWH(x - 1.5, y - 12, 3, 12),
          _p(const Color(0xFFD6CFC7)),
        );
        for (var k = 0; k < 5; k++) {
          final phase = (_time * 1.5 + k / 5) % 1;
          final a = k / 5 * 2 * pi;
          final dx = cos(a) * 8 * phase;
          final dy = -14 + 24 * phase * phase - 10 * phase;
          c.drawRect(
            Rect.fromLTWH(
              (x + dx).roundToDouble(),
              (y + dy).roundToDouble(),
              1,
              2,
            ),
            _p(const Color(0xFFDDF4FF)),
          );
        }
      case _Prop.bench:
        c.drawRect(
          Rect.fromLTWH(x - 9, y - 6, 18, 3),
          _p(const Color(0xFFC99A6E)),
        );
        c.drawRect(
          Rect.fromLTWH(x - 9, y - 11, 18, 3),
          _p(const Color(0xFFB0835A)),
        );
        c.drawRect(Rect.fromLTWH(x - 8, y - 3, 2, 4), _p(Palette.ink));
        c.drawRect(Rect.fromLTWH(x + 6, y - 3, 2, 4), _p(Palette.ink));
      case _Prop.lamp:
        c.drawRect(Rect.fromLTWH(x - 1, y - 30, 2, 30), _p(Palette.ink));
        c.drawRect(Rect.fromLTWH(x - 3, y - 34, 6, 5), _p(Palette.lemon));
        c.drawCircle(
          Offset(x, y - 32),
          8 + sin(_time * 2) * 0.8,
          _p(Palette.lemon.withValues(alpha: 0.25)),
        );
      case _Prop.flowers:
        for (var k = 0; k < 7; k++) {
          final fx = x + ((k * 37) % 15) - 7, fy = y + ((k * 23) % 7) - 3;
          c.drawRect(
            Rect.fromLTWH(fx, fy - 2, 1, 3),
            _p(Palette.inkFor(Palette.leaf)),
          );
          c.drawRect(
            Rect.fromLTWH(fx - 1, fy - 4, 3, 2),
            _p(Palette.accents[k % Palette.accents.length]),
          );
        }
    }
  }

  /// Draws [w] with its feet at the canvas origin.
  void _paintWalker(Canvas c, Walker w) {
    final sitting = w.state == WalkerState.sitting;
    const feet = Offset.zero;
    final greeting = w.state == WalkerState.greeting;
    final chatting = w.state == WalkerState.chatting;
    final looking = w.state == WalkerState.looking;
    final moving = w.state == WalkerState.walking && w.from != w.to;
    final (di, dj) = w.heading;
    final towardViewer = di > 0 || dj > 0;
    var right = di > 0 || dj < 0;
    // Looking around: turn the other way halfway through.
    if (looking && w.stateTime > AnimalCityScene.lookSeconds / 2) {
      right = !right;
    }
    // Villager-local clock, slowed by the scene tempo.
    final t = (_time + w.phase) * AnimalCityScene.tempo;
    final tilt = switch (w.state) {
      WalkerState.chatting => 0.14 * sin(t * 2.4),
      WalkerState.looking || WalkerState.sitting => 0.1 * sin(t * 0.9),
      _ => 0.0,
    };
    const hgt = AnimalCityScene.villagerH;
    paintVillager(
      c,
      w.kind,
      feet,
      hgt,
      VillagerPose(
        walkPhase: w.walkPhase,
        moving: moving,
        wave: w.wave,
        talk:
            w.talk *
            (0.5 + 0.5 * sin(_time * 20 * AnimalCityScene.tempo)).abs(),
        facingRight: right,
        facingViewer: greeting || sitting || chatting || towardViewer,
        blink: w.blinkLeft > 0,
        breathe: sin(t * 2),
        headTilt: tilt,
        sitting: sitting,
        item: _items[w.kind] ?? VillagerItem.none,
      ),
      time: t,
    );
    final above = feet + const Offset(10, -hgt - 8);
    if (greeting && w.stateTime < AnimalCityScene.greetSeconds - 0.3) {
      _emoteBubble(c, above, Emote.heart);
    } else if (w.emote != null) {
      _emoteBubble(c, above, w.emote!);
    }
  }

  /// A tiny speech bubble with a pixel icon inside.
  void _emoteBubble(Canvas c, Offset at, Emote e) {
    final x = at.dx.roundToDouble(), y = at.dy.roundToDouble();
    final ink = _p(Palette.ink);
    c.drawRect(Rect.fromLTWH(x - 7, y - 7, 15, 11), ink);
    c.drawRect(Rect.fromLTWH(x - 6, y - 6, 13, 9), _p(const Color(0xFFFFFFFF)));
    c.drawRect(Rect.fromLTWH(x - 4, y + 4, 2, 2), ink);
    void px(double dx, double dy, double w, double h, Color color) =>
        c.drawRect(Rect.fromLTWH(x + dx, y + dy, w, h), _p(color));
    switch (e) {
      case Emote.heart:
        px(-3, -4, 2, 2, Palette.coral);
        px(1, -4, 2, 2, Palette.coral);
        px(-3, -3, 6, 2, Palette.coral);
        px(-2, -1, 4, 1, Palette.coral);
        px(-1, 0, 2, 1, Palette.coral);
      case Emote.note:
        px(1, -5, 1, 5, Palette.lilac);
        px(-2, -1, 3, 2, Palette.lilac);
        px(2, -5, 2, 1, Palette.lilac);
        px(3, -4, 1, 1, Palette.lilac);
      case Emote.star:
        px(-1, -5, 2, 6, Palette.sun);
        px(-4, -3, 8, 2, Palette.sun);
        px(-3, 0, 2, 1, Palette.sun);
        px(1, 0, 2, 1, Palette.sun);
      case Emote.dots:
        for (final dx in [-4.0, -1.0, 2.0]) {
          px(dx, -2, 2, 2, Palette.ink);
        }
    }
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
