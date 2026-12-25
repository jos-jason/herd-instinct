import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Room name sent to the server: a hash, so the server never learns the herd code.
String relayRoom(String herdCode) =>
    sha256.convert(utf8.encode('herd-instinct-room:${herdCode.trim().toLowerCase()}')).toString();

bool validRelayUrl(String url) {
  final u = Uri.tryParse(url.trim());
  return u != null && (u.scheme == 'wss' || u.scheme == 'ws') && u.host.isNotEmpty;
}

class PeerUpdate {
  PeerUpdate({required this.id, required this.name, required this.bellwether, this.lat, this.lon, this.accuracy, this.time});
  final String id;
  final String name;
  final bool bellwether;
  final double? lat, lon, accuracy;
  final DateTime? time;
}

PeerUpdate? parsePeer(Map<String, dynamic> m) {
  final id = m['id'];
  if (id is! String || id.isEmpty) return null;
  final lat = m['lat'], lon = m['lon'], ts = m['ts'];
  return PeerUpdate(
    id: id,
    name: (m['name'] as String?)?.trim().isNotEmpty == true ? m['name'] as String : 'Someone',
    bellwether: m['b'] == 1,
    lat: lat is num ? lat.toDouble() : null,
    lon: lon is num ? lon.toDouble() : null,
    accuracy: m['acc'] is num ? (m['acc'] as num).toDouble() : null,
    time: ts is int ? DateTime.fromMillisecondsSinceEpoch(ts) : null,
  );
}

/// Optional internet link that shares live positions. Bluetooth keeps working
/// whether or not this is connected.
class RelayClient {
  RelayClient({
    required this.url,
    required this.room,
    required this.id,
    required this.name,
    required this.bellwether,
    required this.onPeer,
    required this.onGone,
    required this.onConnected,
  });

  final String url, room, id, name;
  final bool bellwether;
  final void Function(PeerUpdate) onPeer;
  final void Function(String id) onGone;
  final void Function(bool connected) onConnected;

  WebSocketChannel? _ch;
  Timer? _retry;
  int _backoff = 2;
  bool _stopped = false;
  bool connected = false;

  void start() => _connect();

  Future<void> _connect() async {
    if (_stopped) return;
    try {
      final ch = WebSocketChannel.connect(Uri.parse(url));
      _ch = ch;
      await ch.ready.timeout(const Duration(seconds: 10));
      ch.sink.add(jsonEncode({'t': 'hello', 'room': room, 'id': id, 'name': name, 'b': bellwether ? 1 : 0}));
      _set(true);
      _backoff = 2;
      ch.stream.listen(_onMessage, onDone: _lost, onError: (_) => _lost(), cancelOnError: true);
    } catch (_) {
      _lost();
    }
  }

  void _onMessage(dynamic raw) {
    try {
      final m = jsonDecode(raw as String) as Map<String, dynamic>;
      switch (m['t']) {
        case 'peers':
          for (final p in (m['peers'] as List)) {
            final u = parsePeer(p as Map<String, dynamic>);
            if (u != null && u.id != id) onPeer(u);
          }
        case 'peer':
          final u = parsePeer(m);
          if (u != null && u.id != id) onPeer(u);
        case 'gone':
          if (m['id'] is String) onGone(m['id'] as String);
      }
    } catch (_) {}
  }

  void _lost() {
    _set(false);
    try {
      _ch?.sink.close();
    } catch (_) {}
    _ch = null;
    if (_stopped) return;
    _retry?.cancel();
    _retry = Timer(Duration(seconds: _backoff), _connect);
    _backoff = (_backoff * 2).clamp(2, 60);
  }

  void _set(bool v) {
    if (connected == v) return;
    connected = v;
    onConnected(v);
  }

  void sendPos(double lat, double lon, double accuracy) {
    if (!connected) return;
    _ch?.sink.add(jsonEncode({'t': 'pos', 'lat': lat, 'lon': lon, 'acc': accuracy}));
  }

  void stop() {
    _stopped = true;
    _retry?.cancel();
    try {
      _ch?.sink.close();
    } catch (_) {}
    connected = false;
  }
}
