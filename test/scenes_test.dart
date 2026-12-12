import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kids_app/design/tokens.dart';
import 'package:kids_app/scenes/bubbles/bubbles_scene.dart';
import 'package:kids_app/scenes/city/animal_city_scene.dart';
import 'package:kids_app/scenes/common/things.dart';
import 'package:kids_app/scenes/learn/counting_scene.dart';
import 'package:kids_app/scenes/learn/hide_and_seek_scene.dart';
import 'package:kids_app/scenes/learn/what_is_this_scene.dart';
import 'package:kids_app/scenes/learn/where_is_scene.dart';
import 'package:kids_app/scenes/speech/sound_world_scene.dart';
import 'package:kids_app/scenes/speech/who_says_scene.dart';
import 'package:kids_app/scenes/instruments/instruments_scene.dart';
import 'package:kids_app/scenes/scene_manager.dart';
import 'package:kids_app/scenes/slime/slime_scene.dart';
import 'package:kids_app/scenes/synth/continuous_synth_scene.dart';
import 'package:kids_app/screens/free_play_screen.dart';
import 'package:kids_app/skins/app_skin.dart';

Future<void> drag(WidgetTester tester, Offset from, Offset by) async {
  final g = await tester.startGesture(from);
  for (var i = 1; i <= 8; i++) {
    await g.moveBy(by / 8);
    await tester.pump(const Duration(milliseconds: 16));
  }
  await g.up();
}

Future<void> palm(WidgetTester tester, Offset at) async {
  final gs = [
    for (var i = 0; i < 3; i++)
      await tester.startGesture(at + Offset(i * 25.0, 0), pointer: 50 + i),
  ];
  await tester.pump(const Duration(milliseconds: 50));
  for (final g in gs) {
    await g.up();
  }
}

