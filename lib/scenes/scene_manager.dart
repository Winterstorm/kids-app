import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../audio/audio_engine.dart';
import '../screens/free_play_screen.dart';
import '../skins/app_skin.dart';
import '../design/tokens.dart';
import 'bubbles/bubbles_scene.dart';
import 'city/animal_city_scene.dart';
import 'instruments/instruments_scene.dart';
import 'learn/counting_scene.dart';
import 'learn/hide_and_seek_scene.dart';
import 'learn/what_is_this_scene.dart';
import 'learn/where_is_scene.dart';
import 'menu_icons.dart';
import 'slime/slime_scene.dart';
import 'speech/sound_world_scene.dart';
import 'speech/who_says_scene.dart';
import 'synth/continuous_synth_scene.dart';

/// One entry of the scene menu. A scene without a [builder] is a placeholder for one
/// still being made: its icon is shown (an egg that has not hatched yet) but it does not
/// open.
class SceneInfo {
  const SceneInfo(this.id, this.title, [this.builder]);
  final String id;
  final String title;
  final Widget Function(AppSkin skin)? builder;

  bool get ready => builder != null;
}

/// A page of the menu: up to six scenes in their own little world.
class SceneGroup {
  const SceneGroup(this.id, this.title, this.world, this.scenes);
  final String id;
  final String title;
  final MenuWorld world;
  final List<SceneInfo> scenes;
}

/// Group 1: sensory play (touch and action).
final List<SceneInfo> sceneCatalog = [
  SceneInfo(
    'free_play',
    'Juego libre',
    (skin) => FreePlayScreen(key: ValueKey(skin.id), skin: skin),
  ),
  SceneInfo('bubbles', 'Burbujas', (_) => const BubblesScene()),
  SceneInfo('slime', 'Slime', (_) => const SlimeScene()),
  SceneInfo('synth', 'Música continua', (_) => const ContinuousSynthScene()),
  SceneInfo('instruments', 'Instrumentos', (_) => const InstrumentsScene()),
  SceneInfo('city', 'Ciudad', (_) => const AnimalCityScene()),
];

/// The menu pages, in order. Groups 2 and 3 are planned in docs/plan-etapa-2.md.
final List<SceneGroup> sceneGroups = [
  SceneGroup('sensory', 'Sensorial', MenuWorld.meadow, sceneCatalog),
  SceneGroup('speech', 'Habla y sonidos', MenuWorld.dusk, [
    const SceneInfo('speech_song', 'Canción con pausa'),
    const SceneInfo('speech_turns', 'Mi turno, tu turno'),
    SceneInfo(
      'speech_sound_world',
      'El mundo de un sonido',
      (_) => const SoundWorldScene(),
    ),
    const SceneInfo('speech_syllables', 'Sílabas que juegan'),
    SceneInfo(
      'speech_who_says',
      '¿Quién dice muu?',
      (_) => const WhoSaysScene(),
    ),
    const SceneInfo('speech_voice', 'La voz mueve cosas'),
  ]),
  SceneGroup('learning', 'Palabras, números y lógica', MenuWorld.daylight, [
    SceneInfo('learn_what', '¿Qué es esto?', (_) => const WhatIsThisScene()),
    SceneInfo('learn_where', '¿Dónde está?', (_) => const WhereIsScene()),
    SceneInfo('learn_hide', 'Escondidas', (_) => const HideAndSeekScene()),
    SceneInfo('learn_count', 'Uno, dos, tres', (_) => const CountingScene()),
    const SceneInfo('learn_pairs', 'Cada uno con su pareja'),
    const SceneInfo('learn_sort', 'A ordenar'),
  ]),
];

/// Owns the menu and the active scene. The menu is child-facing (each button shows a
/// moving preview of its scene), so any scene can be left with the visible home button;
/// leaving the app itself is guarded by the OS (Guided Access / screen pinning).
class SceneManager extends StatefulWidget {
  const SceneManager({super.key, required this.initialSkin});

  final AppSkin initialSkin;

  @override
  State<SceneManager> createState() => _SceneManagerState();
}

class _SceneManagerState extends State<SceneManager> {
  SceneInfo? _active;

  void _open(SceneInfo scene) {
    if (!scene.ready) return;
    HapticFeedback.mediumImpact();
    setState(() => _active = scene);
  }

  void _home() {
    HapticFeedback.mediumImpact();
    setState(() => _active = null);
  }

