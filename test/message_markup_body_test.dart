import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift/data/constants.dart';
import 'package:rift/logic/cubits/theme/theme_cubit.dart';
import 'package:rift/presentation/common/markup/markup_bars.dart';
import 'package:rift/presentation/common/message_code_block.dart';
import 'package:rift/presentation/common/message_list_mark.dart';
import 'package:rift/presentation/common/message_markup_body.dart';
import 'package:rift/presentation/common/message_markup_text.dart';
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
    GestureRecognizer Function(String url)? onLink,
    String? spoilersOf,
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
                      onLink: onLink,
                      spoilersOf: spoilersOf,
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
    final bullet = tester.getRect(find.byType(MessageListMark));
    expect(item.left, greaterThan(tester.getRect(says('Bring:')).left + 12));
    expect(bullet.right, lessThanOrEqualTo(item.left));
    expect(item.height, greaterThan(bullet.height * 1.5));
    expect(bullet.top, closeTo(item.top, 1));
  });

  testWidgets('numbers are the ones typed, and their items line up', (
    tester,
  ) async {
    await host(tester, '9. a\n10. b');
    expect(tester.getRect(says('a')).left, tester.getRect(says('b')).left);
    // On one line, level with the words.
    for (final (number, words) in [('9', 'a'), ('10', 'b')]) {
      expect(
        tester.getRect(says(number)).center.dy,
        closeTo(tester.getRect(says(words)).center.dy, 1),
      );
    }
  });

  testWidgets('a list keeps clear of the words round it', (tester) async {
    await host(tester, 'a\n- b\n- c\nd');
    double gap(String over, String under) =>
        tester.getRect(says(under)).top - tester.getRect(says(over)).bottom;
    for (final (over, under) in [('a', 'b'), ('b', 'c'), ('c', 'd')]) {
      expect(gap(over, under), closeTo(4, 0.1), reason: under);
    }
    // The widest number there can be, at a phone's larger text.
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await host(tester, '999. b');
    expect(tester.takeException(), isNull);
    final number = tester.getRect(says('999'));
    expect(number.right, lessThan(tester.getRect(says('b')).left));
    expect(number.left, greaterThanOrEqualTo(0));
  });

  testWidgets('a quote is one block, with a line down its left', (
    tester,
  ) async {
    await host(tester, '> what\n> time?\nNine.');
    final quote = says('what\ntime?');
    expect(quote, findsOneWidget);
    // Read like any other words: the line is what sets it apart.
    Color? colorOf(Finder text) =>
        (tester.widget<RichText>(text).text as TextSpan)
            .children!
            .first
            .style!
            .color;
    expect(colorOf(quote), colorOf(says('Nine.')));
    final line = tester.getRect(find.byKey(MessageMarkupBody.quoteLine));
    expect(line.height, tester.getRect(quote).height);
    expect(line.right, lessThan(tester.getRect(quote).left));
    final box = tester.widget<DecoratedBox>(
      find.byKey(MessageMarkupBody.quoteLine),
    );
    expect((box.decoration as BoxDecoration).color, theme.textQuaternary);
  });

  /// The bars drawn, and what they cover: a hair shorter than its line.
  void expectBars(
    WidgetTester tester,
    List<Rect> Function(Rect Function(String)) of,
  ) {
    final text = find.byType(RichText);
    final p = tester.renderObject<RenderParagraph>(text);
    final words = p.text.toPlainText(includeSemanticsLabels: false);
    Rect at(String part) => p
        .getBoxesForSelection(
          TextSelection(
            baseOffset: words.indexOf(part),
            extentOffset: words.indexOf(part) + part.length,
          ),
        )
        .map((box) => box.toRect())
        .reduce((a, b) => a.expandToInclude(b));
    final paint = paints;
    for (final bar in of(at)) {
      paint.something((method, arguments) {
        if (method != #drawRRect) return false;
        final drawn = (arguments.first as RRect).outerRect;
        expect(drawn.left, closeTo(bar.left, 0.5));
        expect(drawn.right, closeTo(bar.right, 0.5));
        return true;
      });
    }
    expect(find.byType(MarkupBars), paint);
  }

  testWidgets('code has room round it, inside its bar and out', (tester) async {
    await host(tester, 'type `join 4` now', width: 600);
    expect(find.byType(MessageCodeBlock), findsNothing);
    final p = tester.renderObject<RenderParagraph>(find.byType(RichText));
    // Painted behind the text, so a selection shows over it.
    p.text.visitChildren((span) {
      expect(span.style?.backgroundColor, isNull);
      return true;
    });
    expectBars(tester, (at) {
      final code = at('join 4');
      // The room is in the line: without it these would be a space apart.
      expect(
        code.left - at('type').right,
        greaterThan(at(' now').width / 4 + 3),
      );
      return [Rect.fromLTRB(code.left - 4, code.top, code.right, code.bottom)];
    });
    // The letters keep clear of the bar's right end.
    final four = p.getBoxesForSelection(
      const TextSelection(baseOffset: 10, extentOffset: 11),
    );
    final n = p.getBoxesForSelection(
      const TextSelection(baseOffset: 8, extentOffset: 9),
    );
    expect(
      four.single.toRect().width,
      closeTo(n.single.toRect().width + 4, 0.5),
    );
  });

  testWidgets('code in selectable notes has its bar too', (tester) async {
    await tester.pumpWidget(
      BlocProvider<ThemeCubit>(
        create: (_) => ThemeCubit(),
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => MarkupBars(
                child: SelectableText.rich(
                  messageMarkupSpan(
                    'run `up` now',
                    base: AppText.body,
                    theme: context.theme,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(MarkupBars), paintsExactlyCountTimes(#drawRRect, 1));
  });

  testWidgets('a code block is a box of its own between the words', (
    tester,
  ) async {
    await host(
      tester,
      'run:\n```\nls -la\ncd ..\n```\nthen **ask**',
      trailing: const TextSpan(text: ' (edited)'),
      width: 400,
    );
    final box = tester.getRect(find.byType(MessageCodeBlock));
    expect(says('ls -la\ncd ..'), findsOneWidget);
    expect(tester.getRect(says('run:')).bottom, lessThanOrEqualTo(box.top));
    expect(
      tester.getRect(says('then ask (edited)')).top,
      greaterThanOrEqualTo(box.bottom),
    );

    await host(tester, '```x```', trailing: const TextSpan(text: ' (edited)'));
    expect(find.byType(MessageCodeBlock), findsOneWidget);
    expect(says(' (edited)'), findsOneWidget);
  });

  testWidgets('a code block inside a spoiler stays covered', (tester) async {
    await host(tester, '||a ```b``` c||');
    expect(find.byType(MessageCodeBlock), findsNothing);
    expect(says('Spoiler'), findsOneWidget);
  });

  group('a spoiler', () {
    List<TextSpan> pieces(WidgetTester tester) {
      final out = <TextSpan>[];
      for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
        text.text.visitChildren((span) {
          if (span is TextSpan && span.text != null) out.add(span);
          return true;
        });
      }
      return out;
    }

    TextSpan piece(WidgetTester tester, String text) =>
        pieces(tester).singleWhere((span) => span.text == text);

    bool covered(TextSpan span) => span.style?.color?.a == 0;

    // `tapOnText` counts through what is read aloud, not what is drawn.
    Future<void> tapWords(WidgetTester tester, String words) async {
      for (final p in tester.renderObjectList<RenderParagraph>(
        find.byType(RichText),
      )) {
        final at = p.text
            .toPlainText(includeSemanticsLabels: false)
            .indexOf(words);
        if (at < 0) continue;
        final box = p.getBoxesForSelection(
          TextSelection(baseOffset: at, extentOffset: at + words.length),
        );
        await tester.tapAt(p.localToGlobal(box.first.toRect().center));
        return;
      }
      fail('no "$words"');
    }

    testWidgets('is covered until pressed, and by itself', (tester) async {
      await host(tester, 'it ||was him|| or ||her||', width: 600);
      expect(covered(piece(tester, 'was him')), isTrue);
      expect(covered(piece(tester, 'it ')), isFalse);
      final before = tester.getSize(find.byType(RichText));
      // Nor read aloud.
      expect(says('it Spoiler or Spoiler'), findsOneWidget);
      expect(find.byType(MarkupBars), findsOneWidget);

      await tapWords(tester, 'was him');
      await tester.pump();
      expect(covered(piece(tester, 'was him')), isFalse);
      expect(covered(piece(tester, 'her')), isTrue);
      expect(says('it was him or Spoiler'), findsOneWidget);
      expect(tester.getSize(find.byType(RichText)), before);
    });

    testWidgets('has one bar a line, over all of it and nothing beside it', (
      tester,
    ) async {
      await host(tester, 'it ||so `x` **b** 🎉|| ok', width: 600);
      final p = tester.renderObject<RenderParagraph>(find.byType(RichText));
      final words = p.text.toPlainText(includeSemanticsLabels: false);
      Rect at(String part) => p
          .getBoxesForSelection(
            TextSelection(
              baseOffset: words.indexOf(part),
              extentOffset: words.indexOf(part) + part.length,
            ),
          )
          .first
          .toRect();
      expect(
        find.byType(MarkupBars),
        paints..something((method, arguments) {
          if (method != #drawRRect) return false;
          final bar = (arguments.first as RRect).outerRect;
          expect(bar.left, closeTo(at('so').left, 0.5));
          expect(bar.right, closeTo(at('🎉').right, 0.5));
          expect((arguments[1] as Paint).color.a, greaterThan(0));
          return true;
        }),
      );
      expect(find.byType(MarkupBars), paintsExactlyCountTimes(#drawRRect, 1));
    });

    testWidgets('covers what is marked up in it, all of it at one press', (
      tester,
    ) async {
      final opened = <String>[];
      await host(
        tester,
        '- a\n- ||so `x` **b** 🎉 https://a.dev||',
        width: 600,
        onLink: (url) => TapGestureRecognizer()..onTap = () => opened.add(url),
      );
      final inside = ['so', 'x', 'b', '🎉', 'https://a.dev'];
      for (final text in inside) {
        expect(covered(piece(tester, text)), isTrue, reason: text);
      }
      await tapWords(tester, 'https://a.dev');
      await tester.pump();
      expect(opened, isEmpty);
      for (final text in inside) {
        expect(covered(piece(tester, text)), isFalse, reason: text);
      }
      await tapWords(tester, 'https://a.dev');
      expect(opened, ['https://a.dev']);
    });

    testWidgets('stays open once pressed, in its own message', (tester) async {
      Future<void> show(String message) =>
          host(tester, '- a\n- ||one|| ||two||', spoilersOf: message);
      await show('m1');
      await tapWords(tester, 'one');
      await tester.pump();
      expect(covered(piece(tester, 'one')), isFalse);

      // Scrolled off, or the channel left and come back to.
      await tester.pumpWidget(const SizedBox());
      await show('m1');
      expect(covered(piece(tester, 'one')), isFalse);
      expect(covered(piece(tester, 'two')), isTrue);
      await tester.pumpWidget(const SizedBox());
      await show('m2');
      expect(covered(piece(tester, 'one')), isTrue);

      // Kept in memory alone, so a restart covers it again.
      await tester.pumpWidget(const SizedBox());
      MessageMarkupBody.resetSpoilers();
      await show('m1');
      expect(covered(piece(tester, 'one')), isTrue);
    });

    testWidgets('is one button to a screen reader, with a name', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await host(tester, 'it ||so **b** 🎉|| ok', width: 600);
      final buttons = <String>[];
      void visit(SemanticsNode node) {
        if (node.getSemanticsData().hasAction(SemanticsAction.tap)) {
          buttons.add(node.label);
        }
        node.visitChildren((child) {
          visit(child);
          return true;
        });
      }

      visit(tester.getSemantics(find.byType(MarkupBars)));
      expect(buttons, ['Spoiler']);
      await tapWords(tester, 'b');
      await tester.pump();
      expect(covered(piece(tester, 'so ')), isFalse);
      handle.dispose();
    });

    testWidgets('is covered again once the message is edited', (tester) async {
      await host(tester, '||one||');
      await tapWords(tester, 'one');
      await tester.pump();
      expect(covered(piece(tester, 'one')), isFalse);
      await host(tester, '||two||');
      expect(covered(piece(tester, 'two')), isTrue);
    });
  });

  testWidgets('thousands of items are lines of one text', (tester) async {
    for (final (unit, line) in [('- a\n', '- a'), ('```a```\n', 'a')]) {
      await host(tester, unit * 1500, trailing: const TextSpan(text: ' end'));
      expect(find.byType(RichText), findsOneWidget);
      expect(
        find.textContaining('$line\n$line\n', findRichText: true),
        findsOneWidget,
      );
    }
    await host(tester, '- ||x||\n' * 1500);
    final p = tester.renderObject<RenderParagraph>(find.byType(RichText));
    expect(p.text.toPlainText(), startsWith('- Spoiler\n- Spoiler'));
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

    // A code block is copied bare: it is wanted somewhere that runs it.
    await host(tester, 'run:\n```\nls\ncd ..\n```\nok', width: 300);
    await tester.pumpAndSettle();
    final run = tester.getRect(says('run:'));
    final ok = tester.getRect(says('ok'));
    await drag(run.topLeft + const Offset(0, 4), ok.bottomRight);
    expect(copied, 'run:\nls\ncd ..\nok');

    await tester.tap(find.byTooltip('Copy'));
    await tester.pump();
    expect(copied, 'ls\ncd ..');
    expect(find.byTooltip('Copied'), findsOneWidget);
    await tester.pump(K.copiedHold);
    expect(find.byTooltip('Copy'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
