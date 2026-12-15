import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide ErrorCode;

import '../../logic/services/broadcast_payload.dart';
import '../../logic/services/chat_message_ops.dart';
import '../../logic/services/paging.dart';
import '../central_failure.dart';
import '../classes/api_response.dart';
import '../classes/friend.dart';
import '../classes/friend_buckets.dart';
import '../classes/paged.dart';
import '../enums/error_code.dart';
import '../enums/friendship_state.dart';
import '../enums/notification_level.dart';
import 'attachment_repository.dart';

part 'central_dm_repository_attachments.dart';
part 'central_dm_repository_changes.dart';
part 'central_dm_repository_directory.dart';
part 'central_dm_repository_friends.dart';
part 'central_dm_repository_pins.dart';
part 'central_dm_repository_prefs.dart';
part 'central_dm_repository_push.dart';
part 'central_dm_repository_read_state.dart';
part 'central_dm_repository_realtime.dart';

/// Turns a Postgres error raised by an RPC into a failure carrying its *code*.
///
/// Central's RPCs signal by `RAISE EXCEPTION 'quota_exceeded'`, which arrives
/// as prose with the name somewhere inside it. Matching for the name is how a
/// caller tells a rule it broke from a network that fell over — and it lives
/// here, once, because both the send path and every friends RPC need it and
/// two copies of a list of error codes is two lists that drift.
APIResponse _rpcFailure(PostgrestException e, List<String> known) {
  if (CentralFailure.isUnreachable(e)) return CentralFailure.response(e);
  final code = known.firstWhere(
    (candidate) => e.message.contains(candidate),
    orElse: () => '',
  );
  return APIResponse(
    success: false,
    error: code.isNotEmpty ? code : e.message,
    errorCode: code.isNotEmpty ? code : null,
  );
}

