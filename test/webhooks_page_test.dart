import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rift/data/apis/webhooks_api.dart';
import 'package:rift/data/classes/api_response.dart';
import 'package:rift/data/classes/channel.dart';
import 'package:rift/data/classes/server.dart';
import 'package:rift/data/enums/channel_type.dart';
import 'package:rift/data/repositories/server_repository.dart';
import 'package:rift/data/repositories/session_repository.dart';
import 'package:rift/logic/cubits/theme/theme_cubit.dart';
import 'package:rift/presentation/common/server_scope.dart';
import 'package:rift/presentation/screens/home/channels/webhooks/webhooks_body.dart';

import 'support/memory_storage.dart';

const _general = Channel(
  id: 'general',
  name: 'general',
  channelType: ChannelType.text,
);
const _builds = Channel(
  id: 'builds',
  name: 'builds',
  channelType: ChannelType.text,
);

Map<String, dynamic> _row(String id, String channel, String name) => {
  'id': id,
  'channel_id': channel,
  'name': name,
  'created_at': '2026-12-01T00:00:00Z',
  'last_used_at': null,
};

/// A server's webhooks, held in memory.
class _StubServers extends ServerRepository {
  final rows = [
    _row('w1', 'general', 'Weather'),
    _row('w2', 'builds', 'Bulids'),
    _row('w3', 'hidden', 'Payroll'),
  ];

  APIResponse? renameAnswer;
  APIResponse? deleteAnswer;
  final renamed = <(String, String)>[];
  final createdIn = <String>[];

  @override
  Future<APIResponse> listWebhooks(
    String supabaseUrl, {
    required String anonKey,
    String? bearerToken,
    String? channelId,
  }) async => APIResponse.success({
    'webhooks': [
      for (final row in rows)
        if (channelId == null || row['channel_id'] == channelId) {...row},
    ],
  });

  @override
  Future<APIResponse> renameWebhook(
    String supabaseUrl, {
    required String anonKey,
    String? bearerToken,
    required String webhookId,
    required String name,
  }) async {
    if (renameAnswer case final answer?) return answer;
    renamed.add((webhookId, name));
    rows.firstWhere((r) => r['id'] == webhookId)['name'] = name;
    return APIResponse.success(const {'reason': 'ok'});
  }

  @override
  Future<APIResponse> createWebhook(
    String supabaseUrl, {
    required String anonKey,
    String? bearerToken,
    required String channelId,
    required String name,
  }) async {
    createdIn.add(channelId);
    rows.insert(0, _row('new', channelId, name));
    return APIResponse.success(const {
      'reason': 'ok',
      'id': 'new',
      'secret': 'x',
    });
  }

  @override
  Future<APIResponse> deleteWebhook(
    String supabaseUrl, {
    required String anonKey,
    String? bearerToken,
    required String webhookId,
  }) async => deleteAnswer ?? APIResponse.success(const {'deleted': true});
}

