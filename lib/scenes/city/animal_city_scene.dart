import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../audio/audio_engine.dart';
import '../../input/input_normalizer.dart';
import '../common/fx.dart';
import '../common/villagers.dart';

enum WalkerState { walking, greeting }

typedef Tile = (int, int);

/// One villager strolling tile to tile across the plaza.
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

  /// Seconds until this villager says its sound (staggers group greetings).
  double? voiceIn;

  /// Hit area in screen (logical) pixels, refreshed every frame.
  Rect bounds = Rect.zero;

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

/// La Ciudad de los Animalitos: an isometric pixel-art plaza (one room-like block of
/// town seen from above) where chibi animal villagers stroll tile to tile. Touching one
/// makes it stop, face the child, wave and say its sound, then walk on. Swipes leave
/// pixel hearts and stars; a palm makes everyone nearby greet together.
class AnimalCityScene extends StatefulWidget {
  const AnimalCityScene({super.key, this.random});

  final Random? random;

  static const greetSeconds = 2.4;

  /// Extra hit margin around each villager, in logical px.
  static const hitSlop = 28.0;

  /// Tiles per second.
  static const walkSpeed = 0.9;

  static const mapSize = 7;
  static const tileW = 28.0, tileH = 14.0;
  static const wallH = 58.0;

  /// Villager height in art pixels.
  static const villagerH = 46.0;

  @override
  State<AnimalCityScene> createState() => AnimalCitySceneState();
}

enum _Prop { fountain, tree, bench, lamp, flowers }

