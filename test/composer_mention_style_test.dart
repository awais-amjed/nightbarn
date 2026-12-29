import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift/logic/cubits/theme/theme_cubit.dart';
import 'package:rift/presentation/common/emoji_text.dart';
import 'package:rift/presentation/theme/theme_context.dart';

void main() {
  testWidgets('a picked mention is drawn in the field as the chat draws it', (
    tester,
  ) async {
    final controller = EmojiTextEditingController(
      picked: const {'Benny': 'benny'},
    )..text = '@Benny hello @Nobody';
    addTearDown(controller.dispose);
    late TextSpan span;
    late Color accent;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: [ThemeState()]),
        home: Builder(
          builder: (context) {
            accent = context.theme.accentBright;
            span = controller.buildTextSpan(
              context: context,
              style: const TextStyle(),
              withComposing: false,
            );
            return const SizedBox();
          },
        ),
      ),
    );

    final colours = <String, Color?>{};
    span.visitChildren((child) {
      if (child is TextSpan && child.text != null && child.text!.isNotEmpty) {
        colours[child.text!] = child.style?.color;
      }
      return true;
    });
    expect(span.toPlainText(), '@Benny hello @Nobody');
    expect(colours['@Benny'], accent);
    expect(colours.entries.where((e) => e.value == accent).map((e) => e.key), [
      '@Benny',
    ], reason: 'a name nobody picked is not lit up');
  });

  testWidgets('the marks of a list, a quote and a code block are drawn faint', (
    tester,
  ) async {
    final controller = EmojiTextEditingController()
      ..text = 'a\n- b **c** ||e||\n> d\n```js\nf\n```';
    addTearDown(controller.dispose);
    late TextSpan span;
    late ThemeState theme;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: [ThemeState()]),
        home: Builder(
          builder: (context) {
            theme = context.theme;
            span = controller.buildTextSpan(
              context: context,
              style: TextStyle(color: theme.textPrimary),
              withComposing: false,
            );
            return const SizedBox();
          },
        ),
      ),
    );
    final colours = <String, Color?>{};
    span.visitChildren((child) {
      if (child is TextSpan && child.text != null && child.text!.isNotEmpty) {
        colours[child.text!] = child.style?.color;
      }
      return true;
    });
    expect(span.toPlainText(), controller.text);
    expect(colours['- '], theme.textQuaternary);
    expect(colours['b '], theme.textPrimary);
    expect(colours['c'], theme.textPrimary);
    expect(colours['> '], theme.textQuaternary);
    // A spoiler shows its words to whoever is writing it.
    expect(colours['||'], theme.textQuaternary);
    expect(colours['e'], theme.textPrimary);
    expect(colours['d'], theme.textPrimary);
    // The language is not shown once sent, so it looks like the fence.
    expect(colours['```js'], theme.textQuaternary);
    expect(colours['\nf\n'], theme.textPrimary);
  });
}