  @override
  Widget build(BuildContext context) {
    final active = _active;
    return PopScope(
      canPop: false,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        child: active == null
            ? SceneMenu(key: const ValueKey('menu'), onOpen: _open)
            : SceneChrome(
                key: ValueKey(active.id),
                onHome: _home,
                child: active.builder!(widget.initialSkin),
              ),
      ),
    );
  }
}

/// The scene menu: one page per [SceneGroup], each with its icons scattered along a
/// winding path. Pages slide sideways (arrows or a swipe) and the path and landscape run
/// on continuously from one world into the next.
class SceneMenu extends StatefulWidget {
  const SceneMenu({super.key, required this.onOpen});

  final ValueChanged<SceneInfo> onOpen;

  @override
  State<SceneMenu> createState() => _SceneMenuState();
}

class _SceneMenuState extends State<SceneMenu>
    with SingleTickerProviderStateMixin {
  /// Shared clock for all previews (wraps every minute).
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(minutes: 1),
  )..repeat();

  final PageController _pages = PageController();

  /// Page the menu is on or sliding to; drives the arrows and dots.
  int _page = 0;
  bool _sliding = false;

  /// Hand-placed spots (fractions of the icon area) along a winding path, so icons look
  /// loosely scattered but stay balanced and well apart. One per scene, in order.
  static const _portrait = [
    Offset(0.28, 0.12),
    Offset(0.73, 0.26),
    Offset(0.27, 0.42),
    Offset(0.72, 0.57),
    Offset(0.29, 0.73),
    Offset(0.72, 0.88),
  ];
  static const _landscape = [
    Offset(0.1, 0.32),
    Offset(0.26, 0.72),
    Offset(0.42, 0.3),
    Offset(0.58, 0.71),
    Offset(0.74, 0.32),
    Offset(0.9, 0.7),
  ];

  /// Small fixed tilts so the arrangement feels hand-made.
  static const _tilts = [-0.06, 0.05, -0.03, 0.06, -0.05, 0.04];

  /// Height of the strip at the bottom that holds the arrows and page dots.
  static const _navHeight = 76.0;

  /// Spots for [page]. In portrait every other page runs bottom to top, mirrored, so the
  /// path leaves one page and enters the next at the same height.
  static List<Offset> _spots(int page, bool landscape) {
    if (landscape) return _landscape;
    if (page.isEven) return _portrait;
    return [for (final o in _portrait.reversed) Offset(1 - o.dx, o.dy)];
  }

  /// Gentle background music while the menu is shown.
  Voice? _music;
  static const _musicVolume = 0.35;

  @override
  void initState() {
    super.initState();
    final engine = AudioEngine.instance;
    engine.whenReady.then((_) {
      if (!mounted || _music != null) return;
      _music = engine.loop(
        'menu_music',
        volume: _musicVolume,
        fadeIn: const Duration(seconds: 2),
      );
    });
  }

  void _stopMusic() {
    final music = _music;
    if (music == null) return;
    AudioEngine.instance.release(
      music,
      fadeOut: const Duration(milliseconds: 500),
    );
    _music = null;
  }

  void _open(SceneInfo scene) {
    if (!scene.ready) return;
    _stopMusic();
    widget.onOpen(scene);
  }

  /// Slides one page over. Taps during a slide are ignored, so a child hammering the
  /// arrow moves one world at a time instead of racing to the end.
  Future<void> _slide(int delta) async {
    final target = _page + delta;
    if (_sliding || target < 0 || target >= sceneGroups.length) return;
    HapticFeedback.selectionClick();
    setState(() {
      _sliding = true;
      _page = target;
    });
    await _pages.animateToPage(
      target,
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeInOutCubic,
    );
    if (mounted) setState(() => _sliding = false);
  }

  @override
  void dispose() {
    _stopMusic();
    _clock.dispose();
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Palette.paper,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final width = box.maxWidth;
            final area = Size(width, box.maxHeight - _navHeight);
            final landscape = area.width > area.height;
            final side = landscape
                ? min(area.height * 0.46, area.width * 0.18)
                : min(area.width * 0.52, area.height * 0.2);
            Offset at(int page, Offset f) =>
                Offset(f.dx * area.width, f.dy * area.height);
            // Icon centers across the whole strip of pages, for the backdrop.
            final centers = [
              for (var g = 0; g < sceneGroups.length; g++)
                for (final (i, f) in _spots(g, landscape).indexed)
                  if (i < sceneGroups[g].scenes.length)
                    at(g, f) + Offset(g * width, 0),
            ];
            return Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: MenuBackdropPainter(
                      clock: _clock,
                      scroll: _pages,
                      pageWidth: width,
                      worlds: [for (final g in sceneGroups) g.world],
                      centers: centers,
                      iconSize: side,
                      bobPhase: (i) => (i % 6) * 1.3,
                    ),
                  ),
                ),
                const PaperGrain(),
                PageView(
                  controller: _pages,
                  onPageChanged: (p) {
                    if (!_sliding) setState(() => _page = p);
                  },
                  children: [
                    for (var g = 0; g < sceneGroups.length; g++)
                      Stack(
                        children: [
                          for (final (i, scene)
                              in sceneGroups[g].scenes.indexed)
                            Positioned(
                              left:
                                  at(g, _spots(g, landscape)[i]).dx - side / 2,
                              top: at(g, _spots(g, landscape)[i]).dy - side / 2,
                              width: side,
                              height: side,
                              child: _MenuIcon(
                                key: ValueKey('menu-${scene.id}'),
                                scene: scene,
                                tint: sceneGroups[g].world.accent,
                                clock: _clock,
                                tilt: _tilts[i % _tilts.length],
                                bobPhase: i * 1.3,
                                onTap: () => _open(scene),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: _navHeight,
                  child: _MenuNav(
                    page: _page,
                    count: sceneGroups.length,
                    onPrev: () => _slide(-1),
                    onNext: () => _slide(1),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Bottom strip: a round arrow on each side (hidden where there is nowhere to go) and a
/// dot per page in between.
class _MenuNav extends StatelessWidget {
  const _MenuNav({
    required this.page,
    required this.count,
    required this.onPrev,
    required this.onNext,
  });

  final int page;
  final int count;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    Widget arrow(bool next, bool visible) => AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: const Duration(milliseconds: 250),
      child: IgnorePointer(
        ignoring: !visible,
        child: _ArrowButton(
          key: ValueKey(next ? 'menu-next' : 'menu-prev'),
          next: next,
          onTap: next ? onNext : onPrev,
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          arrow(false, page > 0),
          const Spacer(),
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              margin: const EdgeInsets.symmetric(horizontal: 5),
              width: i == page ? 22 : 12,
              height: 12,
              decoration: BoxDecoration(
                color: i == page
                    ? Palette.inkFor(Palette.sun)
                    : Palette.ink.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          const Spacer(),
          arrow(true, page < count - 1),
        ],
      ),
    );
  }
}

/// Big, round, child-facing arrow that squashes when pressed and nudges sideways now
/// and then to invite a tap.
class _ArrowButton extends StatefulWidget {
  const _ArrowButton({super.key, required this.next, required this.onTap});

  final bool next;
  final VoidCallback onTap;

  @override
  State<_ArrowButton> createState() => _ArrowButtonState();
}

class _ArrowButtonState extends State<_ArrowButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _nudge = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  )..repeat();
  bool _pressed = false;

  @override
  void dispose() {
    _nudge.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.next ? 'Siguiente grupo' : 'Grupo anterior',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: SizedBox(
          width: 64,
          height: 64,
          child: AnimatedScale(
            scale: _pressed ? 0.85 : 1,
            duration: const Duration(milliseconds: 90),
            child: AnimatedBuilder(
              animation: _nudge,
              builder: (context, child) {
                // Two little hops toward the arrow's direction, then a rest.
                final v = _nudge.value;
                final hop = v < 0.25 ? sin(v / 0.25 * 2 * pi).abs() : 0.0;
                return Transform.translate(
                  offset: Offset((widget.next ? 1 : -1) * hop * 6, 0),
                  child: child,
                );
              },
              child: CustomPaint(painter: MenuArrowPainter(next: widget.next)),
            ),
          ),
        ),
      ),
    );
  }
}

/// A free-standing animated scene icon (no card, no label) that floats gently and
/// squashes when pressed. Its whole square is the touch target.
class _MenuIcon extends StatefulWidget {
  const _MenuIcon({
    super.key,
    required this.scene,
    required this.tint,
    required this.clock,
    required this.tilt,
    required this.bobPhase,
    required this.onTap,
  });

  final SceneInfo scene;

  /// Color of the world the icon lives in (used by placeholder eggs).
  final Color tint;
  final Animation<double> clock;
  final double tilt;
  final double bobPhase;
  final VoidCallback onTap;

  @override
  State<_MenuIcon> createState() => _MenuIconState();
}

class _MenuIconState extends State<_MenuIcon>
    with SingleTickerProviderStateMixin {
  bool _pressed = false;

  /// A placeholder that is tapped wobbles: "not ready yet".
  late final AnimationController _wobble = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  void _press(bool down) => setState(() => _pressed = down);

  void _tap() {
    if (!widget.scene.ready) {
      HapticFeedback.lightImpact();
      _wobble.forward(from: 0);
    }
    widget.onTap();
  }

  @override
  void dispose() {
    _wobble.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.scene.title,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _press(true),
        onTapCancel: () => _press(false),
        onTapUp: (_) => _press(false),
        onTap: _tap,
        child: AnimatedScale(
          scale: _pressed ? 0.88 : 1,
          duration: const Duration(milliseconds: 100),
          child: AnimatedBuilder(
            animation: Listenable.merge([widget.clock, _wobble]),
            builder: (context, child) {
              final t = widget.clock.value * 60;
              final w = _wobble.value;
              final wobble = sin(w * pi * 5) * (1 - w) * 0.25;
              return Transform.translate(
                offset: Offset(0, sin(t * 1.1 + widget.bobPhase) * 4),
                child: Transform.rotate(
                  angle: widget.tilt + wobble,
                  child: child,
                ),
              );
            },
            child: CustomPaint(
              painter: SceneIconPainter(
                widget.scene.ready ? widget.scene.id : 'egg',
                widget.clock,
                tint: widget.tint,
              ),
              size: Size.infinite,
            ),
          ),
        ),
      ),
    );
  }
}