/// Central-server DM I/O (Stage 3 — the discovery/first-contact tier,
/// ARCHITECTURE.md §4). Everything runs over the central Supabase client with
/// the user's GoTrue session: RLS scopes reads, and writes go through the
/// quota-enforcing `send_dm` RPC. Content is E2E — this repository only moves
/// opaque envelopes and directory rows.
class CentralDmRepository
    with
        _CentralDmAttachmentsMixin,
        _CentralDmChangesMixin,
        _CentralDmPushMixin,
        _CentralDmDirectoryMixin,
        _CentralDmFriendsMixin,
        _CentralDmPinsMixin,
        _CentralDmPrefsMixin,
        _CentralDmReadStateMixin,
        _CentralDmRealtimeMixin {
  @override
  SupabaseClient get _client => Supabase.instance.client;

  /// Encrypt/decrypt for attachment blobs (bytes moved over the central SDK).
  @override
  final AttachmentRepository _attachments = AttachmentRepository();

  User? get currentUser => _client.auth.currentUser;

  /// The auth session this device signed in with, as its token names it. The
  /// same across token refreshes, and another device's is another one — which
  /// is what lets a `graph` ring this device caused be told from one it did
  /// not (central's `graph_ring`).
  String? get currentSessionId {
    final token = _client.auth.currentSession?.accessToken;
    if (token == null) return null;
    try {
      final id = decodeJwt(token).payload.claims['session_id'];
      return id is String ? id : null;
    } catch (_) {
      return null;
    }
  }

  Stream<AuthState> get authChanges => _client.auth.onAuthStateChange;

  // ── Messages ──────────────────────────────────────────────

  /// Send one envelope through the quota-enforcing RPC. Returns
  /// `{id, created_at, state, remaining, quota}`; quota exhaustion surfaces as
  /// errorCode `quota_exceeded`.
  ///
  /// `not_friends` is the gate, and it is the only refusal the friendship can
  /// produce: a stranger, an unanswered request in either direction, somebody
  /// unfriended, somebody who blocked you and somebody you blocked all come
  /// back the same way. Which of those it is — a block especially — is not the
  /// sender's to learn from a bounce.
  ///
  /// `state` is where the pair stands after the send, and is always `friends`
  /// because nothing else gets that far. The caller compares it with what this
  /// device believes and re-reads the graph when they differ, which is how a
  /// client that missed a Realtime frame notices.
  Future<APIResponse> sendDm({
    required String recipientId,
    required Map<String, dynamic> envelope,
  }) async {
    try {
      final result = await _client.rpc(
        'send_dm',
        params: {
          'recipient': recipientId,
          'ciphertext': envelope['ciphertext'],
          'nonce': envelope['nonce'],
          'signature': envelope['signature'],
          'key_version': envelope['key_version'],
        },
      );
      return APIResponse.success(result);
    } on PostgrestException catch (e) {
      return _rpcFailure(e, const [
        'quota_exceeded',
        'recipient_has_no_profile',
        'sender_has_no_profile',
        'cannot_dm_self',
        'envelope_invalid',
        // The friends gate. One code for every way of not being friends.
        'not_friends',
      ]);
    } catch (e) {
      return CentralFailure.response(e);
    }
  }

  /// The caller's remaining daily quota: `{quota, remaining}`.
  Future<APIResponse> getQuota() async {
    try {
      final result = await _client.rpc('dm_quota');
      return APIResponse.success(result);
    } catch (e) {
      return CentralFailure.response(e);
    }
  }

  /// Replace one envelope in place (sender only — enforced by RLS *and* the
  /// `sender_id` filter). Central DMs write straight to the table rather than
  /// through the quota RPC: an edit isn't a new message, so it must not cost
  /// quota. Returns the new `edited_at`.
  ///
  /// `edited_at` is not sent: central's `attest_dm` trigger stamps it, and
  /// members hold an UPDATE grant on the four envelope columns only — naming
  /// `edited_at` here made Postgres refuse the whole edit.
  Future<APIResponse> editDm({
    required int messageId,
    required Map<String, dynamic> envelope,
  }) async {
    try {
      final myId = _client.auth.currentUser!.id;
      final rows = await _client
          .from('dm_messages')
          .update({
            'ciphertext': envelope['ciphertext'],
            'nonce': envelope['nonce'],
            'signature': envelope['signature'],
            'key_version': envelope['key_version'],
          })
          .eq('id', messageId)
          .eq('sender_id', myId)
          .select('id, edited_at');
      if ((rows as List).isEmpty) {
        return APIResponse.error('Message not found, or not yours to change');
      }
      return APIResponse.success(rows.first);
    } catch (e) {
      return CentralFailure.response(e);
    }
  }

  /// Hard-delete one envelope (sender only). Removes it for the peer too —
  /// there is a single row per message.
  Future<APIResponse> deleteDm({required int messageId}) async {
    try {
      final myId = _client.auth.currentUser!.id;
      final rows = await _client
          .from('dm_messages')
          .delete()
          .eq('id', messageId)
          .eq('sender_id', myId)
          .select('id');
      if ((rows as List).isEmpty) {
        return APIResponse.error('Message not found, or not yours to change');
      }
      return APIResponse.success(rows.first);
    } catch (e) {
      return CentralFailure.response(e);
    }
  }

  /// Page through the conversation with [peerId] (RLS already restricts rows
  /// to the caller's own conversations).
  ///
  /// Answers `{messages, has_more}`, the same shape the self-hosted reads use.
  Future<APIResponse> listDms({
    required String peerId,
    int? beforeId,
    int? afterId,
    int limit = ChatMessageOps.pageSize,
  }) async {
    try {
      final myId = _client.auth.currentUser!.id;
      var query = _client
          .from('dm_messages')
          .select('*, ${_CentralDmPinsMixin.pinEmbed}')
          .or(
            'and(sender_id.eq.$myId,recipient_id.eq.$peerId),'
            'and(sender_id.eq.$peerId,recipient_id.eq.$myId)',
          );
      if (afterId != null) query = query.gt('id', afterId);
      if (beforeId != null) query = query.lt('id', beforeId);
      // One row past the page — see Paging.split.
      final rows = await query
          .order('id', ascending: afterId != null)
          .limit(limit + 1);
      final page = Paging.split(
        (rows as List).cast<Map<String, dynamic>>(),
        limit: limit,
      );
      return APIResponse.success({
        'messages': page.rows.map(_CentralDmPinsMixin.liftPin).toList(),
        'has_more': page.hasMore,
      });
    } catch (e) {
      return CentralFailure.response(e);
    }
  }

  /// One page of the caller's conversations, newest first.
  ///
  /// Answers `{conversations, has_more}`, and each conversation carries
  /// everything its row draws: the peer and their published keys, the newest
  /// envelope, the unread count, the newest inbound id a "mark read" writes
  /// back, and the notification level.
  ///
  /// This replaced four unbounded reads. The list used to be derived on the
  /// client from the last thousand envelopes, with the read cursors and the
  /// notification levels fetched whole beside them — so past a thousand
  /// messages an old conversation fell off the list silently, taking its unread
  /// badge with it, and there was no cursor with which to ask for more.
  ///
  /// [before] is the previous page's last `last_message.id`. Keyset rather than
  /// an offset: a conversation moves to the top when somebody speaks in it, and
  /// an offset under that would skip and repeat rows at every boundary.
  ///
  /// [peer] asks for that one conversation instead of a page of them — what an
  /// arriving DM needs, rather than a rebuild of the list from thirty days of
  /// messages.
  Future<APIResponse> listConversations({
    int limit = 30,
    int? before,
    String? peer,
  }) async {
    try {
      final result = await _client.rpc(
        'dm_conversations',
        params: {'p_limit': limit, 'p_before': before, 'p_peer': peer},
      );
      return APIResponse.success(result);
    } catch (e) {
      return CentralFailure.response(e);
    }
  }
}
