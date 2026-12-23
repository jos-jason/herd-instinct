import 'dart:async';
import 'dart:math' as math;

import 'package:bluetooth_low_energy/bluetooth_low_energy.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Color;
import 'package:flutter_compass/flutter_compass.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibration/vibration.dart';

/// Turns a herd code into a stable 128-bit service UUID so that only phones
/// that typed the same code see each other.
UUID herdUuid(String code) {
  final text = 'herd-instinct:${code.trim().toLowerCase()}';
  final bytes = List<int>.filled(16, 0);
  for (var lane = 0; lane < 4; lane++) {
    var h = 0x811C9DC5 ^ (lane * 0x9E3779B1);
    for (final c in text.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0xFFFFFFFF;
    }
    for (var i = 0; i < 4; i++) {
      bytes[lane * 4 + i] = (h >> (8 * i)) & 0xFF;
    }
  }
  return UUID(bytes);
}

enum HerdStatus { idle, starting, together, straying, alone, error }

class HerdService extends ChangeNotifier {
  /// Seconds with no herd member heard before a member counts as straying.
  static const int strayAfterSeconds = 25;
  static const int memberFreshSeconds = 12;
  static const int rebuzzSeconds = 10;

  final CentralManager _central = CentralManager();
  final PeripheralManager _peripheral = PeripheralManager();

  HerdStatus status = HerdStatus.idle;
  String? error;
  String herdCode = '';
  String myName = '';

  /// Herd members heard recently, keyed by BLE address -> last heard + rssi.
  final Map<String, DateTime> _lastHeard = {};
  final Map<String, int> _rssi = {};

  Position? me;
  Position? lastHerdSpot; // where I stood the last time I heard the herd
  DateTime? lastHerdTime;
  double? heading; // compass, degrees
  DateTime? _lastBuzz;

  StreamSubscription? _discSub, _posSub, _compassSub;
  Timer? _tick, _scanRestart;
  StreamSubscription? _stateSub;
  UUID? _uuid;

  int get membersNearby => _lastHeard.entries
      .where((e) => DateTime.now().difference(e.value).inSeconds <= memberFreshSeconds)
      .length;

  int? get strongestRssi {
    final live = _lastHeard.entries
        .where((e) => DateTime.now().difference(e.value).inSeconds <= memberFreshSeconds)
        .map((e) => _rssi[e.key]!);
    if (live.isEmpty) return null;
    return live.reduce(math.max);
  }

  int get secondsSinceHerd =>
      lastHerdTime == null ? 0 : DateTime.now().difference(lastHerdTime!).inSeconds;

  /// Bearing from me to where the herd was last heard, 0..360 from north.
  double? get bearingToHerd {
    if (me == null || lastHerdSpot == null) return null;
    return Geolocator.bearingBetween(
      me!.latitude, me!.longitude, lastHerdSpot!.latitude, lastHerdSpot!.longitude,
    ) %
        360;
  }

  double? get metresToHerd {
    if (me == null || lastHerdSpot == null) return null;
    return Geolocator.distanceBetween(
      me!.latitude, me!.longitude, lastHerdSpot!.latitude, lastHerdSpot!.longitude,
    );
  }

  /// Angle to draw the arrow, relative to the top of the phone, in radians.
  double? get arrowAngle {
    final b = bearingToHerd;
    if (b == null) return null;
    final h = heading ?? 0;
    return (b - h) * math.pi / 180;
  }

  Future<void> join(String code, String name) async {
    herdCode = code.trim();
    myName = name.trim();
    status = HerdStatus.starting;
    error = null;
    notifyListeners();
    try {
      if (!await _central.authorize() || !await _peripheral.authorize()) {
        throw 'Bluetooth permission is needed to find your herd.';
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        throw 'Location permission is needed to point you back to the herd.';
      }

      if (_central.state != BluetoothLowEnergyState.poweredOn) {
        throw 'Turn Bluetooth on so your phone can find the herd.';
      }
      if (defaultTargetPlatform == TargetPlatform.android) {
        await Permission.notification.request(); // shows the "watching" notice
      }
      final uuid = herdUuid(herdCode);
      _uuid = uuid;
      await _peripheral.startAdvertising(
        Advertisement(name: myName.isEmpty ? null : myName, serviceUUIDs: [uuid]),
      );
      _discSub = _central.discovered.listen(_onDiscovered);
      await _central.startDiscovery(serviceUUIDs: [uuid]);

      _posSub = Geolocator.getPositionStream(locationSettings: _locationSettings())
          .listen((p) {
        me = p;
        notifyListeners();
      });
      _compassSub = FlutterCompass.events?.listen((e) {
        heading = e.heading;
        notifyListeners();
      });
      _tick = Timer.periodic(const Duration(seconds: 1), (_) => _evaluate());
      _scanRestart = Timer.periodic(const Duration(minutes: 5), (_) => _restartScan());
      _stateSub = _central.stateChanged.listen((e) {
        if (e.state == BluetoothLowEnergyState.poweredOn) {
          _restartAdvertising();
          _restartScan();
        }
      });
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('code', herdCode);
      await prefs.setString('name', myName);
      status = HerdStatus.alone;
      notifyListeners();
    } catch (e) {
      error = e.toString();
      status = HerdStatus.error;
      await _stopRadios();
      notifyListeners();
    }
  }

