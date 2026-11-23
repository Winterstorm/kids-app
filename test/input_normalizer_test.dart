import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kids_app/input/input_normalizer.dart';

class Recorder with SceneInput {
  final events = <String>[];
  TouchPoint? lastDrag;

  @override
  void onTap(TouchPoint p) => events.add('tap');
  @override
  void onDragStart(TouchPoint p) => events.add('dragStart');
  @override
  void onDragUpdate(TouchPoint p) => lastDrag = p;
  @override
  void onDragEnd(TouchPoint p) => events.add('dragEnd');
  @override
  void onPalm(PalmEvent palm) => events.add('palm:${palm.pointerIds.length}');
}

Future<Recorder> pump(WidgetTester tester, {Duration? holdAsTap}) async {
  final rec = Recorder();
  await tester.pumpWidget(
    InputNormalizer(
      handler: rec,
      holdAsTap: holdAsTap,
      child: const SizedBox.expand(),
    ),
  );
  return rec;
}

void main() {
  testWidgets('a short still touch is a tap', (tester) async {
    final rec = await pump(tester);
    await tester.tapAt(const Offset(100, 100));
    expect(rec.events, ['tap']);
  });

  testWidgets('a finger held still taps before release', (tester) async {
    final rec = await pump(
      tester,
      holdAsTap: const Duration(milliseconds: 150),
    );
    final g = await tester.startGesture(const Offset(100, 100));
    await tester.pump(const Duration(milliseconds: 200));
    expect(rec.events, ['tap']);
    await g.up();
    expect(rec.events, ['tap']);
  });

  testWidgets('moving past the slop is a drag with velocity', (tester) async {
    final rec = await pump(tester);
    final g = await tester.startGesture(const Offset(100, 100));
    for (var i = 1; i <= 5; i++) {
      await g.moveBy(
        const Offset(20, 0),
        timeStamp: Duration(milliseconds: 16 * i),
      );
    }
    await g.up();
    expect(rec.events, ['dragStart', 'dragEnd']);
    expect(rec.lastDrag!.velocity.dx, greaterThan(0));
  });

  testWidgets('three fingers landing together are one palm and no taps', (
    tester,
  ) async {
    final rec = await pump(tester);
    final gs = [
      for (var i = 0; i < 3; i++)
        await tester.startGesture(Offset(100.0 + i * 30, 200), pointer: i + 1),
    ];
    for (final g in gs) {
      await g.up();
    }
    expect(rec.events, ['palm:3']);
  });

  testWidgets('fingers landing far apart in time stay separate taps', (
    tester,
  ) async {
    final rec = await pump(tester);
    final a = await tester.startGesture(const Offset(100, 100), pointer: 1);
    await tester.pump(const Duration(milliseconds: 300));
    final b = await tester.startGesture(const Offset(300, 100), pointer: 2);
    await a.up();
    await b.up();
    expect(rec.events, ['tap', 'tap']);
  });
}