void main() {
  testWidgets('every scene survives taps, drags and palms', (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    for (final scene in sceneCatalog) {
      await tester.pumpWidget(
        MaterialApp(home: scene.builder!(AppSkins.all.first)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(const Offset(120, 500));
      await tester.pump(const Duration(milliseconds: 200));
      await drag(tester, const Offset(60, 300), const Offset(240, 160));
      await palm(tester, const Offset(150, 400));
      await tester.pump(const Duration(seconds: 3));
      expect(tester.takeException(), isNull, reason: scene.id);
      // Let one-shot timers finish before swapping scenes.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }
  });

  Future<void> openFreePlay(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(home: SceneManager(initialSkin: AppSkins.all.first)),
    );
    await tester.tap(find.byKey(const ValueKey('menu-free_play')));
    await tester.pumpAndSettle();
    expect(find.byType(FreePlayScreen), findsOneWidget);
  }

  Offset homeButton(WidgetTester tester) =>
      tester.getCenter(find.byKey(const ValueKey('home-button')));

  testWidgets('menu shows every scene with an animated preview', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: SceneManager(initialSkin: AppSkins.all.first)),
    );
    for (final scene in sceneCatalog) {
      expect(find.byKey(ValueKey('menu-${scene.id}')), findsOneWidget);
      expect(find.bySemanticsLabel(scene.title), findsOneWidget);
    }
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the arrow slides to the next group, one page per tap', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: SceneManager(initialSkin: AppSkins.all.first)),
    );
    expect(find.byKey(const ValueKey('menu-prev')), findsOneWidget);
    // A child hammering the arrow still moves a single page.
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byKey(const ValueKey('menu-next')));
      await tester.pump(const Duration(milliseconds: 60));
    }
    await tester.pump(const Duration(seconds: 1));
    final speech = sceneGroups[1].scenes.first;
    expect(find.byKey(ValueKey('menu-${speech.id}')), findsOneWidget);
    expect(find.byKey(const ValueKey('menu-free_play')), findsNothing);

    // Scenes still being made wobble but do not open.
    await tester.tap(find.byKey(ValueKey('menu-${speech.id}')));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(SceneMenu), findsOneWidget);
    expect(find.byType(SceneChrome), findsNothing);

    await tester.tap(find.byKey(const ValueKey('menu-prev')));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    expect(find.byKey(const ValueKey('menu-free_play')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('touching an object names it twice, then the set changes', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: WhatIsThisScene(random: Random(3))),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final state = tester.state<WhatIsThisSceneState>(
      find.byType(WhatIsThisScene),
    );
    final first = state.slots.map((s) => s.thing).toList();
    final target = state.slots.firstWhere((s) => s.thing != Thing.pato);
    await tester.tapAt(target.center);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(state.spoken, [target.thing.word, target.thing.phrase]);

    // After enough namings the objects leave and a different set comes in.
    for (var n = 1; n < WhatIsThisScene.namingsPerSet; n++) {
      await tester.tapAt(state.slots.first.center);
      for (var i = 0; i < 50; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final second = state.slots.map((s) => s.thing).toList();
    expect(second.where(first.contains).length, lessThanOrEqualTo(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('sound world names an object with its first syllable', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: SoundWorldScene(random: Random(1))),
    );
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final state = tester.state<SoundWorldSceneState>(
      find.byType(SoundWorldScene),
    );
    final pelota = state.slots.firstWhere((s) => s.thing == Thing.pelota);
    await tester.tapAt(pelota.center);
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(state.spoken, ['word_pelota', 'syl_pe', 'syl_pe', 'soft_pelota']);

    state.spoken.clear();
    await tester.tapAt(state.buddyCenter);
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(state.spoken, ['syl_pa', 'syl_pa', 'syl_pa']);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'who says: the other animal introduces itself, the right one is named',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: WhoSaysScene(random: Random(4))),
      );
      for (var i = 0; i < 70; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      final state = tester.state<WhoSaysSceneState>(find.byType(WhoSaysScene));
      final target = state.target!;
      expect(state.spoken, ['ask_${target.name}']);
      final other = state.animals.firstWhere((a) => a.kind != target);
      await tester.tapAt(other.bounds.center);
      for (var i = 0; i < 70; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(state.spoken.skip(1), [
        'this_${other.kind.name}',
        'ask_${target.name}',
      ]);
      final right = state.animals.firstWhere((a) => a.kind == target);
      await tester.tapAt(right.bounds.center);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(state.spoken.last, 'found_${target.name}');
      // Then a new pair comes in with a different question.
      for (var i = 0; i < 160; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(state.target, isNot(target));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'hide and seek: empty spots wobble, the right one finds the duck',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: HideAndSeekScene(random: Random(2))),
      );
      for (var i = 0; i < 90; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      final state = tester.state<HideAndSeekSceneState>(
        find.byType(HideAndSeekScene),
      );
      expect(state.phase, HidePhase.hidden);
      expect(state.spoken, ['hide_go', 'hide_where']);
      final empty = HidingSpot.values.firstWhere((s) => s != state.spot);
      await tester.tapAt(state.spotRects[empty]!.center);
      await tester.pump(const Duration(milliseconds: 500));
      expect(state.phase, HidePhase.hidden);
      final spot = state.spot;
      await tester.tapAt(state.spotRects[spot]!.center);
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(state.phase, HidePhase.found);
      expect(state.spoken.last, spot.foundLine);
      // The duck comes back out and hides somewhere else.
      for (var i = 0; i < 160; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(state.phase, HidePhase.hidden);
      expect(state.spot, isNot(spot));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('counting: each duckling gets the next number, then the total', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: CountingScene(random: Random(3))),
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final state = tester.state<CountingSceneState>(find.byType(CountingScene));
    expect(state.phase, CountPhase.counting);
    final n = state.ducks.length;
    // Touch them right to left: numbers follow touch order, not position.
    for (final d in state.ducks.reversed.toList()) {
      await tester.tapAt(d.center);
      await tester.pump(const Duration(milliseconds: 300));
      // A second touch on a counted duckling does not count again.
      await tester.tapAt(d.center);
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(
      [for (final d in state.ducks.reversed) d.number],
      [for (var i = 1; i <= n; i++) i],
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(state.spoken, [for (var i = 1; i <= n; i++) 'num_$i', 'total_$n']);
    // Then they leave and a group of another size comes in.
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(state.phase, CountPhase.counting);
    expect(state.ducks.length, isNot(n));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'where is: the other object introduces itself, the right one answers',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: WhereIsScene(random: Random(6))),
      );
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      final state = tester.state<WhereIsSceneState>(find.byType(WhereIsScene));
      final target = state.target!;
      expect(state.spoken, ['where_${target.name}']);
      final other = state.slots.firstWhere((s) => s.thing != target);
      await tester.tapAt(other.center);
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(state.spoken.skip(1), [
        'is_${other.thing.name}',
        'where_${target.name}',
      ]);
      final right = state.slots.firstWhere((s) => s.thing == target);
      await tester.tapAt(right.center);
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(state.spoken.last, 'here_${target.name}');
      for (var i = 0; i < 120; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(state.target, isNot(target));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a tap on the house button returns to the menu', (tester) async {
    await openFreePlay(tester);
    await tester.tapAt(homeButton(tester));
    // The menu previews animate forever, so pump a fixed time instead of settling.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(SceneMenu), findsOneWidget);
    expect(find.byType(FreePlayScreen), findsNothing);
  });

  testWidgets('a drag starting on the house button does not leave', (
    tester,
  ) async {
    await openFreePlay(tester);
    await tester.dragFrom(homeButton(tester), const Offset(200, 150));
    await tester.pumpAndSettle();
    expect(find.byType(FreePlayScreen), findsOneWidget);
  });

  testWidgets('the house button ignores taps while another finger is down', (
    tester,
  ) async {
    await openFreePlay(tester);
    final other = await tester.startGesture(const Offset(300, 400), pointer: 7);
    await tester.tapAt(homeButton(tester), pointer: 8);
    await other.up();
    await tester.pumpAndSettle();
    expect(find.byType(FreePlayScreen), findsOneWidget);
  });

  testWidgets('a second finger landing cancels a house button press', (
    tester,
  ) async {
    await openFreePlay(tester);
    final press = await tester.startGesture(homeButton(tester), pointer: 1);
    final other = await tester.startGesture(const Offset(300, 400), pointer: 2);
    await press.up();
    await other.up();
    await tester.pumpAndSettle();
    expect(find.byType(FreePlayScreen), findsOneWidget);
  });

  testWidgets('a long resting press on the house button does not leave', (
    tester,
  ) async {
    await openFreePlay(tester);
    final press = await tester.startGesture(homeButton(tester));
    await tester.pump(const Duration(seconds: 2));
    await press.up(timeStamp: const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.byType(FreePlayScreen), findsOneWidget);
  });

  testWidgets('the slime face dodges a finger and comes back home', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: SlimeScene()));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final state = tester.state<SlimeSceneState>(find.byType(SlimeScene));
    final home = state.facePosition!;
    final g = await tester.startGesture(home + const Offset(30, 20));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect((state.facePosition! - home).distance, greaterThan(60));
    expect(state.faceShown, greaterThan(0.5), reason: 'dodges, not hides');
    await g.up();
    for (var i = 0; i < 150; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect((state.facePosition! - home).distance, lessThan(8));
    expect(state.faceShown, greaterThan(0.9));
  });

  testWidgets('a finger parts the slime and the gap closes after release', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: SlimeScene()));
    await tester.pump();
    final state = tester.state<SlimeSceneState>(find.byType(SlimeScene));
    const spot = Offset(196, 426); // middle of the blob
    expect(state.heightAt(spot), greaterThan(0.9));

    final g = await tester.startGesture(spot - const Offset(0, 80));
    // Slide down and stop exactly on the measured spot.
    for (var i = 1; i <= 8; i++) {
      await g.moveBy(
        const Offset(0, 10),
        timeStamp: Duration(milliseconds: 16 * i),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(state.heightAt(spot), lessThan(0.3), reason: 'gap under the finger');
    await g.up();
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 25));
    }
    expect(state.heightAt(spot), greaterThan(0.75), reason: 'gap closed again');
    expect(tester.takeException(), isNull);
  });

  testWidgets('city villagers wander without sharing a tile', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: AnimalCityScene(random: Random(1))),
    );
    final state = tester.state<AnimalCitySceneState>(
      find.byType(AnimalCityScene),
    );
    for (var f = 0; f < 600; f++) {
      await tester.pump(const Duration(milliseconds: 50));
      final claimed = <(int, int)>[];
      for (final w in state.walkers) {
        claimed.add(w.from);
        if (w.to != w.from) claimed.add(w.to);
      }
      expect(claimed.toSet().length, claimed.length, reason: 'frame $f');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('villagers sit on the bench and stop to chat', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: AnimalCityScene(random: Random(1))),
    );
    final state = tester.state<AnimalCitySceneState>(
      find.byType(AnimalCityScene),
    );
    final seen = <WalkerState>{};
    for (var f = 0; f < 2400; f++) {
      await tester.pump(const Duration(milliseconds: 50));
      seen.addAll(state.walkers.map((w) => w.state));
    }
    expect(seen, containsAll([WalkerState.sitting, WalkerState.chatting]));
    expect(tester.takeException(), isNull);
  });

  testWidgets('bubbles hidden behind the hills cannot be popped', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: BubblesScene(random: Random(1))));
    await tester.pump(const Duration(milliseconds: 50));
    final state = tester.state<BubblesSceneState>(find.byType(BubblesScene));
    // A bubble sitting low, fully behind the front hills (bottom of the screen).
    const spot = Offset(196, 830);
    final hidden = Bubble(spot, 40, 0, 0, Palette.sky);
    state.bubbles.add(hidden);
    final before = state.popped;
    await tester.tapAt(spot);
    await tester.pump();
    expect(state.popped, before);
    expect(state.bubbles.contains(hidden), isTrue);
  });

  testWidgets('touching the sun wakes it up', (tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: BubblesScene(random: Random(1))));
    await tester.pump(const Duration(milliseconds: 50));
    final state = tester.state<BubblesSceneState>(find.byType(BubblesScene));
    expect(state.sunAwake, isFalse);
    final before = state.popped;
    await tester.tapAt(const Offset(393 * 0.8, 852 * 0.12));
    await tester.pump();
    expect(state.sunAwake, isTrue);
    expect(state.popped, before);
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(state.sunAwake, isFalse);
  });

  testWidgets('bubbles keep rising and pop when touched', (tester) async {
    await tester.pumpWidget(MaterialApp(home: BubblesScene(random: Random(1))));
    final state = tester.state<BubblesSceneState>(find.byType(BubblesScene));
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(state.bubbles, isNotEmpty);
    final screen = tester.getRect(find.byType(BubblesScene)).deflate(40);
    // A bubble on screen and not hidden behind the hills.
    final spot = state.bubbles
        .lastWhere(
          (b) =>
              screen.contains(b.position) && state.bubbleAt(b.position) != null,
        )
        .position;
    // Where bubbles overlap, the top-most one under the finger is the one that pops.
    final target = state.bubbleAt(spot)!;
    final before = state.popped;
    await tester.tapAt(spot);
    await tester.pump();
    expect(state.popped, before + 1);
    expect(state.bubbles.contains(target), isFalse);
    expect(state.bubbles.length, lessThanOrEqualTo(BubblesScene.maxBubbles));
  });

  test('synth pitch rises left to right and leans on the scale', () {
    final left = ContinuousSynthScene.speedFor(0);
    final right = ContinuousSynthScene.speedFor(1);
    expect(left, closeTo(1, 1e-9));
    expect(right, closeTo(4, 1e-9));
    // Halfway between two scale steps gets pulled toward one of them.
    final x = 3 / 24; // 3 semitones: between degree 2 and 4
    final semis = 12 * (ContinuousSynthScene.speedFor(x).log2());
    expect((semis - 3).abs(), greaterThan(0.5));
    expect(
      ContinuousSynthScene.cutoffFor(0),
      greaterThan(ContinuousSynthScene.cutoffFor(1)),
    );
  });

  testWidgets('sliding from one instrument to another plays each once', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: InstrumentsScene()));
    await tester.pump();
    final state = tester.state<InstrumentsSceneState>(
      find.byType(InstrumentsScene),
    );
    final from = state.centerOf(InstrumentKind.marimba);
    final to = state.centerOf(InstrumentKind.drum);
    final g = await tester.startGesture(from);
    for (var i = 1; i <= 20; i++) {
      await g.moveTo(
        Offset.lerp(from, to, i / 20)!,
        timeStamp: Duration(milliseconds: 30 * i),
      );
      await tester.pump(const Duration(milliseconds: 30));
    }
    await g.up();
    final hits = state.hitCounts;
    expect(hits[InstrumentKind.marimba.index], 1);
    expect(hits[InstrumentKind.drum.index], 1);
    expect(hits.reduce((a, b) => a + b), 2);
  });

  testWidgets('sliding over the guitar strums several strings', (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: InstrumentsScene()));
    await tester.pump();
    final state = tester.state<InstrumentsSceneState>(
      find.byType(InstrumentsScene),
    );
    final c = state.centerOf(InstrumentKind.guitar);
    final g = await tester.startGesture(c - const Offset(0, 50));
    for (var i = 1; i <= 10; i++) {
      await g.moveBy(
        const Offset(0, 10),
        timeStamp: Duration(milliseconds: 20 * i),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await g.up();
    // One hit on touch plus one per ~26 px of travel.
    expect(
      state.hitCounts[InstrumentKind.guitar.index],
      greaterThanOrEqualTo(4),
    );
  });

  testWidgets('touching a walker makes it greet and then walk again', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(home: AnimalCityScene(random: Random(1))),
    );
    await tester.pump(const Duration(milliseconds: 16));
    final state = tester.state<AnimalCitySceneState>(
      find.byType(AnimalCityScene),
    );
    final w = state.walkers.first;
    expect(w.bounds.isEmpty, isFalse);
    await tester.tapAt(w.bounds.center);
    await tester.pump(const Duration(milliseconds: 16));
    expect(w.state, WalkerState.greeting);
    final cell = w.cell;
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(w.cell, cell); // stopped while greeting
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(w.state, WalkerState.walking);
  });
}

extension on double {
  double log2() => (this == 0) ? 0 : (log(this) / ln2);
}
