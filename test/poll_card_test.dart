import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift/data/classes/poll.dart';
import 'package:rift/logic/cubits/theme/theme_cubit.dart';
import 'package:rift/presentation/common/chat/polls/message_poll_card.dart';
import 'package:rift/presentation/theme/app_theme.dart';

import 'support/memory_storage.dart';

/// How a poll stands is on its card from the start (#37), for somebody who
/// has not voted as much as for somebody who has.
void main() {
  setUpAll(() => HydratedBloc.storage = MemoryStorage());

  Future<void> pump(
    WidgetTester tester, {
    required PollTally? tally,
    Duration closesIn = const Duration(hours: 2),
    List<String> options = const ['Mirage', 'Inferno', 'Nuke'],
    bool multiple = false,
  }) {
    final themeCubit = ThemeCubit();
    return tester.pumpWidget(
      BlocProvider<ThemeCubit>.value(
        value: themeCubit,
        child: MaterialApp(
          theme: AppTheme.fromPalette(
            themeCubit.state.palette,
            Brightness.dark,
          ),
          home: Scaffold(
            body: MessagePollCard(
              poll: Poll(
                question: 'Which map?',
                options: options,
                multiple: multiple,
                closesAt: DateTime.now().add(closesIn),
              ),
              tally: tally,
              isMine: false,
              onVote: (_) {},
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('an open poll shows votes and shares before you vote', (
    tester,
  ) async {
    await pump(tester, tally: const PollTally(counts: [3, 1, 0], voters: 4));
    expect(find.text('3 votes · 75%'), findsOneWidget);
    expect(find.text('1 vote · 25%'), findsOneWidget);
    expect(find.text('0 votes · 0%'), findsOneWidget);
    expect(find.text('4 votes · 1h left'), findsOneWidget);
  });

  testWidgets('and follows a vote that comes in', (tester) async {
    await pump(tester, tally: const PollTally(counts: [1, 0, 0], voters: 1));
    await pump(tester, tally: const PollTally(counts: [1, 1, 0], voters: 2));
    await tester.pumpAndSettle();
    expect(find.text('1 vote · 50%'), findsNWidgets(2));
  });

  testWidgets('with several picks each, the people are counted as voters', (
    tester,
  ) async {
    await pump(
      tester,
      tally: const PollTally(counts: [2, 1, 0], voters: 2),
      multiple: true,
    );
    expect(find.text('2 votes · 67%'), findsOneWidget);
    expect(find.text('2 voters · 1h left'), findsOneWidget);
  });

  testWidgets('counts that have not arrived are not drawn as nobody', (
    tester,
  ) async {
    await pump(tester, tally: null);
    expect(find.textContaining('%'), findsNothing);
    expect(find.textContaining('0 votes'), findsNothing);
    expect(find.text('1h left'), findsOneWidget);
  });

  testWidgets('the longest answer is read whole beside its votes', (
    tester,
  ) async {
    final long = 'Friday evening after work, or Saturday if it rains then'
        .padRight(PollBody.maxOption, '.');
    await pump(
      tester,
      tally: const PollTally(counts: [2, 0], voters: 2),
      options: [long, 'No'],
    );
    final label = tester.renderObject<RenderParagraph>(
      find.descendant(of: find.text(long), matching: find.byType(RichText)),
    );
    expect(label.didExceedMaxLines, isFalse);
  });

  testWidgets('many votes fit on a phone', (tester) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pump(tester, tally: const PollTally(counts: [1200], voters: 1200));
    expect(tester.takeException(), isNull);
    expect(find.text('1200 votes · 100%'), findsOneWidget);
  });

  testWidgets('an ended poll keeps its votes', (tester) async {
    await pump(
      tester,
      tally: const PollTally(counts: [0, 2, 0], voters: 2, mine: {1}),
      closesIn: const Duration(hours: -1),
    );
    expect(find.text('2 votes · 100%'), findsOneWidget);
    expect(find.text('Final results'), findsOneWidget);
  });
}