  LocationSettings _locationSettings() {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        // A foreground service keeps the app (and Bluetooth) alive with the screen off.
        return AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 3,
          foregroundNotificationConfig: const ForegroundNotificationConfig(
            notificationTitle: 'Herd Instinct',
            notificationText: 'Keeping an eye on your herd',
            notificationChannelName: 'Herd watch',
            enableWakeLock: true,
            setOngoing: true,
            color: Color(0xFF9FD18B),
          ),
        );
      case TargetPlatform.iOS:
        // Background location is what keeps iOS from suspending the app.
        return AppleSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 3,
          activityType: ActivityType.fitness,
          pauseLocationUpdatesAutomatically: false,
          allowBackgroundLocationUpdates: true,
          showBackgroundLocationIndicator: true,
        );
      default:
        return const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 3);
    }
  }

  Future<void> _restartScan() async {
    try {
      await _central.stopDiscovery();
      await _central.startDiscovery(serviceUUIDs: [_uuid!]);
    } catch (_) {}
  }

  Future<void> _restartAdvertising() async {
    try {
      await _peripheral.stopAdvertising();
      await _peripheral.startAdvertising(Advertisement(
          name: myName.isEmpty ? null : myName, serviceUUIDs: [_uuid!]));
    } catch (_) {}
  }

  /// Rejoin the last herd after the app was closed or the phone restarted.
  Future<void> rejoinIfSaved() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString('code');
    if (code != null && code.isNotEmpty) {
      await join(code, prefs.getString('name') ?? '');
    }
  }

  void _onDiscovered(DiscoveredEventArgs e) {
    final id = e.peripheral.uuid.toString();
    _lastHeard[id] = DateTime.now();
    _rssi[id] = e.rssi;
    lastHerdTime = DateTime.now();
    if (me != null) lastHerdSpot = me;
  }

  void _evaluate() {
    final near = membersNearby > 0;
    final before = status;
    if (near) {
      status = HerdStatus.together;
      // Keep refreshing the spot while we are with the herd.
      if (me != null) lastHerdSpot = me;
    } else if (lastHerdTime == null) {
      status = HerdStatus.alone; // never met the herd yet; nothing to stray from
    } else if (secondsSinceHerd >= strayAfterSeconds) {
      status = HerdStatus.straying;
      _buzzIfDue();
    } else {
      status = before == HerdStatus.straying ? HerdStatus.straying : HerdStatus.together;
    }
    notifyListeners();
  }

  Future<void> _buzzIfDue() async {
    final now = DateTime.now();
    if (_lastBuzz != null && now.difference(_lastBuzz!).inSeconds < rebuzzSeconds) return;
    _lastBuzz = now;
    if (await Vibration.hasVibrator()) {
      Vibration.vibrate(pattern: [0, 400, 150, 400, 150, 700]);
    }
  }

  /// For testing the buzz and arrow without a second phone.
  void debugForceStray() {
    lastHerdTime = DateTime.now().subtract(const Duration(seconds: strayAfterSeconds + 1));
    _lastHeard.clear();
    lastHerdSpot ??= me;
    _evaluate();
  }

  Future<void> _stopRadios() async {
    await _discSub?.cancel();
    await _posSub?.cancel();
    await _compassSub?.cancel();
    _tick?.cancel();
    _scanRestart?.cancel();
    await _stateSub?.cancel();
    try {
      await _central.stopDiscovery();
      await _peripheral.stopAdvertising();
    } catch (_) {}
  }

  Future<void> leave() async {
    await _stopRadios();
    (await SharedPreferences.getInstance()).remove('code');
    _lastHeard.clear();
    _rssi.clear();
    lastHerdTime = null;
    lastHerdSpot = null;
    status = HerdStatus.idle;
    notifyListeners();
  }
}