/// Wraps a scene with a house-shaped home button in the top-left corner.
///
/// The button is meant to be understood by the child, but it must not fire by accident
/// during play, so it only reacts to a clean single-finger tap that starts on it:
/// drags passing over it, palms (wide contacts) and multi-finger smashes are ignored.
class SceneChrome extends StatefulWidget {
  const SceneChrome({super.key, required this.onHome, required this.child});

  final VoidCallback onHome;
  final Widget child;

  static const buttonSize = 64.0;

  /// Movement that turns a press into a drag (and cancels it).
  static const slop = 24.0;

  /// Presses longer than this are treated as resting hands, not taps.
  static const maxPress = Duration(milliseconds: 1200);

  /// Contact radius at which a touch counts as a palm.
  static const palmRadius = 42.0;

  @override
  State<SceneChrome> createState() => _SceneChromeState();
}

class _SceneChromeState extends State<SceneChrome> {
  final Set<int> _active = {};
  int? _candidate;
  Offset _downAt = Offset.zero;
  Duration _downTime = Duration.zero;
  bool _pressed = false;

  void _cancel() {
    _candidate = null;
    if (_pressed) setState(() => _pressed = false);
  }

  void _buttonDown(PointerDownEvent e) {
    // Runs before the root listener sees this pointer, so _active holds only the others.
    if (_active.isNotEmpty || e.radiusMajor >= SceneChrome.palmRadius) return;
    _candidate = e.pointer;
    _downAt = e.position;
    _downTime = e.timeStamp;
    setState(() => _pressed = true);
  }

