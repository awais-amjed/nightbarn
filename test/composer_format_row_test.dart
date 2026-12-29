import 'package:flutter/gestures.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:keyboard_dismisser/keyboard_dismisser.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift/logic/cubits/app/app_cubit.dart';
import 'package:rift/logic/cubits/theme/theme_cubit.dart';
import 'package:rift/presentation/common/chat/composer/chat_composer.dart';
import 'package:rift/presentation/common/markup/format_bar.dart';
import 'package:rift/presentation/common/markup/format_button.dart';

import 'helpers/memory_storage.dart';

const _linux = TargetPlatformVariant({TargetPlatform.linux});
const _android = TargetPlatformVariant({TargetPlatform.android});

/// The composer's Aa button and the row of formatting it opens.
void main() {
  late AppCubit app;
  setUp(() {
    HydratedBloc.storage = MemoryStorage();
    app = AppCubit();
  });
  tearDown(() => app.close());

  Future<void> host(WidgetTester tester, {double width = 900}) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      KeyboardDismisser(
        child: MultiBlocProvider(
          providers: [
            BlocProvider<ThemeCubit>(create: (_) => ThemeCubit()),
            BlocProvider<AppCubit>.value(value: app),
          ],
          child: MaterialApp(
            theme: ThemeData(extensions: [ThemeState()]),
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: ChatComposer(onSend: (_, _, _, _) async => false),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  EditableText field(WidgetTester tester) =>
      tester.widget<EditableText>(find.byType(EditableText));

  Future<void> press(WidgetTester tester, Finder what) async {
    await tester.tap(what, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
  }

  final aa = find.text('Aa');

  testWidgets('Aa opens the row and closes it, and the choice is saved', (
    tester,
  ) async {
    await host(tester);
    expect(find.byType(FormatButton), findsNothing);
    final height = tester.getSize(find.byType(ChatComposer)).height;

    await press(tester, aa);
    expect(find.byType(FormatButton), findsNWidgets(4));
    expect(field(tester).focusNode.hasFocus, isTrue);
    expect(
      tester.getRect(find.byType(FormatButton).first).bottom,
      lessThan(tester.getRect(find.byType(EditableText)).top),
    );
    expect(AppState.fromJson(app.state.toJson()).formatRowOpen, isTrue);

    await press(tester, aa);
    expect(find.byType(FormatButton), findsNothing);
    expect(tester.getSize(find.byType(ChatComposer)).height, height);
    expect(app.state.formatRowOpen, isFalse);
  }, variant: _linux);

  testWidgets('its buttons mark the selection, with no second bar over it', (
    tester,
  ) async {
    app.toggleFormatRow();
    await host(tester);
    await tester.enterText(find.byType(EditableText), 'some words');
    field(tester).controller.selection = const TextSelection(
      baseOffset: 5,
      extentOffset: 10,
    );
    await tester.pumpAndSettle();
    expect(find.byType(FormatBar), findsNothing);

    await press(tester, find.byIcon(Icons.format_bold_rounded));
    final value = field(tester).controller.value;
    expect(value.text, 'some **words**');
    expect(value.selection.textInside(value.text), 'words');
    expect(field(tester).focusNode.hasFocus, isTrue);

    // Put away with the words still selected, the bar has them again.
    await press(tester, aa);
    expect(find.byType(FormatBar), findsOneWidget);
  }, variant: _linux);

  testWidgets('pressed before the field was ever touched, it starts a mark '
      'there', (tester) async {
    app.toggleFormatRow();
    await host(tester, width: 390);
    expect(field(tester).focusNode.hasFocus, isFalse);
    await press(tester, find.byIcon(Icons.format_bold_rounded));
    final value = field(tester).controller.value;
    expect(value.text, '****');
    expect(value.selection, const TextSelection.collapsed(offset: 2));
    expect(field(tester).focusNode.hasFocus, isTrue);
  }, variant: _android);

  testWidgets('a phone puts the mic away while there is text', (tester) async {
    final mic = find.byIcon(Icons.mic_none_rounded);
    await host(tester, width: 390);
    expect(mic, findsOneWidget);
    await tester.enterText(find.byType(EditableText), 'hi');
    await tester.pumpAndSettle();
    expect(mic, findsNothing);
    await tester.enterText(find.byType(EditableText), '');
    await tester.pumpAndSettle();
    expect(mic, findsOneWidget);
  }, variant: _android);

  testWidgets('a wide window keeps it', (tester) async {
    await host(tester);
    await tester.enterText(find.byType(EditableText), 'hi');
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.mic_none_rounded), findsOneWidget);
  }, variant: _linux);
}
