part of 'server_repository.dart';

/// Reading a server DM conversation's pages: the newest page with what the
/// conversation shows beside it when it opens (`dm_open`), and the pages
/// above and below it. Columns and row shape are [_ChatReadApiMixin]'s.
mixin _DmReadApiMixin {
  ServerDb get _db;

  /// Page through the DM conversation with [peerId]. Pass [beforeId] for
  /// history (newest-first) or [afterId] for live catch-up (oldest-first).
  ///
  /// `dm_messages_page` reads the conversation off its own index. Asked as
  /// "sent by me to them, or by them to me", the server gathered every
  /// message the caller had ever sent or received to find it: a page of a
  /// 100,000-message conversation took 80 ms that way and 0.2 ms this way
  /// (Nov 26 2026). A server from before it (self-host 051) answers
  /// `PGRST202` and is asked the old way.
  Future<APIResponse> listDms(
    String supabaseUrl, {
    required String anonKey,
    required String userId,
    String? bearerToken,
    required String peerId,
    int? beforeId,
    int? afterId,
    int? limit,
  }) {
    return _ChatReadApiMixin._readRows((columns) async {
      final db = _db.client(supabaseUrl, anonKey, bearerToken);
      final pageSize = limit ?? ChatMessageOps.pageSize;
      List<dynamic> rows;
      try {
        rows = await db
            .rpc(
              'dm_messages_page',
              params: {
                'p_peer': peerId,
                'p_before': beforeId,
                'p_after': afterId,
                // One row past the page — see Paging.split.
                'p_limit': pageSize + 1,
              },
            )
            .select(columns.dms);
      } on PostgrestException catch (e) {
        if (e.code != 'PGRST202') rethrow;
        var query = db
            .from('dm_messages')
            .select(columns.dms)
            .or(
              'and(sender_id.eq.$userId,recipient_id.eq.$peerId),'
              'and(sender_id.eq.$peerId,recipient_id.eq.$userId)',
            );
        if (afterId != null) query = query.gt('id', afterId);
        if (beforeId != null) query = query.lt('id', beforeId);
        rows = await query
            .order('id', ascending: afterId != null)
            .limit(pageSize + 1);
      }
      final page = Paging.split(
        rows.cast<Map<String, dynamic>>(),
        limit: pageSize,
      );
      return {
        'messages': [
          for (final r in page.rows)
            _ChatReadApiMixin._flatten(r, userId: userId, dm: true),
        ],
        'has_more': page.hasMore,
      };
    });
  }

  /// Servers from before `dm_open` (self-host 086), by address: asked once,
  /// then read in three.
  final Set<String> _noDmOpen = {};

  /// Everything the conversation with [peerId] shows when it opens, in one
  /// request (`dm_open`): where the two stand, its newest page, and the calls
  /// beside that page. Answers `{page: {messages, has_more}, link_state,
  /// calls, calls_since_id}`, each part in the shape its own read answers.
  /// The calls start at the row `calls_since_id` names when there is more
  /// above the page. A server from before it answers `PGRST202`, once.
  Future<APIResponse> openDm(
    String supabaseUrl, {
    required String anonKey,
    required String userId,
    String? bearerToken,
    required String peerId,
    int? limit,
  }) async {
    if (_noDmOpen.contains(supabaseUrl)) {
      return APIResponse(
        success: false,
        error: 'This server has no dm_open',
        errorCode: 'PGRST202',
      );
    }
    final response = await ServerDb.run(() async {
      final db = _db.client(supabaseUrl, anonKey, bearerToken);
      final pageSize = limit ?? ChatMessageOps.pageSize;
      final data = await db.rpc(
        'dm_open',
        // One row past the page — see Paging.split.
        params: {'p_peer': peerId, 'p_limit': pageSize + 1},
      );
      final answer = data as Map<String, dynamic>;
      final page = Paging.split(
        (answer['messages'] as List).cast<Map<String, dynamic>>(),
        limit: pageSize,
      );
      return {
        'page': {
          'messages': [
            for (final r in page.rows)
              _ChatReadApiMixin._flatten(r, userId: userId, dm: true),
          ],
          'has_more': page.hasMore,
        },
        'link_state': answer['link_state'],
        'calls': answer['calls'],
        'calls_since_id': answer['calls_since_id'],
      };
    });
    if (response.errorCode == 'PGRST202') _noDmOpen.add(supabaseUrl);
    return response;
  }
}
