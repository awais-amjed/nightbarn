import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rift/logic/services/invite_link_listener.dart';

/// One link, one Join window, whichever way the system hands it over: a link
/// that starts the app can come down the stream, be the answer to "what
/// started you?", or both, in either order.
void main() {
  const first = 'nightbarn://join#https://a.example#ab12';
  const second = 'rift://join#https://b.example#cd34';

  late StreamController<String> links;
  late Completer<String?> launch;
  late List<String> opened;
  late InviteLinkListener listener;

  setUp(() {
    links = StreamController<String>.broadcast();
    launch = Completer<String?>();
    opened = [];
    listener = InviteLinkListener.reading(
      links: () => links.stream,
      launchLink: () => launch.future,
    );
  });
  tearDown(() => links.close());

  Future<void> start() =>
      listener.start((invite) => opened.add(invite.serverUrl));

  test('the link that started the app, on both, the stream first', () async {
    final started = start();
    links.add(first);
    await pumpEventQueue();
    launch.complete(first);
    await started;
    expect(opened, ['https://a.example']);
  });

  test('the same, the answer first', () async {
    final started = start();
    launch.complete(first);
    await started;
    links.add(first);
    await pumpEventQueue();
    expect(opened, ['https://a.example']);
  });

  test('only as the answer', () async {
    launch.complete(first);
    await start();
    expect(opened, ['https://a.example']);
  });

  test('two before the app was ready: the later one is on top', () async {
    final started = start();
    links
      ..add(first)
      ..add(second);
    await pumpEventQueue();
    launch.complete(first);
    await started;
    expect(opened.last, 'https://b.example');
    expect(opened, hasLength(2));
  });

  test('the same link opened again later counts again', () async {
    final started = start();
    links.add(first);
    await pumpEventQueue();
    launch.complete(first);
    await started;
    links.add(first);
    await pumpEventQueue();
    expect(opened, hasLength(2));
  });

  test('no launch link, said as null or as nothing', () async {
    launch.complete('');
    await start();
    links.add(second);
    await pumpEventQueue();
    expect(opened, ['https://b.example']);
  });
}
