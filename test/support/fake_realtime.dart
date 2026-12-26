import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// A Realtime server on this machine that says yes to everything, and answers
/// a join of a presence topic with [online]: enough for what depends on a
/// real leave and join, which a refused socket never gets to.
class FakeRealtime {
  final HttpServer _http;
  final List<WebSocket> _sockets = [];

  /// Who the next presence join is told is here.
  List<String> online;

  /// False answers no join of a presence topic.
  bool answersPresence = true;

  /// Every join and leave heard, as `join presence:a`.
  final List<String> heard = [];

  FakeRealtime._(this._http, this.online) {
    _http.transform(WebSocketTransformer()).listen(_serve);
  }

  static Future<FakeRealtime> start({List<String> online = const []}) async =>
      FakeRealtime._(
        await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
        online,
      );

  String get url => 'http://127.0.0.1:${_http.port}';

  int joinsOf(String topic) => heard.where((h) => h == 'join $topic').length;

  void _serve(WebSocket socket) {
    _sockets.add(socket);
    socket.listen((data) {
      if (data is! String) return;
      final message = jsonDecode(data);
      // Realtime's 2.0.0 frame.
      final [joinRef, ref, topic, event, _] = message as List;
      void send(String event, Object payload, {Object? ref}) {
        // The client may have gone while this was on its way.
        try {
          socket.add(jsonEncode([joinRef, ref, topic, event, payload]));
        } on StateError {
          return;
        }
      }

      final name = '$topic'.replaceFirst('realtime:', '');
      final presence = name.startsWith('presence:');
      if (event == 'phx_join') heard.add('join $name');
      if (event == 'phx_leave') heard.add('leave $name');
      if (event == 'phx_join' && presence && !answersPresence) return;
      send('phx_reply', {'status': 'ok', 'response': {}}, ref: ref);
      if (event == 'phx_join' && presence) {
        send('presence_state', {
          for (final id in online)
            id: {
              'metas': [
                {'phx_ref': 'ref-$id', 'userId': id},
              ],
            },
        });
      }
    });
  }

  Future<void> close() async {
    for (final socket in _sockets) {
      unawaited(socket.close());
    }
    await _http.close(force: true);
  }
}
