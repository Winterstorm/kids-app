import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../screens/free_play_screen.dart';
import '../skins/app_skin.dart';
import 'city/animal_city_scene.dart';
import 'field/field_scene.dart';
import 'instruments/instruments_scene.dart';
import 'mesh/mesh_scene.dart';
import 'synth/continuous_synth_scene.dart';

/// One entry of the scene menu.
class SceneInfo {
  const SceneInfo(this.id, this.title, this.color, this.icon, this.builder);
  final String id;
  final String title;
  final Color color;
  final IconData icon;
  final Widget Function(AppSkin skin) builder;
}

final List<SceneInfo> sceneCatalog = [
  SceneInfo(
    'free_play',
    'Juego libre',
    const Color(0xFFFFB5A7),
    Icons.touch_app_rounded,
    (skin) => FreePlayScreen(key: ValueKey(skin.id), skin: skin),
  ),
  SceneInfo(
    'field',
    'El Campo',
    const Color(0xFFB8E0A8),
    Icons.grass_rounded,
    (_) => const FieldScene(),
  ),
  SceneInfo(
    'mesh',
    'Malla',
    const Color(0xFFA8D8EA),
    Icons.grid_on_rounded,
    (_) => const MeshScene(),
  ),
  SceneInfo(
    'synth',
    'Música continua',
    const Color(0xFFCDB4DB),
    Icons.graphic_eq_rounded,
    (_) => const ContinuousSynthScene(),
  ),
  SceneInfo(
    'instruments',
    'Instrumentos',
    const Color(0xFFFFD6A5),
    Icons.music_note_rounded,
    (_) => const InstrumentsScene(),
  ),
  SceneInfo(
    'city',
    'Ciudad',
    const Color(0xFFFDFFB6),
    Icons.location_city_rounded,
    (_) => const AnimalCityScene(),
  ),
];

/// Owns the menu and the active scene. Leaving a scene requires holding the top-left
/// corner for [exitHold], which a one-year-old is very unlikely to do by accident.
class SceneManager extends StatefulWidget {
  const SceneManager({super.key, required this.initialSkin});

  final AppSkin initialSkin;

  static const exitHold = Duration(seconds: 3);
  static const cornerSize = 96.0;

  @override
  State<SceneManager> createState() => _SceneManagerState();
}

class _SceneManagerState extends State<SceneManager> {
  SceneInfo? _active;
  late AppSkin _skin = widget.initialSkin;

  void _open(SceneInfo scene) {
    HapticFeedback.mediumImpact();
    setState(() => _active = scene);
  }

  void _exit() {
    HapticFeedback.heavyImpact();
    setState(() => _active = null);
  }

  void _nextSkin() {
    final all = AppSkins.all;
    setState(() => _skin = all[(all.indexOf(_skin) + 1) % all.length]);
  }

  @override
  Widget build(BuildContext context) {
    final active = _active;
    return PopScope(
      canPop: false,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        child: active == null
            ? SceneMenu(
                key: const ValueKey('menu'),
                skin: _skin,
                onOpen: _open,
                onNextSkin: _nextSkin,
              )
            : ProtectedExit(
                key: ValueKey(active.id),
                onExit: _exit,
                child: active.builder(_skin),
              ),
      ),
    );
  }
}

/// Grid of big scene buttons.
class SceneMenu extends StatelessWidget {
  const SceneMenu({
    super.key,
    required this.skin,
    required this.onOpen,
    required this.onNextSkin,
  });

  final AppSkin skin;
  final ValueChanged<SceneInfo> onOpen;
  final VoidCallback onNextSkin;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFFFFF8F0),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final landscape = box.maxWidth > box.maxHeight;
            final columns = landscape ? 3 : 2;
            final rows = (sceneCatalog.length / columns).ceil();
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  for (var r = 0; r < rows; r++)
                    Expanded(
                      child: Row(
                        children: [
                          for (var c = 0; c < columns; c++)
                            Expanded(
                              child: r * columns + c < sceneCatalog.length
                                  ? _SceneButton(
                                      scene: sceneCatalog[r * columns + c],
                                      onTap: onOpen,
                                      skinLabel: r * columns + c == 0
                                          ? skin.id
                                          : null,
                                      onSkinTap: onNextSkin,
                                    )
                                  : const SizedBox(),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SceneButton extends StatelessWidget {
  const _SceneButton({
    required this.scene,
    required this.onTap,
    this.skinLabel,
    this.onSkinTap,
  });

  final SceneInfo scene;
  final ValueChanged<SceneInfo> onTap;

  /// Only for the free-play scene: current skin, tap to cycle.
  final String? skinLabel;
  final VoidCallback? onSkinTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Material(
        color: scene.color,
        borderRadius: BorderRadius.circular(32),
        child: InkWell(
          borderRadius: BorderRadius.circular(32),
          onTap: () => onTap(scene),
          child: Stack(
            children: [
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(scene.icon, size: 72, color: Colors.white),
                    const SizedBox(height: 8),
                    Text(
                      scene.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF5A5A6E),
                      ),
                    ),
                  ],
                ),
              ),
              if (skinLabel != null)
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: ActionChip(
                    label: Text('Estilo: $skinLabel'),
                    onPressed: onSkinTap,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Wraps a scene and calls [onExit] when the top-left corner (just below the safe area,
/// since iOS swallows long presses on the status bar) is held for [SceneManager.exitHold].
/// A ring fills while holding so an adult knows it is working.
class ProtectedExit extends StatefulWidget {
  const ProtectedExit({super.key, required this.onExit, required this.child});

  final VoidCallback onExit;
  final Widget child;

  @override
  State<ProtectedExit> createState() => _ProtectedExitState();
}

class _ProtectedExitState extends State<ProtectedExit>
    with SingleTickerProviderStateMixin {
  late final AnimationController _hold = AnimationController(
    vsync: this,
    duration: SceneManager.exitHold,
  )..addStatusListener(_onStatus);
  int? _pointer;

  Rect _corner(BuildContext context) {
    final inset = MediaQuery.viewPaddingOf(context);
    return Rect.fromLTWH(
      inset.left,
      inset.top,
      SceneManager.cornerSize,
      SceneManager.cornerSize,
    );
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _pointer = null;
      widget.onExit();
    }
  }

  void _down(PointerDownEvent e) {
    if (_pointer != null || !_corner(context).contains(e.localPosition)) return;
    _pointer = e.pointer;
    _hold.forward(from: 0);
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer == _pointer && !_corner(context).contains(e.localPosition)) {
      _cancel(e);
    }
  }

  void _cancel(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _hold.reset();
  }

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final corner = _corner(context);
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _cancel,
      onPointerCancel: _cancel,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          Positioned.fromRect(
            rect: corner,
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _hold,
                builder: (context, _) => _hold.value == 0
                    ? const SizedBox()
                    : Center(
                        child: SizedBox(
                          width: 56,
                          height: 56,
                          child: CircularProgressIndicator(
                            // Stay invisible for the first second to avoid teasing kids.
                            value: ((_hold.value - 0.33) / 0.67).clamp(0, 1),
                            strokeWidth: 6,
                            color: Colors.white70,
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
