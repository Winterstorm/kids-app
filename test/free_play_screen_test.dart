import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kids_app/audio/sound_pool.dart';
import 'package:kids_app/screens/free_play_screen.dart';
import 'package:kids_app/skins/app_skin.dart';
import 'package:kids_app/widgets/shape_burst.dart';
import 'package:kids_app/widgets/trail_particle.dart';

class FakeNotePlayer implements NotePlayer {
  final List<int> played = [];

  @override
  Future<void> init() async {}

  bool looping = false;
  int loopStarts = 0;
  int loopStops = 0;

  @override
  void play(int note) => played.add(note);

  @override
  void startLoop() {
    // Mirrors the NotePlayer contract: starting while already looping is a no-op.
    if (looping) return;
    looping = true;
    loopStarts++;
  }

  @override
  void stopLoop() {
    if (!looping) return;
    looping = false;
    loopStops++;
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  late FakeNotePlayer player;

  Future<void> pump(
    WidgetTester tester, {
    AppSkin? skin,
    VoidCallback? onNextSkin,
  }) async {
    player = FakeNotePlayer();
    await tester.pumpWidget(
      MaterialApp(
        home: FreePlayScreen(
          skin: skin ?? AppSkins.all.first,
          onNextSkin: onNextSkin,
          player: player,
          random: Random(1),
        ),
      ),
    );
  }

  testWidgets('a tap spawns one burst and plays a note', (tester) async {
    await pump(tester);
    await tester.tapAt(const Offset(10, 300));
    await tester.pump();

    expect(find.byType(ShapeBurst), findsOneWidget);
    expect(player.played, [0]); // left edge -> lowest note
  });

  testWidgets('right side plays a higher note', (tester) async {
    await pump(tester);
    final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
    await tester.tapAt(Offset(width - 5, 300));
    await tester.pump();

    expect(player.played.single, NotePlayer.noteCount - 1);
  });

  testWidgets('bursts disappear after their animation', (tester) async {
    await pump(tester);
    await tester.tapAt(const Offset(200, 300));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    expect(find.byType(ShapeBurst), findsNothing);
  });

  testWidgets('live bursts are capped', (tester) async {
    await pump(tester);
    for (var i = 0; i < FreePlayScreen.maxBursts + 10; i++) {
      await tester.tapAt(Offset(80.0 + i * 5, 300));
      await tester.pump(const Duration(milliseconds: 10));
    }

    expect(find.byType(ShapeBurst), findsNWidgets(FreePlayScreen.maxBursts));
  });

  testWidgets(
    'holding the top-left corner switches skin; a quick tap does not',
    (tester) async {
      var switches = 0;
      await pump(tester, onNextSkin: () => switches++);

      await tester.tapAt(const Offset(10, 10));
      await tester.pump(
        FreePlayScreen.skinSwitchHold + const Duration(milliseconds: 100),
      );
      expect(switches, 0);

      final gesture = await tester.startGesture(const Offset(10, 10));
      await tester.pump(
        FreePlayScreen.skinSwitchHold + const Duration(milliseconds: 100),
      );
      await gesture.up();
      expect(switches, 1);
    },
  );

  testWidgets('dragging leaves a trail with a looping sound and no sprite', (
    tester,
  ) async {
    await pump(tester);

    final gesture = await tester.startGesture(const Offset(40, 400));
    // Move right away, like a swipe: well past the tap slop before the hold delay.
    for (var x = 70.0; x < 600; x += 30) {
      await gesture.moveTo(Offset(x, 400));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(player.loopStarts, 1);
    expect(player.loopStops, 0);

    await gesture.up();
    await tester.pump();

    expect(find.byType(TrailParticle), findsWidgets);
    expect(find.byType(ShapeBurst), findsNothing);
    expect(player.played, isEmpty);
    expect(player.loopStops, 1);

    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(TrailParticle), findsNothing);
  });

  testWidgets('a finger held still shows its sprite before release', (
    tester,
  ) async {
    await pump(tester);

    final gesture = await tester.startGesture(const Offset(200, 300));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(ShapeBurst), findsNothing);

    await tester.pump(FreePlayScreen.holdDelay);
    expect(find.byType(ShapeBurst), findsOneWidget);

    // Moving afterwards turns it into a drag, but no second sprite appears.
    await gesture.moveTo(const Offset(300, 300));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(find.byType(ShapeBurst), findsOneWidget);
    expect(player.played.length, 1);
  });

  testWidgets('the loop keeps playing while another finger still drags', (
    tester,
  ) async {
    await pump(tester);

    final a = await tester.startGesture(const Offset(100, 300), pointer: 1);
    final b = await tester.startGesture(const Offset(100, 500), pointer: 2);
    await a.moveTo(const Offset(200, 300));
    await b.moveTo(const Offset(200, 500));
    await tester.pump();
    expect(player.loopStarts, 1);

    await a.up();
    await tester.pump();
    expect(player.loopStops, 0);

    await b.up();
    await tester.pump();
    expect(player.loopStops, 1);
  });

  testWidgets('trail particles are capped', (tester) async {
    await pump(tester);
    final gesture = await tester.startGesture(const Offset(150, 100));
    for (var i = 0; i < FreePlayScreen.maxParticles + 20; i++) {
      await gesture.moveTo(Offset(150, 100 + (i.isEven ? 0 : 40)));
      await tester.pump(const Duration(milliseconds: 5));
    }
    await gesture.up();

    expect(
      find.byType(TrailParticle),
      findsNWidgets(FreePlayScreen.maxParticles),
    );
  });

  for (final skin in AppSkins.all) {
    testWidgets('skin "${skin.id}" paints background, sprites and trails', (
      tester,
    ) async {
      await pump(tester, skin: skin);
      await tester.pumpWidget(
        MaterialApp(
          home: Stack(
            children: [
              Positioned.fill(
                child: Builder(builder: (c) => skin.buildBackground(c, 0)),
              ),
              for (var v = 0; v < skin.spriteCount; v++)
                Positioned(
                  left: v * 60.0,
                  top: 0,
                  width: 150,
                  height: 150,
                  child: skin.buildSprite(v, v * 31),
                ),
              for (var v = 0; v < skin.trailCount; v++)
                Positioned(
                  left: v * 50.0,
                  top: 200,
                  width: 40,
                  height: 40,
                  child: skin.buildTrail(v, v * 13),
                ),
            ],
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
