import 'package:livekit_client/livekit_client.dart';

/// Who a packet on the data channel came from.
extension DataSender on DataReceivedEvent {
  /// Whether the server sent it, through the LiveKit API.
  ///
  /// Having no [participant] is not enough. It is also missing for a member
  /// whose joining has not been announced yet, or who has just left, and a
  /// packet of theirs would be obeyed as the server's. LiveKit still names
  /// them, and it does so itself: a member cannot send without a name.
  bool get fromServer => participant == null && participantIdentity.isEmpty;
}
