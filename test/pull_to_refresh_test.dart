import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift/logic/cubits/theme/theme_cubit.dart';
import 'package:rift/presentation/common/refresh/pull_to_refresh.dart';

/// A phone's refresh (#35): a list is pulled down from its top, and a
/// conversation, which starts from its newest message, up from its bottom.
void main() {
  late int calls;
  setUp(() => calls = 0);

  Future<void> pump(
    WidgetTester tester, {
    int rows = 40,
    bool reverse = false,
    bool enabled = true,
    Object? place,
    Future<void>? answer,
    double width = 400,
    TargetPlatform platform = TargetPlatform.android,
  }) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 800);
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: platform, extensions: [ThemeState()]),
        home: Scaffold(
          body: PullToRefresh(
            enabled: enabled,
            place: place,
            onRefresh: () {
              calls++;
              return answer ?? Future.value();
            },
            child: ListView.builder(
              reverse: reverse,
              physics: PullToRefresh.physics,
              itemCount: rows,
              itemBuilder: (_, i) => SizedBox(height: 40, child: Text('$i')),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> drag(WidgetTester tester, double dy) async {
    await tester.timedDrag(
      find.byType(ListView),
      Offset(0, dy),
      const Duration(milliseconds: 300),
    );
    await tester.pumpAndSettle();
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    final by = platform.name;
    testWidgets('a list pulled down from its top refreshes ($by)', (t) async {
      await pump(t, platform: platform);
      await drag(t, 300);
      expect(calls, 1);
    });

    testWidgets('one that fits on screen can be pulled too ($by)', (t) async {
      await pump(t, rows: 3, platform: platform);
      await drag(t, 300);
      expect(calls, 1);
    });

    testWidgets('a conversation is pulled up, and not down ($by)', (t) async {
      await pump(t, reverse: true, platform: platform);
      await drag(t, -300);
      expect(calls, 1);
      await drag(t, 300);
      expect(calls, 1);
    });
  }

  testWidgets('a short pull does nothing', (tester) async {
    await pump(tester);
    await drag(tester, PullToRefresh.trigger / 2);
    expect(calls, 0);
  });

  testWidgets('pulled and pushed back is a change of mind', (tester) async {
    await pump(tester);
    final finger = await tester.startGesture(
      tester.getCenter(find.byType(ListView)),
    );
    for (var i = 0; i < 10; i++) {
      await finger.moveBy(const Offset(0, 20));
    }
    for (var i = 0; i < 10; i++) {
      await finger.moveBy(const Offset(0, -20));
    }
    await finger.up();
    await tester.pumpAndSettle();
    expect(calls, 0);
  });

  testWidgets('scrolling back to the top is not a pull', (tester) async {
    await pump(tester);
    await drag(tester, -200);
    await drag(tester, 500);
    expect(calls, 0);
  });

  testWidgets('nothing on a wide window, or while turned off', (tester) async {
    await pump(tester, width: 1300);
    await drag(tester, 300);
    await pump(tester, enabled: false);
    await drag(tester, 300);
    expect(calls, 0);
  });

  // The arrow itself: the box it slides out of stays where it is.
  double out(WidgetTester tester) =>
      tester.getTopLeft(find.byIcon(Icons.refresh)).dy;

  testWidgets('a pull turned off midway leaves no arrow behind', (
    tester,
  ) async {
    await pump(tester);
    final hidden = out(tester);
    final finger = await tester.startGesture(
      tester.getCenter(find.byType(ListView)),
    );
    for (var i = 0; i < 4; i++) {
      await finger.moveBy(const Offset(0, 20));
    }
    await tester.pump();
    expect(out(tester), greaterThan(hidden));
    await pump(tester, enabled: false);
    await finger.moveBy(const Offset(0, 5));
    await finger.up();
    await pump(tester);
    await tester.pumpAndSettle();
    expect(calls, 0);
    expect(out(tester), hidden);
  });

  // One list serves every server in turn: the last one's answer, still
  // waited for, kept the next one's arrow turning and deaf to a pull.
  testWidgets('moving to another place ends the turn, and it can be pulled', (
    tester,
  ) async {
    final slow = Completer<void>();
    await pump(tester, place: 'a', answer: slow.future);
    final hidden = out(tester);
    await tester.timedDrag(
      find.byType(ListView),
      const Offset(0, 300),
      const Duration(milliseconds: 300),
    );
    await tester.pump(const Duration(seconds: 3));
    expect(calls, 1);
    expect(tester.hasRunningAnimations, isTrue);

    await pump(tester, place: 'b');
    await tester.pumpAndSettle();
    expect(out(tester), hidden);
    await drag(tester, 300);
    expect(calls, 2);
    slow.complete();
    await tester.pumpAndSettle();
    expect(out(tester), hidden);
  });
}
