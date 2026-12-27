import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift/logic/cubits/theme/theme_cubit.dart';
import 'package:rift/presentation/common/refresh/pull_to_refresh.dart';
import 'package:rift/presentation/common/refresh/refresh_button.dart';
import 'package:rift/presentation/screens/home/refresh/refresh_shortcut.dart';

/// A phone's refresh (#35): a list is pulled down from its top, and a
/// conversation, which starts from its newest message, up from its bottom.
/// And F5, which presses whatever refresh is on screen.
void main() {
  late int calls;
  setUp(() => calls = 0);

  Future<void> pump(
    WidgetTester tester, {
    int rows = 40,
    bool reverse = false,
    bool enabled = true,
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
          body: RefreshShortcut(
            child: PullToRefresh(
              enabled: enabled,
              onRefresh: () async => calls++,
              child: ListView.builder(
                reverse: reverse,
                physics: PullToRefresh.physics,
                itemCount: rows,
                itemBuilder: (_, i) => SizedBox(height: 40, child: Text('$i')),
              ),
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

  testWidgets('a pull another refresh overtakes takes its arrow with it', (
    tester,
  ) async {
    await pump(tester);
    double out() => tester
        .getTopLeft(
          find.descendant(
            of: find.byType(PullToRefresh),
            matching: find.byType(AnimatedContainer),
          ),
        )
        .dy;
    final hidden = out();
    final finger = await tester.startGesture(
      tester.getCenter(find.byType(ListView)),
    );
    for (var i = 0; i < 4; i++) {
      await finger.moveBy(const Offset(0, 20));
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.f5);
    await finger.moveBy(const Offset(0, 5));
    await finger.up();
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(out(), hidden);
  });

  testWidgets('F5 bound to something else is left to it', (tester) async {
    LogicalKeyboardKey? bound = LogicalKeyboardKey.f5;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: [ThemeState()]),
        home: RefreshShortcut(
          isTaken: (key) => key == bound,
          child: Scaffold(body: RefreshButton(onRefresh: () async => calls++)),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.f5);
    await tester.pumpAndSettle();
    expect(calls, 0);
    bound = null;
    await tester.sendKeyEvent(LogicalKeyboardKey.f5);
    await tester.pumpAndSettle();
    expect(calls, 1);
  });

  testWidgets('F5 presses every refresh button on screen', (tester) async {
    var other = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: [ThemeState()]),
        home: RefreshShortcut(
          child: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  RefreshButton(onRefresh: () async => calls++),
                  RefreshButton(onRefresh: () async => other++),
                  TextButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => const Dialog(child: Text('over it')),
                    ),
                    child: const Text('open'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.f5);
    await tester.pumpAndSettle();
    expect((calls, other), (1, 1));

    // Not under a dialog, nor with a modifier.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.f5);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.f5);
    await tester.pumpAndSettle();
    expect((calls, other), (1, 1));
  });
}
