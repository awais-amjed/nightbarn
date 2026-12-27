import 'dart:async';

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
      stillThere: _onServer(context),
    );
  }

  /// The members, and who is online.
  static Future<void> members(BuildContext context) => _reported([
    context.read<ServerMembersCubit>().refresh(),
    context.read<ChannelPresenceCubit>().refreshOnline(),
  ], stillThere: _onServer(context));

  static Future<void> channel(BuildContext context) {
    final chat = context.read<ChannelChatCubit>();
    final channelId = chat.state.channelId;
    return _reported([
      chat.refreshOpen(),
    ], stillThere: () => chat.state.channelId == channelId);
  }

  /// A server's Inbox.
  static Future<void> inbox(BuildContext context) {
    final serverId = ServerScope.readId(context);
    return _reported(
      [context.read<DmCubit>().refreshInbox()],
      quietly: [
        if (serverId != null)
          context.read<ServerNotificationsCubit>().refresh(serverId),
      ],
      stillThere: _onServer(context),
    );
  }

  static Future<void> serverDm(BuildContext context) {
    final dms = context.read<DmCubit>();
    final peerId = dms.state.openPeerId;
    return _reported([
      dms.refreshOpen(),
    ], stillThere: () => dms.state.openPeerId == peerId);
  }

  /// Rift DMs: the conversations and your friends.
  static Future<void> riftDms(BuildContext context) => _reported([
    context.read<CentralDmCubit>().refreshLists(),
  ], stillThere: () => context.mounted);

  static Future<void> riftDm(BuildContext context) {
    final dms = context.read<CentralDmCubit>();
    final peerId = dms.state.openPeerId;
    return _reported([
      dms.refreshOpen(),
    ], stillThere: () => dms.state.openPeerId == peerId);
  }

  /// Whether the place is still drawn, and still about the server it is about
  /// now.
  static bool Function() _onServer(BuildContext context) {
    final serverId = ServerScope.readId(context);
    return () => context.mounted && ServerScope.readId(context) == serverId;
  }

  /// How long an answer is waited for. A server that hangs would keep the
  /// arrow turning for as long as its requests take to give up, most of a
  /// minute; what comes back after this still lands.
  static const _answerWithin = Duration(seconds: 15);

  /// Presses close together that fail together are said once.
  static const _saidWithin = Duration(seconds: 3);
  static Timer? _justSaid;

  /// The press being answered. F5 asks for every place on screen in one go,
  /// and one server down fails them all, each in its own time: one refuses
  /// at once, another waits ten seconds.
  static _Press? _press;

  static _Press _thisPress() {
    final press = _press;
    if (press != null) return press;
    // Whatever else the same key press asks for is asked before this runs.
    scheduleMicrotask(() => _press = null);
    return _press = _Press();
  }

  /// Waits for [reads], and says so when one was not answered, unless
  /// whoever asked has moved on ([stillThere]).
  ///
  /// [quietly] is what only decorates the place: a missing badge is worth
  /// neither an error nor a turn of the arrow.
  static Future<void> _reported(
    List<Future<bool>> reads, {
    List<Future<void>> quietly = const [],
    required bool Function() stillThere,
  }) async {
    final press = _thisPress();
    for (final read in quietly) {
      read.ignore();
    }
    final answered = await Future.wait([
      for (final read in reads) read.onError(_failed),
    ]).timeout(_answerWithin, onTimeout: () => const [false]);
    if (!answered.contains(false) || press.said || !stillThere()) return;
    press.said = true;
    if (_justSaid?.isActive ?? false) return;
    _justSaid = Timer(_saidWithin, () {});
    HelperMethods.showError(
      error: "Couldn't refresh. The server did not answer.",
    );
  }

  static bool _failed(Object error, StackTrace _) {
    // The type only: the message could quote what was read.
    HelperMethods.printDebug('Refresh: a read threw ${error.runtimeType}');
    return false;
  }
}

/// One press, and whether its failure has been said.
class _Press {
  bool said = false;
}
