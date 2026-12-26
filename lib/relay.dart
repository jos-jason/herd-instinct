import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'calls.dart';
import 'herd_crypto.dart';

bool validRelayUrl(String url) {
  final u = Uri.tryParse(url.trim());
  return u != null &&
      (u.scheme == 'wss' || u.scheme == 'ws') &&
      u.host.isNotEmpty;
}

class PeerUpdate {
  PeerUpdate({
    required this.id,
    required this.name,
    required this.bellwether,
    this.lat,
    this.lon,
    this.accuracy,
    this.time,
  });
  final String id;
  final String name;
  final bool bellwether;
  final double? lat, lon, accuracy;
  final DateTime? time;
}

/// Combines the two decrypted halves of a peer message. Positions outside a sane
/// time window are dropped, so replayed old blobs can't move anyone.
PeerUpdate? peerFromPlain(
  String id,
  Map<String, dynamic>? info,
  Map<String, dynamic>? pos, {
  DateTime? now,
}) {
  if (id.isEmpty || info == null) return null;
  final name = (info['n'] as String?)?.trim() ?? '';
  double? lat, lon, acc;
  DateTime? time;
  if (pos != null) {
    final la = pos['lat'], lo = pos['lon'], ts = pos['ts'];
    if (la is num &&
        lo is num &&
        ts is int &&
        la.abs() <= 90 &&
        lo.abs() <= 180) {
      final t = DateTime.fromMillisecondsSinceEpoch(ts);
      final age = (now ?? DateTime.now()).difference(t).inSeconds;
      if (age >= -120 && age <= 600) {
        lat = la.toDouble();
        lon = lo.toDouble();
        acc = pos['acc'] is num ? (pos['acc'] as num).toDouble() : null;
        time = t.isAfter(now ?? DateTime.now()) ? (now ?? DateTime.now()) : t;
      }
    }
  }
  return PeerUpdate(
    id: id,
    name: name.isEmpty ? 'Someone' : name,
    bellwether: info['b'] == 1,
    lat: lat,
    lon: lon,
    accuracy: acc,
    time: time,
  );
}

/// Optional internet link that shares live positions. Bluetooth keeps working
/// whether or not this is connected.
class RelayClient {
  RelayClient({
    required this.url,
    required this.crypto,
    required this.id,
    required this.name,
    required this.bellwether,
    required this.onPeer,
    required this.onGone,
    required this.onConnected,
    required this.onCall,
  });

  final String url, id, name;
  final HerdCrypto crypto;
  final bool bellwether;
  final void Function(PeerUpdate) onPeer;
  final void Function(String id) onGone;
  final void Function(bool connected) onConnected;
  final void Function(Call) onCall;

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
      final info = await crypto.seal({'n': name, 'b': bellwether ? 1 : 0});
      ch.sink.add(
        jsonEncode({
          't': 'hello',
          'v': 2,
          'room': crypto.room,
          'id': id,
          'info': info,
        }),
      );
      _set(true);
      _backoff = 2;
      ch.stream.listen(
        _onMessage,
        onDone: _lost,
        onError: (_) => _lost(),
        cancelOnError: true,
      );
    } catch (_) {
      _lost();
    }
  }

  Future<void> _onMessage(dynamic raw) async {
    try {
      final m = jsonDecode(raw as String) as Map<String, dynamic>;
      switch (m['t']) {
        case 'peers':
          for (final p in (m['peers'] as List)) {
            await _peer(p as Map<String, dynamic>);
          }
        case 'peer':
          await _peer(m);
        case 'call':
          // Only the sealed payload is trusted (the server's sender id is not), and it may be a
          // call another phone passed on, so its author is whoever the payload says.
          final plain = m['ct'] is String
              ? await crypto.open(m['ct'] as String)
              : null;
          final c = plain == null
              ? null
              : Call.fromRelayJson(plain, now: DateTime.now());
          if (c != null && c.from != id) onCall(c);
        case 'gone':
          if (m['id'] is String) onGone(m['id'] as String);
      }
    } catch (_) {}
  }

  Future<void> _peer(Map<String, dynamic> m) async {
    final pid = m['id'];
    if (pid is! String || pid == id) return;
    final info = m['info'] is String
        ? await crypto.open(m['info'] as String)
        : null;
    final pos = m['pos'] is String
        ? await crypto.open(m['pos'] as String)
        : null;
    final u = peerFromPlain(pid, info, pos);
    if (u != null) onPeer(u);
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

  Future<void> sendPos(double lat, double lon, double accuracy) async {
    if (!connected) return;
    final ct = await crypto.seal({
      'lat': lat,
      'lon': lon,
      'acc': accuracy,
      'ts': DateTime.now().millisecondsSinceEpoch,
    });
    if (connected) _ch?.sink.add(jsonEncode({'t': 'pos', 'ct': ct}));
  }

  Future<void> sendCall(Call c) async {
    if (!connected) return;
    final ct = await crypto.seal(c.toRelayJson(DateTime.now()));
    if (connected) _ch?.sink.add(jsonEncode({'t': 'call', 'ct': ct}));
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
