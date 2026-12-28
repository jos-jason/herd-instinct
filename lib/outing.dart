import 'dart:math';

/// How the herd behaves for a kind of outing. Crowds and distance both change how long
/// a missing signal should be believed.
class OutingPreset {
  const OutingPreset(this.id, this.name, this.blurb, this.strayAfter);
  final String id;
  final String name;
  final String blurb;

  /// Seconds with no herd member heard before it counts as straying.
  final int strayAfter;
}

const outingPresets = <OutingPreset>[
  OutingPreset('default', 'Everyday', 'A balanced default', 25),
  OutingPreset('kids', 'Kids at the park', 'Tight: buzz quickly', 15),
  OutingPreset(
    'festival',
    'Festival',
    'Crowds block Bluetooth, so wait longer',
    45,
  ),
  OutingPreset('hike', 'Hike', 'Spread out on a trail', 60),
  OutingPreset('ski', 'Ski day', 'Fast, far apart, long gaps are normal', 90),
];

OutingPreset presetById(String? id) => outingPresets.firstWhere(
  (p) => p.id == id,
  orElse: () => outingPresets.first,
);

/// A circle on the ground. Only this phone knows it; it warns me if I leave it.
class Pasture {
  const Pasture(this.lat, this.lon, this.radius);
  final double lat;
  final double lon;
  final double radius;

  /// Great-circle distance in metres from the centre.
  double distanceTo(double la, double lo) {
    const r = 6371000.0;
    double rad(double d) => d * pi / 180;
    final dLat = rad(la - lat);
    final dLon = rad(lo - lon);
    final a =
        pow(sin(dLat / 2), 2) +
        cos(rad(lat)) * cos(rad(la)) * pow(sin(dLon / 2), 2);
    return 2 * r * asin(min(1.0, sqrt(a)));
  }

  bool contains(double la, double lo) => distanceTo(la, lo) <= radius;
}

const pastureRadii = <int>[50, 100, 250, 500, 1000];
const snoozeMinutes = <int>[15, 30, 60];