class AnimalCitySceneState extends State<AnimalCityScene>
    with TickerProviderStateMixin, SceneTicker, SceneInput {
  late final Random _random = widget.random ?? Random();
  final _engine = AudioEngine.instance;

  static const Map<Tile, _Prop> _props = {
    (3, 3): _Prop.fountain,
    (5, 1): _Prop.tree,
    (1, 4): _Prop.tree,
    (4, 5): _Prop.bench,
    (1, 1): _Prop.lamp,
    (6, 5): _Prop.flowers,
  };

  late final List<Walker> walkers = [
    Walker(AnimalKind.dog, (0, 3)),
    Walker(AnimalKind.cat, (5, 3)),
    Walker(AnimalKind.duck, (3, 0)),
    Walker(AnimalKind.bird, (3, 6)),
    Walker(AnimalKind.cow, (6, 2)),
  ];
  final List<_Bit> _bits = [];
  final Map<AnimalKind, String> _lastVoice = {};
  double _time = 0;
  double _lastBit = 0;

  /// Logical px per art pixel, and the art-space origin (top corner of tile 0,0).
  double _px = 2;
  Offset _origin = Offset.zero;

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
    w.stateTime += dt;
    final greeting = w.state == WalkerState.greeting;
    if (greeting && w.stateTime > AnimalCityScene.greetSeconds) {
      w.state = WalkerState.walking;
      w.stateTime = 0;
    }
    if (w.state == WalkerState.walking) {
      if (w.from == w.to) {
        w.idle -= dt;
        if (w.idle <= 0) _chooseNext(w);
      } else {
        w.progress += AnimalCityScene.walkSpeed * dt;
        w.walkPhase += dt * 9;
        if (w.progress >= 1) {
          w.from = w.to;
          w.progress = 0;
          _chooseNext(w);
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
          volume: 0.55,
          // Gentle pitch variants so it never sounds identical twice.
          speed: 0.94 + _random.nextDouble() * 0.12,
          pan: (w.cell.dx - w.cell.dy) / AnimalCityScene.mapSize,
        );
      }
    }
  }

  bool _free(Tile t, Walker self) {
    const n = AnimalCityScene.mapSize;
    if (t.$1 < 0 || t.$2 < 0 || t.$1 >= n || t.$2 >= n) return false;
    if (_props.containsKey(t)) return false;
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

  void _greet(Walker w, {double delay = 0}) {
    if (w.state == WalkerState.greeting && w.stateTime < 0.6) return;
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
              ? const Color(0xFFFF8FA3)
              : pastel[_random.nextInt(pastel.length)],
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

  void _paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    const n = AnimalCityScene.mapSize;
    const worldW = n * AnimalCityScene.tileW;
    const worldH = AnimalCityScene.wallH + 10 + n * AnimalCityScene.tileH + 8;
    _px = min(size.width / (worldW + 12), size.height / (worldH + 40));
    final artW = (size.width / _px).ceil();
    final artH = (size.height / _px).ceil();
    _origin = Offset(
      (artW / 2).floorToDouble(),
      ((artH - worldH) / 2 + AnimalCityScene.wallH + 10).floorToDouble(),
    );

    final recorder = ui.PictureRecorder();
    final art = Canvas(recorder);
    _paintWorld(art, artW.toDouble(), artH.toDouble());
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
  }

  void _paintWorld(Canvas c, double w, double h) {
    const n = AnimalCityScene.mapSize;
    c.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFBFE9FF), Color(0xFFE6DEFF)],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );
    _paintClouds(c, w);
    _paintWalls(c);

    // Floor slab sides (the room "floats" like a diorama).
    const slab = 6.0;
    final left = Path()
      ..moveTo(_iso(0, n.toDouble()).dx, _iso(0, n.toDouble()).dy)
      ..lineTo(
        _iso(n.toDouble(), n.toDouble()).dx,
        _iso(n.toDouble(), n.toDouble()).dy,
      )
      ..lineTo(
        _iso(n.toDouble(), n.toDouble()).dx,
        _iso(n.toDouble(), n.toDouble()).dy + slab,
      )
      ..lineTo(_iso(0, n.toDouble()).dx, _iso(0, n.toDouble()).dy + slab)
      ..close();
    c.drawPath(left, _p(const Color(0xFFB59C86)));
    final right = Path()
      ..moveTo(_iso(n.toDouble(), 0).dx, _iso(n.toDouble(), 0).dy)
      ..lineTo(
        _iso(n.toDouble(), n.toDouble()).dx,
        _iso(n.toDouble(), n.toDouble()).dy,
      )
      ..lineTo(
        _iso(n.toDouble(), n.toDouble()).dx,
        _iso(n.toDouble(), n.toDouble()).dy + slab,
      )
      ..lineTo(_iso(n.toDouble(), 0).dx, _iso(n.toDouble(), 0).dy + slab)
      ..close();
    c.drawPath(right, _p(const Color(0xFF9C8470)));

    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        final path = i == 3 || j == 3;
        final color = path
            ? const Color(0xFFE3CFB4)
            : (i + j).isEven
            ? const Color(0xFFCDEBC0)
            : const Color(0xFFBFE3B0);
        _tile(c, i, j, color);
      }
    }

    // Depth-sorted props and villagers.
    final items = <(double, void Function())>[
      for (final e in _props.entries)
        (e.key.$1 + e.key.$2 + 1.0, () => _paintProp(c, e.key, e.value)),
      for (final wk in walkers)
        (wk.cell.dx + wk.cell.dy, () => _paintWalker(c, wk)),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    for (final item in items) {
      item.$2();
    }

    for (final b in _bits) {
      final fade = 1 - b.age / _Bit.life;
      final paint = _p(b.color.withValues(alpha: fade));
      final x = b.pos.dx.roundToDouble(), y = b.pos.dy.roundToDouble();
      if (b.heart) {
        for (final r in const [
          Rect.fromLTWH(-2, -1, 2, 2),
          Rect.fromLTWH(1, -1, 2, 2),
          Rect.fromLTWH(-2, 0, 5, 2),
          Rect.fromLTWH(-1, 2, 3, 1),
          Rect.fromLTWH(0, 3, 1, 1),
        ]) {
          c.drawRect(r.shift(Offset(x, y)), paint);
        }
      } else {
        c.drawRect(Rect.fromLTWH(x - 1, y - 2, 1, 5), paint);
        c.drawRect(Rect.fromLTWH(x - 3, y, 5, 1), paint);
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
    final grout = _p(Color.lerp(color, const Color(0xFF6B6470), 0.15)!)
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

  /// Two back walls of building facades rising from the far floor edges.
  void _paintWalls(Canvas c) {
    // (from, to, height, color, door, awning) in tile units along each edge.
    const leftWall = [
      (0.0, 2.0, 50.0, Color(0xFFB5EAD7), false, false),
      (2.0, 4.5, 58.0, Color(0xFFC7B6E3), true, false),
      (4.5, 7.0, 44.0, Color(0xFFFFD3B4), false, false),
    ];
    const rightWall = [
      (0.0, 2.5, 58.0, Color(0xFFA9D6F5), true, true),
      (2.5, 5.0, 46.0, Color(0xFFFDF1A6), false, false),
      (5.0, 7.0, 52.0, Color(0xFFFFB7C5), false, false),
    ];
    for (final (a, b, hgt, color, door, awning) in leftWall) {
      _facade(
        c,
        (u, v) => _iso(0, u) - Offset(0, v),
        a,
        b,
        hgt,
        color,
        door,
        awning,
        shade: 0.08,
      );
    }
    for (final (a, b, hgt, color, door, awning) in rightWall) {
      _facade(
        c,
        (u, v) => _iso(u, 0) - Offset(0, v),
        a,
        b,
        hgt,
        color,
        door,
        awning,
        shade: 0,
      );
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
    final wall = Color.lerp(color, const Color(0xFF000000), shade)!;
    c.drawPath(quad(a, b, 0, height), _p(wall));
    c.drawPath(
      quad(a, b, height - 4, height),
      _p(Color.lerp(wall, const Color(0xFF6B6470), 0.35)!),
    );
    final glass = _p(const Color(0xFFEAF7FF));
    final frame = _p(Color.lerp(wall, const Color(0xFF6B6470), 0.3)!);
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
          _p(k.isEven ? const Color(0xFFFF8FA3) : const Color(0xFFFFFFFF)),
        );
      }
    }
  }

  void _paintProp(Canvas c, Tile t, _Prop prop) {
    final ctr = _iso(t.$1 + 0.5, t.$2 + 0.5);
    final x = ctr.dx.roundToDouble(), y = ctr.dy.roundToDouble();
    switch (prop) {
      case _Prop.tree:
        c.drawOval(
          Rect.fromCenter(center: Offset(x, y), width: 16, height: 6),
          _p(const Color(0x33000000)),
        );
        c.drawRect(
          Rect.fromLTWH(x - 2, y - 12, 4, 12),
          _p(const Color(0xFF9C7457)),
        );
        c.drawCircle(Offset(x, y - 22), 11, _p(const Color(0xFF7CC08E)));
        c.drawCircle(Offset(x - 5, y - 26), 7, _p(const Color(0xFF94D3A2)));
        c.drawCircle(Offset(x + 4, y - 16), 6, _p(const Color(0xFF6AAE7C)));
      case _Prop.fountain:
        c.drawOval(
          Rect.fromCenter(center: Offset(x, y), width: 26, height: 13),
          _p(const Color(0xFFD6CFC7)),
        );
        c.drawOval(
          Rect.fromCenter(center: Offset(x, y), width: 20, height: 9),
          _p(const Color(0xFF9BD8F2)),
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
        c.drawRect(
          Rect.fromLTWH(x - 8, y - 3, 2, 4),
          _p(const Color(0xFF6B6470)),
        );
        c.drawRect(
          Rect.fromLTWH(x + 6, y - 3, 2, 4),
          _p(const Color(0xFF6B6470)),
        );
      case _Prop.lamp:
        c.drawRect(
          Rect.fromLTWH(x - 1, y - 30, 2, 30),
          _p(const Color(0xFF6B6470)),
        );
        c.drawRect(
          Rect.fromLTWH(x - 3, y - 34, 6, 5),
          _p(const Color(0xFFFFE49A)),
        );
        c.drawCircle(
          Offset(x, y - 32),
          8 + sin(_time * 2) * 0.8,
          _p(const Color(0x33FFE49A)),
        );
      case _Prop.flowers:
        for (var k = 0; k < 7; k++) {
          final fx = x + ((k * 37) % 15) - 7, fy = y + ((k * 23) % 7) - 3;
          c.drawRect(
            Rect.fromLTWH(fx, fy - 2, 1, 3),
            _p(const Color(0xFF6AAE7C)),
          );
          c.drawRect(
            Rect.fromLTWH(fx - 1, fy - 4, 3, 2),
            _p(pastel[k % pastel.length]),
          );
        }
    }
  }

  void _paintWalker(Canvas c, Walker w) {
    final cell = w.cell;
    final feet = _iso(cell.dx, cell.dy);
    final greeting = w.state == WalkerState.greeting;
    final (di, dj) = w.heading;
    final towardViewer = di > 0 || dj > 0;
    final right = di > 0 || dj < 0;
    const hgt = AnimalCityScene.villagerH;
    paintVillager(
      c,
      w.kind,
      Offset(feet.dx.roundToDouble(), feet.dy.roundToDouble()),
      hgt,
      VillagerPose(
        walkPhase: greeting ? 0 : w.walkPhase,
        wave: w.wave,
        talk: w.talk * (0.5 + 0.5 * sin(_time * 20)).abs(),
        facingRight: right,
        facingViewer: greeting || towardViewer,
      ),
      time: _time,
    );
    if (greeting && w.stateTime < AnimalCityScene.greetSeconds - 0.3) {
      _speechHeart(c, feet + const Offset(10, -hgt - 6));
    }
    w.bounds = Rect.fromLTRB(
      (feet.dx - hgt * 0.38) * _px,
      (feet.dy - hgt * 1.02) * _px,
      (feet.dx + hgt * 0.38) * _px,
      (feet.dy + 2) * _px,
    );
  }

  void _speechHeart(Canvas c, Offset at) {
    final x = at.dx.roundToDouble(), y = at.dy.roundToDouble();
    final ink = _p(const Color(0xFF6B6470));
    c.drawRect(Rect.fromLTWH(x - 7, y - 7, 15, 11), ink);
    c.drawRect(Rect.fromLTWH(x - 6, y - 6, 13, 9), _p(const Color(0xFFFFFFFF)));
    c.drawRect(Rect.fromLTWH(x - 4, y + 4, 2, 2), ink);
    final heart = _p(const Color(0xFFFF8FA3));
    c.drawRect(Rect.fromLTWH(x - 3, y - 4, 2, 2), heart);
    c.drawRect(Rect.fromLTWH(x + 1, y - 4, 2, 2), heart);
    c.drawRect(Rect.fromLTWH(x - 3, y - 3, 6, 2), heart);
    c.drawRect(Rect.fromLTWH(x - 2, y - 1, 4, 1), heart);
    c.drawRect(Rect.fromLTWH(x - 1, y, 2, 1), heart);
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
