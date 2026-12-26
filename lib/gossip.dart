import 'dart:convert';
import 'dart:typed_data';

import 'calls.dart';

/// "I saw this person, this long ago, standing about here."
class Sighting {
  Sighting({
    required this.id,
    required this.name,
    required this.ageSeconds,
    required this.lat,
    required this.lon,
    this.hops = 0,
  });
  final String id, name;
  final int ageSeconds;
  final double lat, lon;

  /// How many phones this has already been passed through (0 = the sender saw them directly).
  final int hops;
}

class Gossip {
  static const int maxHops = 3;
  static const int maxAgeSeconds = 300;

  /// Stays under one long Bluetooth read on every phone.
  static const int maxBytes = 480;

  /// Newest sightings first, trimmed until the message fits.
  static Uint8List encode(
    List<Sighting> sightings, {
    List<Call> calls = const [],
    DateTime? now,
  }) {
    final t = now ?? DateTime.now();
    final fresh =
        sightings
            .where((s) => s.ageSeconds <= maxAgeSeconds && s.hops < maxHops)
            .toList()
          ..sort((a, b) => a.ageSeconds.compareTo(b.ageSeconds));
    var take = fresh.length;
    var takeCalls = calls.length;
    while (true) {
      final bytes = utf8.encode(
        jsonEncode({
          'v': 1,
          if (takeCalls > 0)
            'c': [for (final c in calls.take(takeCalls)) c.toGossip(t)],
          's': [
            for (final s in fresh.take(take))
              [
                s.id,
                s.name.length > 12 ? s.name.substring(0, 12) : s.name,
                s.ageSeconds,
                double.parse(s.lat.toStringAsFixed(5)),
                double.parse(s.lon.toStringAsFixed(5)),
                s.hops,
              ],
          ],
        }),
      );
      if (bytes.length <= maxBytes || (take == 0 && takeCalls == 0)) {
        return Uint8List.fromList(bytes);
      }
      // Calls matter most, so drop sightings first.
      if (take > 0) {
        take--;
      } else {
        takeCalls--;
      }
    }
  }

  /// Ignores anything malformed, out of range, or too old rather than trusting it.
  static List<Sighting> decode(List<int> bytes) {
    final out = <Sighting>[];
    try {
      final m = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      for (final raw in (m['s'] as List)) {
        final e = raw as List;
        final id = e[0] as String;
        final name = e[1] as String;
        final age = (e[2] as num).toInt();
        final lat = (e[3] as num).toDouble();
        final lon = (e[4] as num).toDouble();
        final hops = (e[5] as num).toInt();
        if (id.isEmpty || id.length > 32) continue;
        if (age < 0 || age > maxAgeSeconds) continue;
        if (lat.abs() > 90 || lon.abs() > 180) continue;
        if (hops < 0 || hops >= maxHops) continue;
        out.add(
          Sighting(
            id: id,
            name: name,
            ageSeconds: age,
            lat: lat,
            lon: lon,
            hops: hops,
          ),
        );
      }
    } catch (_) {}
    return out;
  }

  /// Safety calls carried in a gossip message (ages turned into this phone's clock).
  static List<Call> decodeCalls(List<int> bytes, {DateTime? now}) {
    final t = now ?? DateTime.now();
    final out = <Call>[];
    try {
      final m = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      for (final raw in (m['c'] as List? ?? const [])) {
        final c = Call.fromGossip(raw as List, now: t);
        if (c != null) out.add(c);
      }
    } catch (_) {}
    return out;
  }
}
