import 'dart:math';

/// Safety calls: short messages the herd passes around.
///
/// * `sos`     someone needs help (re-sent every 30 s with their position while active)
/// * `sos_off` they are OK now
/// * `baa`     the Bellwether asks one phone to play a loud sound
/// * `roll`    the Bellwether asks everyone to check in
/// * `here`    a reply to a roll call, carrying the replier's position
/// * `batt`    my battery level, shared so the Bellwether knows whose phone is about to die
/// * `outing`  the Bellwether shares the preset and pasture (see [encodeOuting])
class CallKind {
  static const sos = 'sos';
  static const sosOff = 'sos_off';
  static const baa = 'baa';
  static const roll = 'roll';
  static const here = 'here';
  static const outing = 'outing';
  static const battery = 'batt';
  static const all = {sos, sosOff, baa, roll, here, outing, battery};
}

class Call {
  Call({
    required this.kind,
    required this.from,
    required this.fromName,
    required this.nonce,
    required this.at,
    this.to,
    this.lat,
    this.lon,
    this.data,
    this.hops = 0,
  });

  final String kind, from, fromName, nonce;

  /// Target member id for `baa` and `here`; null means everyone.
  final String? to;

  /// When it was sent, on *this* phone's clock (computed from age or arrival time).
  final DateTime at;
  final double? lat, lon;

  /// Small free-form payload (only `outing` uses it). At most 80 characters.
  final String? data;

  /// How many phones it has passed through already.
  final int hops;

  String get key => '$from:$kind:$nonce';

  Call withHops(int h) => Call(
    kind: kind,
    from: from,
    fromName: fromName,
    nonce: nonce,
    at: at,
    to: to,
    lat: lat,
    lon: lon,
    data: data,
    hops: h,
  );

  static String newNonce([Random? r]) {
    final rng = r ?? Random.secure();
    return List.generate(
      4,
      (_) => rng.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  /// Sealed relay payload. Carries a send time so replays can be rejected.
  Map<String, dynamic> toRelayJson(DateTime now) => {
    'k': kind,
    'f': from,
    'fn': fromName,
    'to': to,
    'n': nonce,
    'lat': lat,
    'lon': lon,
    'd': data,
    'ts': now.millisecondsSinceEpoch,
  };

  /// Returns null for anything malformed or too old/new (replay protection).
  static Call? fromRelayJson(Map<String, dynamic> m, {required DateTime now}) {
    try {
      final kind = m['k'] as String;
      final ts = m['ts'] as int;
      final skew = now
          .difference(DateTime.fromMillisecondsSinceEpoch(ts))
          .inSeconds;
      if (!CallKind.all.contains(kind) || skew.abs() > CallBook.maxAgeSeconds) {
        return null;
      }
      final from = m['f'] as String;
      final nonce = m['n'] as String;
      if (from.isEmpty ||
          from.length > 32 ||
          nonce.isEmpty ||
          nonce.length > 16) {
        return null;
      }
      return Call(
        kind: kind,
        from: from,
        fromName: _name(m['fn']),
        nonce: nonce,
        at: now,
        to: m['to'] as String?,
        lat: _coord(m['lat'], 90),
        lon: _coord(m['lon'], 180),
        data: _data(m['d']),
      );
    } catch (_) {
      return null;
    }
  }

  /// Compact form used inside gossip: ages instead of clock times.
  List<dynamic> toGossip(DateTime now) => [
    kind,
    from,
    fromName.length > 12 ? fromName.substring(0, 12) : fromName,
    to ?? '',
    nonce,
    max(0, now.difference(at).inSeconds),
    lat == null ? null : double.parse(lat!.toStringAsFixed(5)),
    lon == null ? null : double.parse(lon!.toStringAsFixed(5)),
    hops,
    data ?? '',
  ];

  static Call? fromGossip(List e, {required DateTime now}) {
    try {
      final kind = e[0] as String;
      final age = (e[5] as num).toInt();
      final hops = (e[8] as num).toInt();
      final from = e[1] as String;
      final nonce = e[4] as String;
      if (!CallKind.all.contains(kind) ||
          age < 0 ||
          age > CallBook.maxAgeSeconds) {
        return null;
      }
      if (hops < 0 || hops >= CallBook.maxHops) return null;
      if (from.isEmpty ||
          from.length > 32 ||
          nonce.isEmpty ||
          nonce.length > 16) {
        return null;
      }
      final to = e[3] as String;
      return Call(
        kind: kind,
        from: from,
        fromName: _name(e[2]),
        nonce: nonce,
        at: now.subtract(Duration(seconds: age)),
        to: to.isEmpty ? null : to,
        lat: _coord(e[6], 90),
        lon: _coord(e[7], 180),
        data: e.length > 9 ? _data(e[9]) : null,
        hops: hops + 1,
      );
    } catch (_) {
      return null;
    }
  }

  static String _name(dynamic v) {
    final s = (v as String?)?.trim() ?? '';
    return s.isEmpty ? 'Someone' : (s.length > 40 ? s.substring(0, 40) : s);
  }

  static String? _data(dynamic v) =>
      v is String && v.isNotEmpty && v.length <= 80 ? v : null;

  static double? _coord(dynamic v, double limit) =>
      v is num && v.abs() <= limit ? v.toDouble() : null;
}

/// Remembers which calls were already handled and which are still being passed on.
class CallBook {
  static const int maxAgeSeconds =
      120; // calls older than this are not acted on or passed on
  static const int maxHops = 3;
  static const int maxOutgoing = 4;

  final Map<String, DateTime> _seen = {};
  final List<Call> _outbox = [];

  /// True the first time a fresh call is seen; false for repeats and stale calls.
  bool accept(Call c, DateTime now) {
    _purge(now);
    if (now.difference(c.at).inSeconds > maxAgeSeconds) return false;
    if (_seen.containsKey(c.key)) return false;
    _seen[c.key] = now;
    return true;
  }

  /// Mark my own call as seen so its echo is ignored, and queue it for gossip.
  void addOwn(Call c, DateTime now) {
    _seen[c.key] = now;
    queue(c);
  }

  void queue(Call c) => _outbox.add(c);

  /// Calls to put in my next gossip message: fresh, not over-travelled, newest first.
  List<Call> outgoing(DateTime now) {
    _purge(now);
    final fresh =
        _outbox
            .where(
              (c) =>
                  now.difference(c.at).inSeconds <= maxAgeSeconds &&
                  c.hops < maxHops,
            )
            .toList()
          ..sort((a, b) => b.at.compareTo(a.at));
    return fresh.take(maxOutgoing).toList();
  }

  bool hasActive(DateTime now) => _outbox.any(
    (c) => now.difference(c.at).inSeconds <= maxAgeSeconds && c.hops < maxHops,
  );

  void _purge(DateTime now) {
    _seen.removeWhere((_, t) => now.difference(t).inMinutes >= 6);
    _outbox.removeWhere((c) => now.difference(c.at).inSeconds > maxAgeSeconds);
  }
}

/// "87;0" = 87 %, not charging. Returns null for anything that does not fit.
({int level, bool charging})? decodeBattery(String? data) {
  if (data == null) return null;
  final parts = data.split(';');
  if (parts.length != 2) return null;
  final level = int.tryParse(parts[0]);
  if (level == null || level < 0 || level > 100) return null;
  if (parts[1] != '0' && parts[1] != '1') return null;
  return (level: level, charging: parts[1] == '1');
}

String encodeBattery(int level, bool charging) =>
    '${level.clamp(0, 100)};${charging ? 1 : 0}';
