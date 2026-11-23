import 'dart:math';

import 'package:flutter/widgets.dart';

import 'classic/classic_skin.dart';
import 'meadow/meadow_skin.dart';

/// A visual flavor for the play screen: background plus the sprites that pop on tap.
///
/// Skins only own visuals. Input, sound and animation timing live in the screen,
/// so a new skin is just a new subclass registered in [AppSkins.all].
abstract class AppSkin {
  const AppSkin();

  /// Stable identifier, used with `--dart-define=SKIN=<id>`.
  String get id;

  /// Number of distinct sprites this skin can spawn.
  int get spriteCount;

  /// Full-screen background. [tapCount] lets a skin react slowly to play.
  Widget buildBackground(BuildContext context, int tapCount);

  /// The sprite for [variant] (0..spriteCount-1). [seed] drives per-instance randomness
  /// such as color choice or hand-drawn jitter, so a sprite looks stable while animating.
  Widget buildSprite(int variant, int seed);

  /// Precomputes expensive drawing work so the first taps are smooth. Optional.
  void warmUp() {}

  /// Sprite edge length in logical pixels.
  double spriteSize(Random random) => 120 + random.nextDouble() * 60;

  /// Number of distinct small particles left behind while dragging.
  int get trailCount;

  /// A small particle for the drag trail. Same [seed] contract as [buildSprite].
  Widget buildTrail(int variant, int seed);

  /// Trail particle edge length in logical pixels.
  double trailSize(Random random) => 34 + random.nextDouble() * 18;
}

class AppSkins {
  static const List<AppSkin> all = [MeadowSkin(), ClassicSkin()];

  static AppSkin byId(String id) =>
      all.firstWhere((s) => s.id == id, orElse: () => all.first);
}
