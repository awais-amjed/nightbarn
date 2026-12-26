import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:rift/data/classes/api_response.dart';
import 'package:rift/data/enums/error_code.dart';
import 'package:rift/data/repositories/session_repository.dart';
import 'package:rift/logic/cubits/app/app_cubit.dart';
import 'package:rift/logic/cubits/soundboard/soundboard_cubit.dart';
import 'package:rift/logic/services/soundboard_cache.dart';

import 'support/fake_board.dart';
import 'support/fake_files.dart';
import 'support/memory_storage.dart';

/// Adding and removing a clip: what the board says it holds, and the file
/// behind it, which counts towards the server's soundboard storage for as
/// long as it is there (rift#16).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeBoard server;
  late FakeFiles files;
  late SessionRepository session;
  late SoundboardCubit board;
  late Directory disk;

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 30));

  // One folder for them all, as the cache keeps the first it was given.
  setUpAll(() {
    disk = Directory.systemTemp.createTempSync('rift_board');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => disk.path,
        );
  });
  tearDownAll(() => disk.deleteSync(recursive: true));

  setUp(() async {
    HydratedBloc.storage = MemoryStorage();
    server = FakeBoard(120);
    files = FakeFiles(server);
    session = SessionRepository(servers: server)
      ..publish(servers: [FakeBoard.server()]);
    board = SoundboardCubit(
      session: session,
      appCubit: AppCubit(),
      serverId: 'a',
      files: files,
    );
    await settle();
    board.show();
    await settle();
  });

  tearDown(() async {
    await board.close();
    await session.realtime.dispose();
  });

  Future<String?> add(String name, {int bytes = 500}) => board.add(
    name: name,
    bytes: Uint8List(bytes),
    contentType: 'audio/mpeg',
    duration: const Duration(seconds: 1),
  );

  test('a clip added counts at once, and so does one removed', () async {
    expect(board.state.used, 12000);
    expect(await add('mine'), isNull);
    expect(board.state.total, 121);
    expect(board.state.used, 12500);
    expect(board.state.sounds.first.name, 'mine');
    expect(files.deleted, isEmpty);

    expect(await board.remove(board.state.sounds.first), isNull);
    expect(board.state.total, 120);
    expect(board.state.used, 12000);
    expect(board.state.sounds.first.name, 'clip 119');
    await settle();
    expect(files.held, isEmpty);
  });

  test('a clip the server refuses leaves no file behind', () async {
    server.refusal = APIResponse(
      success: false,
      error: 'duplicate key value violates unique constraint',
      errorCode: '23505',
    );
    expect(await add('clip 1'), 'There is already a clip called that.');
    // Gone by the time the reason is given: the next try needs its room.
    expect(files.held, isEmpty);

    server.refusal = APIResponse(
      success: false,
      error: 'soundboard_full',
      errorCode: 'soundboard_full',
    );
    expect(await add('mine'), contains('is full'));
    expect(files.held, isEmpty);
    expect(board.state.total, 120);
  });

  test('a clip nobody answered about keeps its file', () async {
    // The row may be there, and would name a file that was gone.
    for (final code in [
      ErrorCode.serverTimeout,
      ErrorCode.serverUnreachable,
      '520',
      null,
    ]) {
      server.refusal = APIResponse(
        success: false,
        error: 'no answer',
        errorCode: code,
      );
      expect(await add('mine'), isNotNull);
    }
    expect(files.deleted, isEmpty);
    expect(files.held, hasLength(4));
  });

  test('what the board takes is read again once the file is gone', () async {
    final gate = files.gate = Completer();
    server.leftover = 100;
    expect(await board.remove(board.state.sounds.first), isNull);
    // As the doorbell has everyone do, with the file still there.
    await board.refresh();
    expect(board.state.used, 12000);
    gate.complete();
    await settle();
    expect(board.state.used, 11900);
  });

  test(
    'a clip gone from the board takes its kept file, and no other',
    () async {
      const origin = 'http://127.0.0.1:9/a';
      Future<bool> kept(Map<String, dynamic> row) async {
        var asked = false;
        await SoundboardCache.instance.source(
          origin,
          row['object_path'] as String,
          () async {
            asked = true;
            return null;
          },
        );
        return !asked;
      }

      final gone = server.rows[10];
      final pushedOut = server.rows[49];
      final stays = server.rows[20];
      for (final row in [gone, pushedOut, stays]) {
        await SoundboardCache.instance.warm(
          origin,
          row['object_path'] as String,
          Uint8List(8),
        );
      }
      server.rows.remove(gone);
      server.add('new');
      server.add('newer');
      await board.refresh();
      await settle();
      expect(
        board.state.sounds.map((s) => s.id),
        isNot(contains(pushedOut['id'])),
      );
      expect(await kept(gone), isFalse);
      expect(await kept(pushedOut), isTrue, reason: 'still on the board');
      expect(await kept(stays), isTrue);
    },
  );
}
