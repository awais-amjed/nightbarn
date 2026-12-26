import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:rift/data/repositories/session_repository.dart';
import 'package:rift/logic/cubits/app/app_cubit.dart';
import 'package:rift/logic/cubits/soundboard/soundboard_cubit.dart';
import 'package:rift/logic/services/server_topics.dart';

import 'support/fake_board.dart';
import 'support/memory_storage.dart';

/// A board may hold thousands of clips, so it is read a page at a time and
/// only while somebody looks at it (rift#16). It was read whole as the server
/// opened, and whole again by everyone online at every change.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => HydratedBloc.storage = MemoryStorage());

  late FakeBoard server;
  late SessionRepository session;
  late SoundboardCubit board;

  Future<void> settle() async {
    await Future<void>.delayed(const Duration(milliseconds: 30));
  }

  Future<void> open(int clips, {bool paged = true}) async {
    server = FakeBoard(clips, paged: paged);
    session = SessionRepository(servers: server)
      ..publish(servers: [FakeBoard.server()]);
    board = SoundboardCubit(
      session: session,
      appCubit: AppCubit(),
      serverId: 'a',
    );
    await settle();
  }

  tearDown(() async {
    await board.close();
    await session.realtime.dispose();
  });

  /// The server's doorbell, and the pause its burst waits out.
  Future<void> ring() async {
    session.realtime.debugBroadcast(
      'a',
      ServerTopics.server('a'),
      ServerEvent.soundboard,
      const {},
    );
    await Future<void>.delayed(const Duration(milliseconds: 320));
    await settle();
  }

  test(
    'opening a server reads how many clips there are, and no clip',
    () async {
      await open(120);
      expect(server.asked, ['first']);
      expect(board.state.total, 120);
      expect(board.state.sounds, isEmpty);
      expect(board.state.isEmpty, isFalse, reason: 'the button needs to show');
      expect(board.state.isUnread, isTrue);
    },
  );

  test('looking at it reads a page, and more as it is scrolled', () async {
    await open(120);
    board.show();
    await settle();
    expect(board.state.sounds, hasLength(50));
    expect(board.state.sounds.first.name, 'clip 119');
    expect(board.state.isWhole, isFalse);

    // Asked on every frame at the list's end: one page, not three.
    unawaited(board.loadMore());
    unawaited(board.loadMore());
    await board.loadMore();
    await settle();
    expect(board.state.sounds, hasLength(100));
    await board.loadMore();
    expect(board.state.sounds, hasLength(120));
    expect({for (final s in board.state.sounds) s.id}, hasLength(120));
    expect(board.state.isWhole, isTrue);
    await board.loadMore();
    expect(server.asked, [
      'first',
      'page of 50',
      'page of 50 from 50',
      'page of 50 from 100',
    ]);

    // Closed and opened again with nothing changed: still here.
    board
      ..hide()
      ..show();
    await settle();
    expect(server.asked, hasLength(4));
  });

  test('a change to a board nobody is looking at asks nothing', () async {
    await open(120);
    server.add('new');
    await ring();
    expect(server.asked, ['first']);

    board.show();
    await settle();
    expect(board.state.sounds.first.name, 'new');
    expect(board.state.total, 121);
  });

  test('a small board is read at a change, as it may come or go', () async {
    await open(0);
    expect(board.state.isEmpty, isTrue);
    server.add('first ever');
    await ring();
    expect(board.state.isEmpty, isFalse);
  });

  test('a change while it is open reads again as far as was read', () async {
    await open(120);
    board.show();
    await settle();
    await board.loadMore();
    server.asked.clear();
    server.add('new');
    await ring();
    expect(server.asked, ['page of 100']);
    expect(board.state.sounds, hasLength(100));
    expect(board.state.sounds.first.name, 'new');
    expect(board.state.isWhole, isFalse);
  });

  test('a page overtaken by a change is dropped, not put after it', () async {
    await open(120);
    board.show();
    await settle();
    final gate = server.gate = Completer();
    final more = board.loadMore();
    server.gate = null;
    await board.refresh();
    gate.complete();
    await more;
    expect(board.state.sounds, hasLength(50));

    await board.loadMore();
    expect(board.state.sounds, hasLength(100));
    expect({for (final s in board.state.sounds) s.id}, hasLength(100));
  });

  test('a page that failed waits to be asked for by hand', () async {
    await open(120);
    board.show();
    await settle();
    server.failing = true;
    await board.loadMore();
    expect(board.state.moreFailed, isTrue);
    expect(board.state.sounds, hasLength(50));
    server.failing = false;
    await board.loadMore();
    expect(board.state.sounds, hasLength(50));
    await board.loadMore(retry: true);
    expect(board.state.sounds, hasLength(100));
    expect(board.state.moreFailed, isFalse);
  });

  test('a clip not read yet is asked for by itself when it plays', () async {
    await open(120);
    final row = server.rows.last;
    board.hear(userId: 'pal', soundId: row['id'] as String);
    await settle();
    expect(server.asked, ['first', 'one']);
    expect(board.state.recent.single.sound.name, 'clip 0');

    // The next press of it, by somebody else, asks nothing.
    board.hear(userId: 'other', soundId: row['id'] as String);
    await settle();
    expect(server.asked, ['first', 'one']);
    expect(board.state.recent, hasLength(2));
  });

  test('a press of a clip that is not on the board plays nothing', () async {
    await open(120);
    board.hear(userId: 'pal', soundId: 'made-up');
    await settle();
    expect(board.state.recent, isEmpty);
  });

  test('a renamed clip is announced by its new name', () async {
    await open(120);
    final row = server.rows.last;
    board.hear(userId: 'pal', soundId: row['id'] as String);
    await settle();
    row['name'] = 'renamed';
    await ring();
    board.hear(userId: 'other', soundId: row['id'] as String);
    await settle();
    expect(server.asked, ['first', 'one', 'one']);
    expect(board.state.recent.last.sound.name, 'renamed');
  });

  test('a server from before pages gives its whole board', () async {
    await open(120, paged: false);
    expect(board.state.total, 120);
    expect(board.state.sounds.first.name, 'clip 119');
    expect(board.state.isWhole, isTrue);
    expect(board.state.used, isNull);
    board.show();
    await board.loadMore();
    await settle();
    expect(server.asked, ['first']);
  });
}
