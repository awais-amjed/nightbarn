import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:keyboard_dismisser/keyboard_dismisser.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift/logic/cubits/theme/theme_cubit.dart';
import 'package:rift/presentation/common/context_menu/text_field_context_menu.dart';
import 'package:rift/presentation/common/emoji_text.dart';
import 'package:rift/presentation/common/markup/format_bar.dart';
import 'package:rift/presentation/common/markup/markup_field.dart';

import 'helpers/memory_storage.dart';

const _linux = TargetPlatformVariant({TargetPlatform.linux});
const _mac = TargetPlatformVariant({TargetPlatform.macOS});
const _android = TargetPlatformVariant({TargetPlatform.android});

/// The keys, the bar over a selection and the marks drawn while typing.
void main() {
  setUpAll(() => HydratedBloc.storage = MemoryStorage());

  late EmojiTextEditingController controller;
  late FocusNode focus;
  late List<String> told;
  setUp(() {
    controller = EmojiTextEditingController();
    focus = FocusNode();
    told = [];
  });
  tearDown(() {
    controller.dispose();
    focus.dispose();
  });

  /// Under the app's own `KeyboardDismisser`, which takes the focus from a
  /// field on any tap nothing else answers.
  Future<void> host(WidgetTester tester, String text) async {
    controller.text = text;
    await tester.pumpWidget(
      KeyboardDismisser(
        child: BlocProvider<ThemeCubit>(
          create: (_) => ThemeCubit(),
          child: MaterialApp(
            theme: ThemeData(extensions: [ThemeState()]),
            home: Material(
              child: Center(
                child: SizedBox(
                  width: 400,
                  child: MarkupField(
                    controller: controller,
                    focusNode: focus,
                    onChanged: told.add,
                    child: TextField(
                      contextMenuBuilder: TextFieldContextMenu.message(
                        onMark: (m) =>
                            MarkupField.toggle(controller, m, told.add),
                      ),
                      controller: controller,
                      focusNode: focus,
                      maxLines: null,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    focus.requestFocus();
    await tester.pump();
  }

  Future<void> select(WidgetTester tester, int from, int to) async {
    controller.selection = TextSelection(baseOffset: from, extentOffset: to);
    await tester.pump();
    await tester.pump();
  }

  Future<void> chord(
    WidgetTester tester,
    LogicalKeyboardKey modifier,
    LogicalKeyboardKey key, {
    bool shift = false,
  }) async {
    await tester.sendKeyDownEvent(modifier);
    if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(key);
    if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(modifier);
    await tester.pump();
  }

  testWidgets('each key marks the selection, and tells the composer', (
    tester,
  ) async {
    const ctrl = LogicalKeyboardKey.controlLeft;
    for (final (key, shift, text) in [
      (LogicalKeyboardKey.keyB, false, '**word**'),
      (LogicalKeyboardKey.keyI, false, '_word_'),
      (LogicalKeyboardKey.keyE, false, '`word`'),
      (LogicalKeyboardKey.keyX, true, '~~word~~'),
    ]) {
      await host(tester, 'word');
      await select(tester, 0, 4);
      await chord(tester, ctrl, key, shift: shift);
      expect(controller.text, text);
      expect(told.last, text);
    }
  }, variant: _linux);

  testWidgets('a Mac uses ⌘, and leaves ⌃ to the field', (tester) async {
    await host(tester, 'word');
    await select(tester, 0, 4);
    await chord(
      tester,
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.keyB,
    );
    expect(controller.text, 'word');
    await select(tester, 0, 4);
    await chord(tester, LogicalKeyboardKey.metaLeft, LogicalKeyboardKey.keyB);
    expect(controller.text, '**word**');
  }, variant: _mac);

  testWidgets('the bar comes with a selection and goes with it', (
    tester,
  ) async {
    await host(tester, 'some words');
    expect(find.byType(FormatBar), findsNothing);
    await select(tester, 5, 10);
    expect(find.byType(FormatBar), findsOneWidget);
    final bar = tester.getRect(find.byType(FormatBar));
    expect(
      bar.bottom,
      lessThan(tester.getRect(find.byType(TextField)).center.dy),
    );
    expect(bar.width, FormatBar.width);
    await select(tester, 5, 5);
    expect(find.byType(FormatBar), findsNothing);
  }, variant: _linux);

  testWidgets('pressing it marks the words and keeps them selected', (
    tester,
  ) async {
    await host(tester, 'some words');
    await select(tester, 5, 10);
    for (final expected in ['some **words**', 'some words']) {
      await tester.tap(
        find.byIcon(Icons.format_bold_rounded),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      await tester.pump();
      expect(controller.text, expected);
      expect(controller.selection.textInside(controller.text), 'words');
      expect(focus.hasFocus, isTrue);
      expect(find.byType(FormatBar), findsOneWidget);
    }
  }, variant: _linux);

  testWidgets('it waits for a drag to end, and gives way to the right-click '
      'menu', (tester) async {
    await host(tester, 'some words in a line');
    final box = tester.getRect(find.byType(EditableText));
    final drag = await tester.startGesture(
      box.centerLeft + const Offset(2, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await drag.moveTo(box.centerLeft + const Offset(90, 0));
    await tester.pump();
    await tester.pump();
    expect(controller.selection.isCollapsed, isFalse);
    expect(find.byType(FormatBar), findsNothing);
    await drag.up();
    await tester.pump();
    await tester.pump();
    expect(find.byType(FormatBar), findsOneWidget);

    final right = await tester.startGesture(
      box.centerLeft + const Offset(30, 0),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await right.up();
    await tester.pump();
    await tester.pump();
    expect(find.byType(FormatBar), findsNothing);
  }, variant: _linux);

  testWidgets('a bot command is left alone', (tester) async {
    await host(tester, '/play word');
    controller.command = const TextRange(start: 0, end: 5);
    await select(tester, 6, 10);
    expect(find.byType(FormatBar), findsNothing);
    await chord(
      tester,
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.keyB,
    );
    expect(controller.text, '/play word');
  }, variant: _linux);

  testWidgets('a phone has the marks in its own toolbar, and no bar', (
    tester,
  ) async {
    await host(tester, 'word');
    await select(tester, 0, 4);
    expect(find.byType(FormatBar), findsNothing);
    final field = tester.state<EditableTextState>(find.byType(EditableText));
    final toolbar =
        TextFieldContextMenu.message(
              onMark: (m) => MarkupField.toggle(controller, m, told.add),
            )(field.context, field)
            as AdaptiveTextSelectionToolbar;
    final bold = toolbar.buttonItems!.singleWhere((b) => b.label == 'Bold');
    bold.onPressed!();
    await tester.pump();
    expect(controller.text, '**word**');
  }, variant: _android);

  testWidgets('and has them before what other apps put there', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      SystemChannels.processText,
      (call) async => call.method == 'ProcessText.queryTextActions'
          ? {'other': 'Ask another app'}
          : null,
    );
    addTearDown(
      () =>
          messenger.setMockMethodCallHandler(SystemChannels.processText, null),
    );
    await host(tester, 'be there at nine');
    await tester.pump();
    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 2);
    final field = tester.state<EditableTextState>(find.byType(EditableText));
    final toolbar =
        TextFieldContextMenu.message(onMark: (_) {})(field.context, field)
            as AdaptiveTextSelectionToolbar;
    final labels = [for (final b in toolbar.buttonItems!) b.label];
    expect(labels.last, 'Ask another app');
    expect(labels.indexOf('Bold'), greaterThan(0));
  }, variant: _android);

  group('drawn while typing', () {
    Map<String, TextStyle?> stylesOf(
      WidgetTester tester, {
      bool composing = false,
    }) {
      final span = controller.buildTextSpan(
        context: tester.element(find.byType(EditableText)),
        style: const TextStyle(),
        withComposing: composing,
      );
      expect(span.toPlainText(), controller.text);
      final styles = <String, TextStyle?>{};
      span.visitChildren((child) {
        if (child is TextSpan && (child.text ?? '').isNotEmpty) {
          styles[child.text!] = child.style;
        }
        return true;
      });
      return styles;
    }

    testWidgets('the words are marked and the asterisks faint', (tester) async {
      await host(tester, 'a **b _c_** ~~d~~');
      final faint = ThemeState().textQuaternary;
      final styles = stylesOf(tester);
      expect(styles['b ']!.fontWeight, FontWeight.w700);
      expect(styles['c']!.fontWeight, FontWeight.w700);
      expect(styles['c']!.fontStyle, FontStyle.italic);
      expect(styles['d']!.decoration, TextDecoration.lineThrough);
      expect(styles['**']!.color, faint);
      expect(styles['_']!.color, faint);
      expect(styles['a ']!.fontWeight, isNull);
    }, variant: _linux);

    testWidgets('and stay so while a phone is composing a word', (
      tester,
    ) async {
      await host(tester, '**big** wor');
      controller.value = controller.value.copyWith(
        composing: const TextRange(start: 8, end: 11),
      );
      final styles = stylesOf(tester, composing: true);
      expect(styles['big']!.fontWeight, FontWeight.w700);
      expect(styles['wor']!.decoration, TextDecoration.underline);
    }, variant: _android);
  });
}
