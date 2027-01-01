import 'dart:convert';
import 'dart:typed_data';

import 'package:geolocator/geolocator.dart';

import 'gossip.dart';

/// One other person in the herd, as heard over Bluetooth.
class Member {
  Member({required this.id, required this.name, required this.isBellwether});
  final String id;
  final String name;
  final bool isBellwether;

  DateTime lastHeard = DateTime.now();
  int rssi = 0;

  /// Where *I* was standing when I last heard them (best guess of where they are).
  Position? lastSpot;

  /// The Bellwether has acknowledged that this member is out of range.
  /// Heard directly over Bluetooth at least once (relay-only members don't trigger "wandered off").
  bool bleSeen = false;

  /// Live position from the relay server, when that option is on.
  double? liveLat, liveLon;
  DateTime? liveTime;
  bool hasLive([int maxAgeSeconds = 90]) =>
      liveLat != null &&
      liveTime != null &&
      DateTime.now().difference(liveTime!).inSeconds <= maxAgeSeconds;

  /// Second-hand news: another phone saw them (maybe via a third) at this time and place.
  DateTime? gossipTime;
  double? gossipLat, gossipLon;
  String? gossipVia;
  int gossipHops = 0;

  /// Take a sighting from a neighbour if it is newer than what I already know.
  bool absorb(Sighting s, {required String via, DateTime? now}) {
    if (s.hops + 1 > Gossip.maxHops) return false;
    final seen = (now ?? DateTime.now()).subtract(
      Duration(seconds: s.ageSeconds),
    );
    if (gossipTime != null && !seen.isAfter(gossipTime!)) return false;
    gossipTime = seen;
    gossipLat = s.lat;
    gossipLon = s.lon;
    gossipVia = via;
    gossipHops = s.hops + 1;
    return true;
  }

  bool hasGossip([int maxAgeSeconds = 120]) =>
      gossipTime != null &&
      DateTime.now().difference(gossipTime!).inSeconds <= maxAgeSeconds;

  /// Battery level they shared (0-100), when, and whether it was charging.
  int? battery;
  bool charging = false;
  DateTime? batteryAt;

  /// Low and not charging, from a report in the last 20 minutes.
  bool get batteryLow =>
      battery != null &&
      battery! <= 20 &&
      !charging &&
      batteryAt != null &&
      DateTime.now().difference(batteryAt!).inMinutes < 20;

  bool get everSeen => bleSeen || gossipTime != null;

  /// Freshest of: heard directly, or reported by someone else.
  int get secondsSinceSeen {
    final direct = bleSeen ? lastHeard : DateTime.fromMillisecondsSinceEpoch(0);
    final g = gossipTime ?? DateTime.fromMillisecondsSinceEpoch(0);
    final best = direct.isAfter(g) ? direct : g;
    return DateTime.now().difference(best).inSeconds;
  }

  /// This member has sent an SOS (refreshed every 30 s while it is active).
  DateTime? sosAt;
  double? sosLat, sosLon;
  bool get inDistress =>
      sosAt != null && DateTime.now().difference(sosAt!).inMinutes < 15;

  bool silenced = false;
  bool wasMissing = false;

  int get secondsSinceHeard => DateTime.now().difference(lastHeard).inSeconds;
}

/// What each phone shares with herd mates (read over a Bluetooth connection).
Uint8List encodeMemberInfo({
  required String id,
  required String name,
  required bool bellwether,
}) => Uint8List.fromList(
  utf8.encode(
    jsonEncode({'v': 1, 'i': id, 'n': name, 'b': bellwether ? 1 : 0}),
  ),
);

Member? decodeMemberInfo(List<int> bytes) {
  try {
    final m = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    final id = m['i'] as String?;
    if (id == null || id.isEmpty) return null;
    final name = (m['n'] as String?)?.trim() ?? '';
    return Member(
      id: id,
      name: name.isEmpty ? 'Someone' : name,
      isBellwether: m['b'] == 1,
    );
  } catch (_) {
    return null;
  }
}
