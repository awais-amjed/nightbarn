import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift/data/classes/channel.dart';
import 'package:rift/data/classes/server.dart';
import 'package:rift/data/classes/server_limits.dart';
import 'package:rift/data/classes/server_user.dart';
import 'package:rift/data/classes/user_permissions.dart';
import 'package:rift/data/constants.dart';
import 'package:rift/data/enums/channel_type.dart';
import 'package:rift/data/enums/server_permission.dart';
import 'package:rift/logic/cubits/theme/theme_cubit.dart';
import 'package:rift/logic/services/forwarding/clip_targets.dart';
import 'package:rift/logic/services/forwarding/forward_service.dart';
import 'package:rift/logic/services/forwarding/forward_target.dart';
import 'package:rift/presentation/common/app_button.dart';
import 'package:rift/presentation/screens/home/call_clip/call_clip_dialog.dart';
import 'package:rift/presentation/screens/home/call_clip/widgets/clip_send_page.dart';
import 'package:toastification/toastification.dart';

import 'support/memory_storage.dart';

/// Picking where a call clip goes (#34).
void main() {
  setUp(() => HydratedBloc.storage = MemoryStorage());

  final server = Server(
    id: 'home',
    name: 'Home',
    supabaseUrl: 'https://home.example',
    token: 't',
    tokenIssuedAt: DateTime.utc(2026, 12, 27),
    limits: const ServerLimits(maxAttachmentBytes: 1000),
    channels: const [
      Channel(id: 'g', name: 'general', channelType: ChannelType.text),
      Channel(
        id: 'o',
        name: 'open',
        channelType: ChannelType.text,
        isEncrypted: false,
      ),
    ],
    user: ServerUser(
      id: 'me',
      username: 'me',
      displayName: 'Me',
      permissions: UserPermissions(
        bits:
            ServerPermission.sendMessages.mask |
            ServerPermission.attachFiles.mask,
      ),
    ),
  );

  const dave = ClipPerson(
    id: 'dave',
    name: 'Dave',
    handle: '@dave',
    chatPublicKey: 'k',
  );
  const noor = ClipPerson(id: 'noor', name: 'Noor', handle: '@noor');

  late List<({List<String> to, String text})> sent;
  late List<ForwardTarget> targets;
  late int backs;
  Set<String> failing = {};
  setUp(() {
    sent = [];
    backs = 0;
    failing = {};
  });

  Future<void> pump(
    WidgetTester tester, {
    int bytes = 500,
    Future<List<ClipPerson>> Function(String query)? find,
    Server? on,
    Set<String> held = const {},
    double height = 900,
  }) async {
    tester.view
      ..physicalSize = Size(1200, height)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      BlocProvider(
        create: (_) => ThemeCubit(),
        child: ToastificationWrapper(
          child: MaterialApp(
            home: Scaffold(
              body: ClipSendPage(
                server: on ?? server,
                held: held,
                length: '0:18.0',
                bytes: bytes,
                findPeople: find ?? (q) async => const [dave, noor],
                send: (to, text) async {
                  targets = to;
                  sent.add((to: [for (final t in to) t.id], text: text));
                  return [
                    for (final t in to)
                      ForwardResult(
                        t,
                        error: failing.contains(t.id) ? 'refused' : null,
                      ),
                  ];
                },
                onBack: () => backs++,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  AppButton button(WidgetTester tester, String label) =>
      tester.widget(find.widgetWithText(AppButton, label));

  Future<void> letToastsGo(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  }

  testWidgets('several places at once, with a line, then back to the clip', (
    tester,
  ) async {
    await pump(tester);
    expect(button(tester, 'Send').onPressed, isNull);

    await tester.tap(find.text('general'));
    await tester.tap(find.text('Dave'));
    await tester.enterText(find.byType(TextField).last, ' listen ');
    await tester.pump();
    await tester.tap(find.text('Send to 2'));
    await tester.pump();

    expect(sent.single.to, ['channel:home:g', 'dm:home:dave']);
    expect(sent.single.text, 'listen');
    expect(backs, 1);
    await letToastsGo(tester);
  });

  testWidgets('somebody with no key is listed and cannot be ticked', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('no keys yet'), findsOneWidget);
    await tester.tap(find.text('Noor'));
    await tester.pump();
    expect(button(tester, 'Send').onPressed, isNull);
  });

  testWidgets('what did not go stays ticked, and only that', (tester) async {
    failing = {'dm:home:dave'};
    await pump(tester);
    await tester.tap(find.text('general'));
    await tester.tap(find.text('Dave'));
    await tester.pump();
    await tester.tap(find.text('Send to 2'));
    await tester.pump();
    expect(backs, 0);

    failing = {};
    await tester.tap(find.widgetWithText(AppButton, 'Send'));
    await tester.pump();
    expect(sent.last.to, ['dm:home:dave']);
    expect(backs, 1);
    await letToastsGo(tester);
  });

  testWidgets('a ticked person stays ticked while a search hides them', (
    tester,
  ) async {
    await pump(
      tester,
      find: (q) async => q.isEmpty ? const [dave] : const <ClipPerson>[],
    );
    await tester.tap(find.text('Dave'));
    await tester.enterText(find.byType(TextField).first, 'gen');
    await tester.pump(K.searchDebounce);
    await tester.pump();
    expect(find.text('Dave'), findsNothing);
    await tester.tap(find.widgetWithText(AppButton, 'Send'));
    await tester.pump();
    expect(sent.single.to, ['dm:home:dave']);
    await letToastsGo(tester);
  });

  testWidgets('a slow answer to an earlier search is not shown', (
    tester,
  ) async {
    final slow = Completer<List<ClipPerson>>();
    await pump(
      tester,
      find: (q) => q.isEmpty ? slow.future : Future.value(const [dave]),
    );
    await tester.enterText(find.byType(TextField).first, 'da');
    await tester.pump(K.searchDebounce);
    await tester.pump();
    slow.complete(const [noor]);
    await tester.pump();
    expect(find.text('Dave'), findsOneWidget);
    expect(find.text('Noor'), findsNothing);
  });

  testWidgets('a channel that is not encrypted says so before the send', (
    tester,
  ) async {
    await pump(tester);
    const warning = '#open is not encrypted. Its server can hear this clip.';
    expect(find.text(warning), findsNothing);
    await tester.tap(find.text('open'));
    await tester.pump();
    expect(find.text(warning), findsOneWidget);
  });

  for (final height in [728.0, K.windowMinHeight]) {
    testWidgets('$height high, the list gives way, not what is under it', (
      tester,
    ) async {
      await pump(tester, height: height);
      await tester.tap(find.text('open'));
      await tester.pump();
      // The rule over the buttons, which used to cut the counter.
      final rule = tester.getTopLeft(find.byType(Divider).last).dy;
      for (final under in [
        find.text('0/500'),
        find.textContaining('is not encrypted'),
      ]) {
        expect(tester.getBottomLeft(under).dy, lessThan(rule));
      }
    });
  }

  testWidgets('more than the server takes is said, not tried', (tester) async {
    await pump(tester, bytes: 2000);
    await tester.tap(find.text('general'));
    await tester.pump();
    expect(find.textContaining('Home takes files up to'), findsOneWidget);
    expect(button(tester, 'Send').onPressed, isNull);
  });

  Server changed({
    List<Channel>? channels,
    int? bits,
    DateTime? timedOutUntil,
  }) => Server(
    id: 'home',
    name: 'Home',
    supabaseUrl: 'https://home.example',
    token: 't',
    tokenIssuedAt: DateTime.utc(2026, 12, 27),
    limits: const ServerLimits(maxAttachmentBytes: 1000),
    channels: channels ?? server.channels,
    user: ServerUser(
      id: 'me',
      username: 'me',
      displayName: 'Me',
      permissions: UserPermissions(bits: bits ?? server.user!.permissions.bits),
      timedOutUntil: timedOutUntil,
    ),
  );

  testWidgets('somebody ticked whose key turns out changed is let go', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.text('Dave'));
    await tester.pump();
    expect(button(tester, 'Send').onPressed, isNotNull);

    await pump(tester, held: {'server:dave'});
    expect(find.text('new key to check'), findsOneWidget);
    expect(button(tester, 'Send').onPressed, isNull);
  });

  testWidgets('somebody ticked is sent to under the key last heard', (
    tester,
  ) async {
    await pump(
      tester,
      find: (q) async => [
        q.isEmpty
            ? dave
            : const ClipPerson(
                id: 'dave',
                name: 'Dave',
                handle: '@dave',
                chatPublicKey: 'newer',
              ),
      ],
    );
    await tester.tap(find.text('Dave'));
    await tester.enterText(find.byType(TextField).first, 'dave');
    await tester.pump(K.searchDebounce);
    await tester.pump();
    await tester.tap(find.widgetWithText(AppButton, 'Send'));
    await tester.pump();
    expect((targets.single as ServerDmTarget).peerChatPublicKey, 'newer');
    await letToastsGo(tester);
  });

  testWidgets('a ticked channel follows what the server says of it', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.text('general'));
    await tester.tap(find.text('open'));
    await tester.pump();
    expect(find.text('Send to 2'), findsOneWidget);

    // One taken away, and the other encrypted since.
    await pump(
      tester,
      on: changed(
        channels: const [
          Channel(id: 'o', name: 'open', channelType: ChannelType.text),
        ],
      ),
    );
    expect(find.textContaining('is not encrypted'), findsNothing);
    await tester.tap(find.widgetWithText(AppButton, 'Send'));
    await tester.pump();
    expect(sent.single.to, ['channel:home:o']);
    expect(targets.single.notEncrypted, isFalse);
    await letToastsGo(tester);
  });

  testWidgets('without Attach files on the server no member is offered', (
    tester,
  ) async {
    var asked = 0;
    await pump(
      tester,
      on: changed(
        bits: ServerPermission.sendMessages.mask,
        channels: [
          Channel(
            id: 'c',
            name: 'clips',
            channelType: ChannelType.text,
            myPermissions: server.user!.permissions.bits,
          ),
        ],
      ),
      find: (q) async {
        asked++;
        return const [dave];
      },
    );
    expect(find.text('clips'), findsOneWidget);
    expect(find.text('MEMBERS'), findsNothing);
    expect(find.text('Dave'), findsNothing);
    expect(asked, 0);

    // Given it while the page is open.
    await pump(tester, find: (q) async => const [dave]);
    await tester.pump();
    expect(find.text('Dave'), findsOneWidget);
  });

  testWidgets('timed out, it says until when and sends nothing', (
    tester,
  ) async {
    await pump(
      tester,
      on: changed(
        timedOutUntil: DateTime.now().add(const Duration(minutes: 5)),
      ),
    );
    await tester.tap(find.text('general'));
    await tester.pump();
    expect(find.textContaining("You're timed out until"), findsOneWidget);
    expect(button(tester, 'Send').onPressed, isNull);
  });

  test('Send is offered on the clip\'s own server, while we are on it', () {
    bool offers(String? clip, String? scope, {bool anywhere = true}) =>
        CallClipDialog.offersSend(
          clipServerId: clip,
          scopeServerId: scope,
          anywhere: anywhere,
        );
    expect(offers('home', 'home'), isTrue);
    expect(offers('home', 'other'), isFalse);
    expect(offers('home', 'home', anywhere: false), isFalse);
    expect(offers(null, null), isFalse);
  });
}
