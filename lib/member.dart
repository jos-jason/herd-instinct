import 'dart:convert';
import 'dart:typed_data';

import 'package:geolocator/geolocator.dart';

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
      liveLat != null && liveTime != null && DateTime.now().difference(liveTime!).inSeconds <= maxAgeSeconds;

  bool silenced = false;
  bool wasMissing = false;

  int get secondsSinceHeard => DateTime.now().difference(lastHeard).inSeconds;
}

/// What each phone shares with herd mates (read over a Bluetooth connection).
Uint8List encodeMemberInfo({required String id, required String name, required bool bellwether}) =>
    Uint8List.fromList(utf8.encode(jsonEncode({'v': 1, 'i': id, 'n': name, 'b': bellwether ? 1 : 0})));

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
