import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift/logic/cubits/theme/theme_cubit.dart';
import 'package:rift/presentation/common/message_markup_body.dart';
import 'package:rift/presentation/theme/app_text.dart';
import 'package:rift/presentation/theme/theme_context.dart';

import 'helpers/memory_storage.dart';

/// Lists and quotes as a sent message draws them.
void main() {
  setUpAll(() => HydratedBloc.storage = MemoryStorage());

  late ThemeState theme;

  Future<void> host(
    WidgetTester tester,
    String text, {
    InlineSpan? trailing,
    double width = 200,
  }) => tester.pumpWidget(
    BlocProvider<ThemeCubit>(
      create: (_) => ThemeCubit(),
      child: MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: SelectionArea(
                child: Builder(
                  builder: (context) {
                    theme = context.theme;
                    return MessageMarkupBody(
                      text,
                      base: AppText.body,
                      trailing: trailing,
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Finder says(String text) => find.text(text, findRichText: true);

  testWidgets('a message without items is one text, as before', (tester) async {
    await host(tester, 'a **b**\nc');
    expect(find.byType(RichText), findsOneWidget);
    expect(says('a b\nc'), findsOneWidget);
  });

  testWidgets('a long item wraps beside its bullet, not under it', (
    tester,
  ) async {
    await host(tester, 'Bring:\n- cones and tape and **two** spare helmets');
    final item = tester.getRect(says('cones and tape and two spare helmets'));
    final bullet = tester.getRect(says('•'));
    expect(item.left, greaterThan(tester.getRect(says('Bring:')).left + 12));
    expect(bullet.right, lessThanOrEqualTo(item.left));
    expect(item.height, greaterThan(bullet.height * 1.5));
    expect(bullet.top, closeTo(item.top, 1));
  });

  testWidgets('numbers are the ones typed, and their items line up', (
    tester,
  ) async {
    await host(tester, '9. a\n10. b');
    expect(says('9.'), findsOneWidget);
    expect(tester.getRect(says('a')).left, tester.getRect(says('b')).left);
    expect(
      tester.getRect(says('10.')).height,
      tester.getRect(says('b')).height,
    );
  });

  testWidgets('a quote is one block, quieter, with a line down its left', (
    tester,
  ) async {
    await host(tester, '> what\n> time?\nNine.');
    final quote = says('what\ntime?');
    expect(quote, findsOneWidget);
    expect(
      (tester.widget<RichText>(quote).text as TextSpan)
          .children!
          .first
          .style!
          .color,
      theme.textTertiary,
    );
    final line = tester.getRect(find.byKey(MessageMarkupBody.quoteLine));
    expect(line.height, tester.getRect(quote).height);
    expect(line.right, lessThan(tester.getRect(quote).left));
  });

  testWidgets('what follows the text follows the last item', (tester) async {
    await host(tester, '- a\n- b', trailing: const TextSpan(text: ' (edited)'));
    expect(says('b (edited)'), findsOneWidget);
  });

  testWidgets('copying items keeps them on lines, with their marks', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    Future<void> drag(Offset from, Offset to) async {
      final gesture = await tester.startGesture(
        from,
        kind: PointerDeviceKind.mouse,
      );
      for (var i = 1; i <= 8; i++) {
        await gesture.moveTo(Offset.lerp(from, to, i / 8)!);
        await tester.pump();
      }
      await gesture.up();
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
    }

    await host(tester, 'Bring:\n- cones\n2. tape\n\n> soon\n> ok', width: 300);
    await tester.pumpAndSettle();
    final first = tester.getRect(says('Bring:'));
    final last = tester.getRect(says('soon\nok'));
    await drag(first.topLeft + const Offset(0, 4), last.bottomRight);
    expect(copied, 'Bring:\n- cones\n2. tape\n\n> soon\n> ok');

    final cones = tester.getRect(says('cones'));
    await drag(cones.centerLeft, cones.centerRight);
    expect(copied, 'cones');
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