  void _buttonMove(PointerMoveEvent e) {
    if (e.pointer == _candidate &&
        (e.position - _downAt).distance > SceneChrome.slop) {
      _cancel();
    }
  }

  void _buttonUp(PointerUpEvent e) {
    if (e.pointer != _candidate) return;
    final quick = e.timeStamp - _downTime <= SceneChrome.maxPress;
    _cancel();
    if (quick) widget.onHome();
  }

  void _rootDown(PointerDownEvent e) {
    if (_candidate != null && e.pointer != _candidate) _cancel();
    _active.add(e.pointer);
  }

  void _rootEnd(PointerEvent e) {
    _active.remove(e.pointer);
    if (e is PointerCancelEvent && e.pointer == _candidate) _cancel();
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewPaddingOf(context);
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _rootDown,
      onPointerUp: _rootEnd,
      onPointerCancel: _rootEnd,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          // Shared paper texture unifies every scene (see docs/visual-guide.md).
          const PaperGrain(),
          Positioned(
            left: inset.left + 12,
            top: inset.top + 12,
            width: SceneChrome.buttonSize,
            height: SceneChrome.buttonSize,
            child: Listener(
              // Opaque: touches on the button never reach the scene underneath.
              behavior: HitTestBehavior.opaque,
              onPointerDown: _buttonDown,
              onPointerMove: _buttonMove,
              onPointerUp: _buttonUp,
              child: AnimatedScale(
                scale: _pressed ? 0.88 : 1,
                duration: const Duration(milliseconds: 90),
                child: const HomeButtonFace(key: ValueKey('home-button')),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
