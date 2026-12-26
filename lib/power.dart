import 'package:geolocator/geolocator.dart';

/// How hard the phone works to know where it is.
///
/// Most of a walk the herd is together and Bluetooth is doing the real work, so
/// the phone only needs a rough, cheap position now and then. The expensive GPS
/// and compass only wake up when someone is (or is about to be) lost.
enum GpsMode { sleepy, alert }

class PowerPolicy {
  /// Stay in alert this long after the last reason for it, so brief signal
  /// flicker doesn't bounce the GPS on and off.
  static const Duration calmHold = Duration(seconds: 20);

  static GpsMode decide({
    required bool needsFast,
    required GpsMode current,
    required Duration calmFor,
  }) {
    if (needsFast) return GpsMode.alert;
    if (current == GpsMode.alert && calmFor < calmHold) return GpsMode.alert;
    return GpsMode.sleepy;
  }

  static LocationAccuracy accuracy(GpsMode m) =>
      m == GpsMode.alert ? LocationAccuracy.high : LocationAccuracy.low;

  static int distanceFilter(GpsMode m) => m == GpsMode.alert ? 5 : 30;

  static Duration androidInterval(GpsMode m) =>
      Duration(seconds: m == GpsMode.alert ? 3 : 30);

  /// The compass is only needed to draw an arrow.
  static bool compassWanted(GpsMode m) => m == GpsMode.alert;

  /// Whether to send my position to the relay server now.
  static bool shouldPublish({
    required GpsMode mode,
    required Duration sinceLast,
    required double movedMetres,
  }) {
    if (mode == GpsMode.alert) {
      return (sinceLast.inSeconds >= 5 && movedMetres >= 5) ||
          sinceLast.inSeconds >= 20;
    }
    return (sinceLast.inSeconds >= 60 && movedMetres >= 25) ||
        sinceLast.inMinutes >= 5;
  }
}