void main() {
  late _StubServers servers;
  late SessionRepository session;

  setUp(() {
    HydratedBloc.storage = MemoryStorage();
    servers = _StubServers();
    session = SessionRepository(servers: servers)
      ..publish(
        servers: [
          Server(
            id: 's1',
            name: 'Test',
            supabaseUrl: 'https://server.invalid',
            token: 't',
          ),
        ],
        selectedServerId: 's1',
      );
  });

  Future<void> pump(
    WidgetTester tester, {
    List<Channel> channels = const [_general, _builds],
    bool wholeServer = true,
    double width = 640,
  }) async {
    await tester.pumpWidget(
      BlocProvider(
        create: (_) => ThemeCubit(),
        child: MaterialApp(
          home: Scaffold(
            body: ServerScope(
              server: session.on('s1'),
              child: SingleChildScrollView(
                child: SizedBox(
                  width: width,
                  child: WebhooksBody(
                    channels: channels,
                    wholeServer: wholeServer,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String from, String to) async {
    await tester.tap(find.text(from).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(to).last);
    await tester.pumpAndSettle();
  }

  group('the whole server', () {
    testWidgets('lists every channel\'s webhooks, each naming its channel', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('Weather'), findsOneWidget);
      expect(find.text('Bulids'), findsOneWidget);
      expect(find.textContaining('#general · '), findsOneWidget);
      expect(find.textContaining('#builds · '), findsOneWidget);
    });

    testWidgets('says nothing of a channel this member cannot see', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('Payroll'), findsNothing);
    });

    testWidgets('narrows to one channel and back', (tester) async {
      await pump(tester);
      await choose(tester, 'All channels', '#builds');
      expect(find.text('Weather'), findsNothing);
      expect(find.text('Bulids'), findsOneWidget);
      await tester.tap(find.text('#builds').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('All channels').last);
      await tester.pumpAndSettle();
      expect(find.text('Weather'), findsOneWidget);
    });

    testWidgets('has no filter while they are all in one channel', (
      tester,
    ) async {
      servers.rows.removeWhere((r) => r['channel_id'] == 'builds');
      await pump(tester);
      expect(find.text('Weather'), findsOneWidget);
      expect(find.text('All channels'), findsNothing);
    });

    testWidgets('a new one is never made out of sight', (tester) async {
      await pump(tester);
      await choose(tester, 'All channels', '#builds');
      // The filter moved the choice along with it; move that one back.
      await choose(tester, '#builds', '#general');
      await tester.enterText(find.byType(EditableText), 'News');
      await tester.pump();
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      expect(servers.createdIn, ['general']);
      expect(find.text('News'), findsOneWidget);
      expect(find.text('All channels'), findsOneWidget);
    });

    testWidgets('makes one in the channel chosen for it', (tester) async {
      await pump(tester);
      await choose(tester, '#general', '#builds');
      await tester.enterText(find.byType(EditableText), 'Deploys');
      await tester.pump();
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      expect(servers.createdIn, ['builds']);
      expect(find.text('Deploys'), findsOneWidget);
    });

    testWidgets('fits a phone', (tester) async {
      await pump(tester, width: 312);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Rename').first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('one channel\'s page has no channels to choose from', (
    tester,
  ) async {
    await pump(tester, channels: const [_builds], wholeServer: false);
    expect(find.text('Bulids'), findsOneWidget);
    expect(find.text('Weather'), findsNothing);
    expect(find.text('All channels'), findsNothing);
    expect(find.textContaining('#builds'), findsNothing);
  });

  group('renaming', () {
    Future<void> rename(WidgetTester tester, String to) async {
      await tester.tap(find.byTooltip('Rename').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).last, to);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }

    testWidgets('starts from the name it has and saves the new one', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.byTooltip('Rename').last);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).last)
            .controller
            .text,
        'Bulids',
      );
      await tester.enterText(find.byType(EditableText).last, '  Builds ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(servers.renamed, [('w2', 'Builds')]);
      expect(find.text('Builds'), findsOneWidget);
      expect(find.text('Save'), findsNothing);
    });

    testWidgets('an unchanged name asks the server nothing', (tester) async {
      await pump(tester);
      await rename(tester, 'Bulids');
      expect(servers.renamed, isEmpty);
      expect(find.text('Save'), findsNothing);
    });

    testWidgets('a blank name is refused where it was typed', (tester) async {
      await pump(tester);
      await rename(tester, '   ');
      expect(servers.renamed, isEmpty);
      expect(find.text('Give it a name'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
    });

    testWidgets('an older server\'s refusal stays beside the name', (
      tester,
    ) async {
      servers.renameAnswer = APIResponse(success: false, errorCode: 'PGRST202');
      await pump(tester);
      await rename(tester, 'Builds');
      expect(find.textContaining('needs an update'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
    });
  });

  testWidgets('a refused revoke still says so once the list is read again', (
    tester,
  ) async {
    servers.deleteAnswer = APIResponse.success(const {'deleted': false});
    await pump(tester);
    await tester.tap(find.byTooltip('Revoke').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revoke').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('wasn\'t removed'), findsOneWidget);
  });

  group('a rename the server refuses', () {
    Future<String?> refusal(String reason) async {
      servers.renameAnswer = APIResponse.success({'reason': reason});
      final result = await WebhooksApi(
        session.on('s1'),
      ).renameWebhook('w1', 'New');
      expect(result.success, isFalse);
      return result.error;
    }

    test('says why', () async {
      expect(await refusal('forbidden'), contains('cannot manage'));
      expect(await refusal('no_such_webhook'), contains('gone'));
      expect(await refusal('bad_name'), 'Give it a name');
    });
  });
}
