import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../logic/cubits/central_dm/central_dm_cubit.dart';
import '../../../../logic/cubits/channel_chat/channel_chat_cubit.dart';
import '../../../../logic/cubits/channel_presence/channel_presence_cubit.dart';
import '../../../../logic/cubits/dm/dm_cubit.dart';
import '../../../../logic/cubits/notifications/server_notifications_cubit.dart';
import '../../../../logic/cubits/server/server_cubit.dart';
import '../../../../logic/cubits/server_events/server_events_cubit.dart';
import '../../../../logic/cubits/server_members/server_members_cubit.dart';
import '../../../../logic/cubits/voice_listeners/voice_listeners_cubit.dart';
import '../../../../logic/helper_methods.dart';
import '../../../common/server_scope.dart';

/// What each refresh on the home screen reads again (#35), for its button on
/// a wide window and its pull on a phone: what the place shows, the way it is
/// caught up after a dropped connection.
abstract final class RefreshPlaces {
  /// The channel list: the channels, who is in voice, the bots there and the
  /// unread counts.
  static Future<void> channels(BuildContext context) {
    final serverId = ServerScope.readId(context);
    if (serverId == null) return Future.value();
    final hasVoice =
        context.read<ServerCubit>().state.serverOn(serverId)?.livekitUrl !=
        null;
    return _reported(
      [
        context.read<ServerEventsCubit>().refresh(),
        if (hasVoice) context.read<ChannelPresenceCubit>().refreshVoice(),
      ],
      quietly: [
        context.read<VoiceListenersCubit>().refresh(),
        context.read<ServerNotificationsCubit>().refresh(serverId),
      ],
    );
  }

  /// The members, and who is online.
  static Future<void> members(BuildContext context) => _reported([
    context.read<ServerMembersCubit>().refresh(),
    context.read<ChannelPresenceCubit>().refreshOnline(),
  ]);

  static Future<void> channel(BuildContext context) =>
      _reported([context.read<ChannelChatCubit>().refreshOpen()]);

  /// A server's Inbox.
  static Future<void> inbox(BuildContext context) {
    final serverId = ServerScope.readId(context);
    return _reported(
      [context.read<DmCubit>().refreshLists()],
      quietly: [
        if (serverId != null)
          context.read<ServerNotificationsCubit>().refresh(serverId),
      ],
    );
  }

  static Future<void> serverDm(BuildContext context) =>
      _reported([context.read<DmCubit>().refreshOpen()]);

  /// Rift DMs: the conversations and your friends.
  static Future<void> riftDms(BuildContext context) =>
      _reported([context.read<CentralDmCubit>().refreshLists()]);

  static Future<void> riftDm(BuildContext context) =>
      _reported([context.read<CentralDmCubit>().refreshOpen()]);

  /// How long an answer is waited for. A server that hangs would keep the
  /// arrow turning for as long as its requests take to give up, most of a
  /// minute; what comes back after this still lands.
  static const _answerWithin = Duration(seconds: 15);

  static DateTime? _saidAt;

  /// Waits for all of them, and says so when one of [reads] was not
  /// answered. [quietly] is what only decorates the place: a missing badge is
  /// not worth an error.
  static Future<void> _reported(
    List<Future<bool>> reads, {
    List<Future<void>> quietly = const [],
  }) async {
    final answered = await (Future.wait(reads), Future.wait(quietly)).wait
        .then((both) => !both.$1.contains(false))
        .timeout(_answerWithin, onTimeout: () => false);
    if (answered) return;
    // F5 asks for several places at once, and one server down fails them all.
    final now = DateTime.now();
    final saidAt = _saidAt;
    if (saidAt != null && now.difference(saidAt).inSeconds < 3) return;
    _saidAt = now;
    HelperMethods.showError(
      error: "Couldn't refresh. The server did not answer.",
    );
  }
}
