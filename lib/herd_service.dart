import 'dart:async';
import 'dart:math';
import 'dart:math' as math;

import 'package:bluetooth_low_energy/bluetooth_low_energy.dart';
import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Color;
import 'package:flutter_compass/flutter_compass.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibration/vibration.dart';

import 'package:audioplayers/audioplayers.dart';

import 'calls.dart';
import 'gossip.dart';
import 'herd_crypto.dart';
import 'member.dart';
import 'outing.dart';
import 'power.dart';
import 'relay.dart';

/// Turns a herd code into a stable 128-bit service UUID so that only phones
/// that typed the same code see each other.
UUID herdUuid(String code) {
  final text = 'herd-instinct:${normalizeCode(code)}';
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

final UUID _infoUuid = UUID.fromString('6f1d4e01-5a1c-4b7e-9d33-3a8c2f0e7b10');
final UUID _gossipUuid = UUID.fromString(
  '6f1d4e02-5a1c-4b7e-9d33-3a8c2f0e7b10',
);

class HerdService extends ChangeNotifier {
  /// Default seconds with no herd member heard before a member counts as straying.
  static const int strayAfterSeconds = 25;

  // ---- Outing: preset, snooze, pasture ------------------------------------------
  OutingPreset preset = outingPresets.first;
  int get strayAfter => preset.strayAfter;

  /// Quiet until this time: no stray or missing-member buzzing (SOS and calls still work).
  DateTime? snoozedUntil;
  bool get snoozed =>
      snoozedUntil != null && DateTime.now().isBefore(snoozedUntil!);

  Pasture? pasture;
  bool _wasOutside = false;
  bool get outsidePasture {
    final p = pasture;
    final m = me;
    return p != null && m != null && !p.contains(m.latitude, m.longitude);
  }

  double? get metresFromPastureCentre {
    final p = pasture;
    final m = me;
    return p == null || m == null
        ? null
        : p.distanceTo(m.latitude, m.longitude);
  }

  Future<void> _loadOuting(SharedPreferences prefs) async {
    preset = presetById(prefs.getString('preset'));
    final la = prefs.getDouble('pastureLat');
    final lo = prefs.getDouble('pastureLon');
    final r = prefs.getDouble('pastureR');
    pasture = la == null || lo == null || r == null ? null : Pasture(la, lo, r);
  }

  Future<void> setPreset(OutingPreset p) async {
    preset = p;
    outingFrom = null;
    (await SharedPreferences.getInstance()).setString('preset', p.id);
    _resendOutingIfShared();
    notifyListeners();
  }

  void snooze(int minutes) {
    snoozedUntil = DateTime.now().add(Duration(minutes: minutes));
    notifyListeners();
  }

  void endSnooze() {
    snoozedUntil = null;
    notifyListeners();
  }

  /// Draw the pasture around where I am standing now.
  Future<bool> setPastureHere(double radius) async {
    final m = me;
    if (m == null) return false;
    pasture = Pasture(m.latitude, m.longitude, radius);
    _wasOutside = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('pastureLat', m.latitude);
    await prefs.setDouble('pastureLon', m.longitude);
    await prefs.setDouble('pastureR', radius);
    outingFrom = null;
    _resendOutingIfShared();
    notifyListeners();
    return true;
  }

  Future<void> clearPasture() async {
    pasture = null;
    _wasOutside = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('pastureLat');
    await prefs.remove('pastureLon');
    await prefs.remove('pastureR');
    outingFrom = null;
    _resendOutingIfShared();
    notifyListeners();
  }

  /// Buzz once when I step outside the pasture; again only after I come back and leave.
  void _checkPasture() {
    final out = outsidePasture;
    if (out && !_wasOutside && !snoozed) {
      _buzz([0, 500, 200, 500]);
    }
    _wasOutside = out;
  }

  @visibleForTesting
  void debugCheckPasture() => _checkPasture();

  // ---- Battery sharing -------------------------------------------------------------

  /// My own battery, as last read.
  int? myBattery;
  bool myCharging = false;
  Timer? _batteryTimer;
  DateTime? _lastBatterySent;
  int? _lastBatteryLevelSent;

  /// Tests replace this so no plugin is needed.
  @visibleForTesting
  Future<({int level, bool charging})?> Function() batteryReader = () async {
    try {
      final b = Battery();
      final level = await b.batteryLevel;
      final st = await b.batteryState;
      return (
        level: level,
        charging: st == BatteryState.charging || st == BatteryState.full,
      );
    } catch (_) {
      return null;
    }
  };

  /// Read my battery every 2 minutes and tell the herd every 5 minutes, or at once
  /// when it drops to 20, 10 or 5 percent or starts charging.
  Future<void> shareBatteryIfDue() async {
    final r = await batteryReader();
    if (r == null) return;
    myBattery = r.level;
    final wasCharging = myCharging;
    myCharging = r.charging;
    final now = DateTime.now();
    final last = _lastBatteryLevelSent;
    bool crossed(int t) => last != null && last > t && r.level <= t;
    final due =
        _lastBatterySent == null ||
        now.difference(_lastBatterySent!).inMinutes >= 5 ||
        crossed(20) ||
        crossed(10) ||
        crossed(5) ||
        wasCharging != r.charging;
    if (due && myId.isNotEmpty) {
      _lastBatterySent = now;
      _lastBatteryLevelSent = r.level;
      _sendCall(
        _make(CallKind.battery, data: encodeBattery(r.level, r.charging)),
      );
    }
    notifyListeners();
  }

  List<Member> get membersLowBattery =>
      members.values.where((m) => m.batteryLow).toList();

  final Set<String> _lowNotified = {};
  void _onBattery(Call c) {
    final b = decodeBattery(c.data);
    if (b == null) return;
    final m = _memberFor(c.from, c.fromName);
    if (m.batteryAt != null && !c.at.isAfter(m.batteryAt!)) return;
    m
      ..battery = b.level
      ..charging = b.charging
      ..batteryAt = c.at;
    if (m.batteryLow) {
      if (_lowNotified.add(m.id) && isBellwether && !snoozed) {
        _buzz([0, 250, 120, 250]);
      }
    } else {
      _lowNotified.remove(m.id);
    }
  }

  @visibleForTesting
  List<Call> debugOutgoingCalls() => _calls.outgoing(DateTime.now());

  // ---- Sharing the outing with the herd (Bellwether) ------------------------------

  /// Bellwether: the herd follows my preset and pasture, re-sent every 5 minutes for late joiners.
  bool outingShared = false;
  Timer? _outingTimer;

  /// Member: who set my preset and pasture (null when I set them myself).
  String? outingFrom;

  void shareOuting() {
    if (!isBellwether) return;
    outingShared = true;
    _sendCall(_make(CallKind.outing, data: encodeOuting(preset, pasture)));
    _outingTimer?.cancel();
    _outingTimer = Timer.periodic(
      const Duration(minutes: 5),
      (_) => _sendCall(
        _make(CallKind.outing, data: encodeOuting(preset, pasture)),
      ),
    );
    notifyListeners();
  }

  void stopSharingOuting() {
    outingShared = false;
    _outingTimer?.cancel();
    notifyListeners();
  }

  void _resendOutingIfShared() {
    if (outingShared && isBellwether) shareOuting();
  }

  /// Only the Bellwether (a member I know to be one) can change my preset and pasture.
  Future<void> _adoptOuting(Call c) async {
    final known = members[c.from];
    if (known == null || !known.isBellwether) return;
    final o = decodeOuting(c.data);
    if (o == null) return;
    final changed =
        o.preset.id != preset.id ||
        (o.pasture?.lat != pasture?.lat) ||
        (o.pasture?.lon != pasture?.lon) ||
        (o.pasture?.radius != pasture?.radius);
    outingFrom = c.fromName;
    if (!changed) {
      notifyListeners();
      return;
    }
    preset = o.preset;
    pasture = o.pasture;
    _wasOutside = outsidePasture;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('preset', preset.id);
    if (pasture == null) {
      await prefs.remove('pastureLat');
      await prefs.remove('pastureLon');
      await prefs.remove('pastureR');
    } else {
      await prefs.setDouble('pastureLat', pasture!.lat);
      await prefs.setDouble('pastureLon', pasture!.lon);
      await prefs.setDouble('pastureR', pasture!.radius);
    }
    _buzz([0, 200, 100, 200]);
    notifyListeners();
  }

  /// Where I believe a member is, if I have reasonably fresh knowledge.
  ({double lat, double lon})? _freshPosition(Member m) {
    if (m.hasLive()) return (lat: m.liveLat!, lon: m.liveLon!);
    if (m.hasGossip(120)) return (lat: m.gossipLat!, lon: m.gossipLon!);
    if (m.bleSeen && m.secondsSinceHeard <= memberFreshSeconds && me != null) {
      return (
        lat: me!.latitude,
        lon: me!.longitude,
      ); // in Bluetooth range of me
    }
    return null;
  }

  /// Bellwether: members whose latest known position is outside the pasture.
  List<Member> get membersOutsidePasture {
    final p = pasture;
    if (!isBellwether || p == null) return const [];
    return members.values.where((m) {
      final pos = _freshPosition(m);
      return pos != null && !p.contains(pos.lat, pos.lon);
    }).toList();
  }

  final Set<String> _outsideBefore = {};
  void _checkMembersOutside() {
    final out = membersOutsidePasture.map((m) => m.id).toSet();
    final fresh = out.difference(_outsideBefore);
    _outsideBefore
      ..clear()
      ..addAll(out);
    if (fresh.isNotEmpty && !snoozed) _buzz([0, 250, 120, 250]);
  }

  static const int memberFreshSeconds = 12;
  static const int rebuzzSeconds = 10;
  static const int bellwetherRebuzzSeconds = 30;

  late final CentralManager _central = CentralManager();
  late final PeripheralManager _peripheral = PeripheralManager();

  HerdStatus status = HerdStatus.idle;
  String? error;
  String herdCode = '';
  String myName = '';
  bool isBellwether = false;
  String myId = '';

  /// Identified herd mates by member id, and which Bluetooth addresses are whom.
  final Map<String, Member> members = {};
  final Map<String, String> _addrToId = {};
  final Map<String, DateTime> _identifyFailedAt = {};
  bool _identifying =
      false; // true while any Bluetooth connection of mine is open

  // Gossip: who saw whom, passed phone to phone
  final Map<String, Peripheral> _peripherals = {};
  final Map<String, DateTime> _lastGossipAt = {};
  Timer? _gossipTimer;
  StreamSubscription? _readReqSub;
  DateTime? _lastGossipRead;
  static const int gossipSleepySeconds = 45;
  static const int gossipAlertSeconds = 15;
  DateTime? _lastBellwetherBuzz;

  // Power management
  GpsMode gpsMode = GpsMode.sleepy;
  DateTime _calmSince = DateTime.now();

  // Optional internet relay for live positions
  bool relayEnabled = false;
  String relayUrl = '';
  bool relayConnected = false;
  RelayClient? _relay;
  DateTime? _lastPublish;
  Position? _lastPublished;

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
      .where(
        (e) =>
            DateTime.now().difference(e.value).inSeconds <= memberFreshSeconds,
      )
      .length;

  int? get strongestRssi {
    final live = _lastHeard.entries
        .where(
          (e) =>
              DateTime.now().difference(e.value).inSeconds <=
              memberFreshSeconds,
        )
        .map((e) => _rssi[e.key]!);
    if (live.isEmpty) return null;
    return live.reduce(math.max);
  }

  int get secondsSinceHerd => lastHerdTime == null
      ? 0
      : DateTime.now().difference(lastHerdTime!).inSeconds;

  /// Where to point a straying phone: the freshest live position of a herd mate
  /// if the relay has one, otherwise the spot where the herd was last heard.
  ({double lat, double lon})? get _herdTarget {
    if (me != null) {
      ({double lat, double lon})? best;
      var bestDist = double.infinity;
      for (final m in members.values) {
        if (!m.hasLive()) continue;
        final d = Geolocator.distanceBetween(
          me!.latitude,
          me!.longitude,
          m.liveLat!,
          m.liveLon!,
        );
        if (d < bestDist) {
          bestDist = d;
          best = (lat: m.liveLat!, lon: m.liveLon!);
        }
      }
      if (best != null) return best;
    }
    final s = lastHerdSpot;
    return s == null ? null : (lat: s.latitude, lon: s.longitude);
  }

  bool get pointingAtLiveHerd => members.values.any((m) => m.hasLive());

  /// Bearing from me to the herd, 0..360 from north.
  double? get bearingToHerd {
    final t = _herdTarget;
    if (me == null || t == null) return null;
    return Geolocator.bearingBetween(
          me!.latitude,
          me!.longitude,
          t.lat,
          t.lon,
        ) %
        360;
  }

  double? get metresToHerd {
    final t = _herdTarget;
    if (me == null || t == null) return null;
    return Geolocator.distanceBetween(
      me!.latitude,
      me!.longitude,
      t.lat,
      t.lon,
    );
  }

  /// Angle to draw the arrow, relative to the top of the phone, in radians.
  double? get arrowAngle {
    final b = bearingToHerd;
    if (b == null) return null;
    final h = heading;
    if (h == null) return null;
    return (b - h) * math.pi / 180;
  }

  Future<void> join(String code, String name, {bool bellwether = false}) async {
    herdCode = code.trim();
    myName = name.trim();
    isBellwether = bellwether;
    status = HerdStatus.starting;
    error = null;
    advertiseError = null;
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
      final prefs = await SharedPreferences.getInstance();
      await _loadOuting(prefs);
      myId = prefs.getString('id') ?? _newId();
      await prefs.setString('id', myId);
      await _peripheral.removeAllServices();
      await _peripheral.addService(
        GATTService(
          uuid: uuid,
          isPrimary: true,
          includedServices: [],
          characteristics: [
            GATTCharacteristic.immutable(
              uuid: _infoUuid,
              value: encodeMemberInfo(
                id: myId,
                name: myName,
                bellwether: isBellwether,
              ),
              descriptors: [],
            ),
            GATTCharacteristic.mutable(
              uuid: _gossipUuid,
              properties: [GATTCharacteristicProperty.read],
              permissions: [GATTCharacteristicPermission.read],
              descriptors: [],
            ),
          ],
        ),
      );
      _readReqSub = _peripheral.characteristicReadRequested.listen(
        _onReadRequested,
      );
      // Scan first: looking for the herd must never wait on advertising.
      _discSub = _central.discovered.listen(_onDiscovered);
      await _central.startDiscovery(serviceUUIDs: [uuid]);
      await _advertise(uuid);

      _startPosition();
      _restartTick();
      shareBatteryIfDue();
      _batteryTimer = Timer.periodic(
        const Duration(minutes: 2),
        (_) => shareBatteryIfDue(),
      );
      _gossipTimer = Timer.periodic(
        const Duration(seconds: 5),
        (_) => _gossipRound(),
      );
      _scanRestart = Timer.periodic(
        const Duration(minutes: 5),
        (_) => _restartScan(),
      );
      _stateSub = _central.stateChanged.listen((e) {
        if (e.state == BluetoothLowEnergyState.poweredOn) {
          _restartAdvertising();
          _restartScan();
        }
      });
      await prefs.setString('code', herdCode);
      await prefs.setBool('bell', isBellwether);
      _startRelay();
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

  void _startPosition() {
    _posSub?.cancel();
    _posSub =
        Geolocator.getPositionStream(
          locationSettings: _locationSettings(gpsMode),
        ).listen(
          (p) {
            me = p;
            _maybePublish();
            notifyListeners();
          },
          onError: (_) {},
        ); // e.g. location switched off: keep running on Bluetooth
    _setCompass(PowerPolicy.compassWanted(gpsMode));
  }

  void _setCompass(bool on) {
    if (on && _compassSub == null) {
      _compassSub = FlutterCompass.events?.listen((e) {
        heading = e.heading;
        notifyListeners();
      });
    } else if (!on && _compassSub != null) {
      _compassSub!.cancel();
      _compassSub = null;
      heading = null; // a stale heading would draw the arrow the wrong way
    }
  }

  /// Checking once every few seconds is plenty while the herd is together, and lets the CPU idle.
  void _restartTick() {
    _tick?.cancel();
    final secs = gpsMode == GpsMode.alert ? 1 : 4;
    _tick = Timer.periodic(Duration(seconds: secs), (_) => _evaluate());
  }

  /// Chooses cheap or precise location depending on whether anyone is lost.
  void _updateGpsMode() {
    final fading =
        membersNearby == 0 && lastHerdTime != null && secondsSinceHerd >= 8;
    final needsFast =
        status == HerdStatus.straying ||
        fading ||
        sosActive ||
        membersInDistress.isNotEmpty ||
        (isBellwether && membersMissing.isNotEmpty);
    if (needsFast) _calmSince = DateTime.now();
    final next = PowerPolicy.decide(
      needsFast: needsFast,
      current: gpsMode,
      calmFor: DateTime.now().difference(_calmSince),
    );
    if (next != gpsMode) {
      gpsMode = next;
      _startPosition();
      _restartTick();
    }
  }

  LocationSettings _locationSettings(GpsMode mode) {
    final accuracy = PowerPolicy.accuracy(mode);
    final filter = PowerPolicy.distanceFilter(mode);
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        // A foreground service keeps the app (and Bluetooth) alive with the screen off.
        return AndroidSettings(
          accuracy: accuracy,
          distanceFilter: filter,
          intervalDuration: PowerPolicy.androidInterval(mode),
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
        // Background location is what keeps iOS from suspending the app; low accuracy
        // uses Wi-Fi/cell instead of the GPS chip, which is far cheaper.
        return AppleSettings(
          accuracy: accuracy,
          distanceFilter: filter,
          activityType: ActivityType.fitness,
          pauseLocationUpdatesAutomatically: false,
          allowBackgroundLocationUpdates: true,
          showBackgroundLocationIndicator: true,
        );
      default:
        return LocationSettings(accuracy: accuracy, distanceFilter: filter);
    }
  }

  // ---- Optional live relay -------------------------------------------------

  Future<void> setRelay(bool enabled, String url) async {
    relayEnabled = enabled;
    relayUrl = url.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('relayOn', enabled);
    await prefs.setString('relayUrl', relayUrl);
    _stopRelay();
    if (enabled &&
        validRelayUrl(relayUrl) &&
        status != HerdStatus.idle &&
        status != HerdStatus.error) {
      _startRelay();
    }
    notifyListeners();
  }

  Future<void> loadRelayPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    relayEnabled = prefs.getBool('relayOn') ?? false;
    relayUrl = prefs.getString('relayUrl') ?? '';
    allowBaa = prefs.getBool('allowBaa') ?? true;
    notifyListeners();
  }

  int _relayGen = 0;

  Future<void> _startRelay() async {
    if (!relayEnabled || !validRelayUrl(relayUrl)) return;
    final gen = ++_relayGen;
    // Deriving the key takes a moment on purpose (it makes guessing codes slower).
    final crypto = await HerdCrypto.derive(herdCode);
    if (gen != _relayGen) return; // left the herd or changed settings meanwhile
    _relay = RelayClient(
      url: relayUrl,
      crypto: crypto,
      id: myId,
      name: myName,
      bellwether: isBellwether,
      onPeer: _onRelayPeer,
      onGone: (id) {
        members[id]
          ?..liveLat = null
          ..liveLon = null;
        notifyListeners();
      },
      onCall: (c) => _onCall(c, viaRelay: true),
      onConnected: (c) {
        relayConnected = c;
        if (c) _lastPublish = null; // share my position straight away
        notifyListeners();
      },
    )..start();
  }

  void _stopRelay() {
    _relayGen++;
    _relay?.stop();
    _relay = null;
    relayConnected = false;
    for (final m in members.values) {
      m
        ..liveLat = null
        ..liveLon = null;
    }
  }

  void _onRelayPeer(PeerUpdate u) {
    final m = members.putIfAbsent(
      u.id,
      () =>
          Member(id: u.id, name: u.name, isBellwether: u.bellwether)
            ..lastHeard = DateTime.fromMillisecondsSinceEpoch(0),
    );
    if (u.lat != null &&
        u.lon != null &&
        (m.liveTime == null ||
            (u.time ?? DateTime.now()).isAfter(m.liveTime!))) {
      m
        ..liveLat = u.lat
        ..liveLon = u.lon
        ..liveTime = u.time ?? DateTime.now();
    }
    notifyListeners();
  }

  void _maybePublish() {
    final r = _relay;
    final pos = me;
    if (r == null || !r.connected || pos == null) return;
    final now = DateTime.now();
    final moved = _lastPublished == null
        ? 1e9
        : Geolocator.distanceBetween(
            _lastPublished!.latitude,
            _lastPublished!.longitude,
            pos.latitude,
            pos.longitude,
          );
    final since = _lastPublish == null
        ? const Duration(days: 1)
        : now.difference(_lastPublish!);
    if (PowerPolicy.shouldPublish(
      mode: gpsMode,
      sinceLast: since,
      movedMetres: moved,
    )) {
      r.sendPos(pos.latitude, pos.longitude, pos.accuracy);
      _lastPublish = now;
      _lastPublished = pos;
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
      await _advertise(_uuid!);
    } catch (_) {}
  }

  /// Advertises only the herd's service id. No device name: on Android the plugin
  /// renames the phone's Bluetooth adapter to advertise a name and then waits for a
  /// "name changed" signal that never comes when the name is already the same, which
  /// hung joining. Names travel over the GATT info characteristic instead.
  Future<void> _advertise(UUID uuid) async {
    try {
      await _peripheral
          .startAdvertising(Advertisement(serviceUUIDs: [uuid]))
          .timeout(const Duration(seconds: 8));
    } catch (e) {
      advertiseError = 'Others may not see this phone yet ($e)';
    }
  }

  /// Set when this phone could not advertise (it can still look for others).
  String? advertiseError;

  /// Rejoin the last herd after the app was closed or the phone restarted.
  Future<void> rejoinIfSaved() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString('code');
    if (code != null && code.isNotEmpty) {
      await join(
        code,
        prefs.getString('name') ?? '',
        bellwether: prefs.getBool('bell') ?? false,
      );
    }
  }

  static String _newId() {
    final r = Random.secure();
    return List.generate(
      8,
      (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  void _onDiscovered(DiscoveredEventArgs e) {
    final addr = e.peripheral.uuid.toString();
    final now = DateTime.now();
    _lastHeard[addr] = now;
    _rssi[addr] = e.rssi;
    _peripherals[addr] = e.peripheral;
    lastHerdTime = now;
    if (me != null) lastHerdSpot = me;

    final id = _addrToId[addr];
    final member = id == null ? null : members[id];
    if (member != null) {
      member
        ..bleSeen = true
        ..lastHeard = now
        ..rssi = e.rssi
        ..lastSpot = me ?? member.lastSpot;
    } else if (!_identifying) {
      final failed = _identifyFailedAt[addr];
      if (failed == null || now.difference(failed).inSeconds > 20) {
        _identify(e.peripheral, addr);
      }
    }
  }

  /// Connects briefly to a herd mate, reads one characteristic, and disconnects.
  /// Only one connection at a time; returns null on any failure.
  Future<Uint8List?> _readChar(Peripheral p, UUID charUuid) async {
    if (_identifying) return null;
    _identifying = true;
    try {
      await _central.connect(p).timeout(const Duration(seconds: 10));
      final services = await _central
          .discoverGATT(p)
          .timeout(const Duration(seconds: 10));
      final svc = services.firstWhere(
        (x) => x.uuid.toString() == _uuid.toString(),
      );
      final ch = svc.characteristics.firstWhere(
        (c) => c.uuid.toString() == charUuid.toString(),
      );
      return await _central
          .readCharacteristic(p, ch)
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      return null;
    } finally {
      try {
        await _central.disconnect(p);
      } catch (_) {}
      _identifying = false;
    }
  }

  /// Reads a new herd mate's name, id and role.
  Future<void> _identify(Peripheral p, String addr) async {
    final bytes = await _readChar(p, _infoUuid);
    final info = bytes == null ? null : decodeMemberInfo(bytes);
    if (info == null || info.id == myId) {
      _identifyFailedAt[addr] = DateTime.now();
      return;
    }
    _addrToId[addr] = info.id;
    final known = members[info.id];
    if (known == null) {
      members[info.id] = info
        ..bleSeen = true
        ..lastHeard = DateTime.now()
        ..rssi = _rssi[addr] ?? 0
        ..lastSpot = me;
    } else {
      known
        ..bleSeen = true
        ..lastHeard = DateTime.now()
        ..silenced = false
        ..lastSpot = me ?? known.lastSpot;
    }
    notifyListeners();
  }

  // ---- Safety calls ------------------------------------------------------------

  bool allowBaa = true;
  bool sosActive = false;
  Timer? _sosTimer;
  final CallBook _calls = CallBook();

  /// Someone is asking my phone to make noise (name of the caller).
  String? baaFrom;
  String? _baaFromId;
  Timer? _baaTimer;
  AudioPlayer? _player;

  /// Tests switch this off so no audio plugin is needed.
  @visibleForTesting
  bool playSounds = true;

  /// Roll call, Bellwether side.
  DateTime? rollStartedAt;
  final Map<String, DateTime> rollReplies = {};

  /// Roll call, member side.
  String? rollFromName;
  DateTime? rollReceivedAt;

  List<Member> get membersInDistress =>
      members.values.where((m) => m.inDistress).toList();

  Future<void> setAllowBaa(bool v) async {
    allowBaa = v;
    (await SharedPreferences.getInstance()).setBool('allowBaa', v);
    if (!v) await stopBaa(notifyCaller: false);
    notifyListeners();
  }

  Call _make(String kind, {String? to, String? data}) => Call(
    kind: kind,
    from: myId,
    fromName: myName.isEmpty ? 'Someone' : myName,
    nonce: Call.newNonce(),
    at: DateTime.now(),
    to: to,
    lat: me?.latitude,
    lon: me?.longitude,
    data: data,
  );

  /// Send a call over the internet relay (if on) and queue it for Bluetooth gossip.
  void _sendCall(Call c) {
    _calls.addOwn(c, DateTime.now());
    _relay?.sendCall(c);
    notifyListeners();
  }

  void startSos() {
    if (sosActive) return;
    sosActive = true;
    _sendCall(_make(CallKind.sos));
    _sosTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _sendCall(_make(CallKind.sos)),
    );
    _updateGpsMode(); // precise location while help may be needed
    notifyListeners();
  }

  void cancelSos() {
    if (!sosActive) return;
    sosActive = false;
    _sosTimer?.cancel();
    _sendCall(_make(CallKind.sosOff));
  }

  /// Bellwether: make one member's phone play a loud sound.
  void sendBaa(Member m) => _sendCall(_make(CallKind.baa, to: m.id));

  void startRollCall() {
    rollStartedAt = DateTime.now();
    rollReplies.clear();
    _sendCall(_make(CallKind.roll));
  }

  void closeRollCall() {
    rollStartedAt = null;
    notifyListeners();
  }

  /// Who answered the roll call, and who has not yet.
  ({List<Member> here, List<Member> missing}) get rollResult {
    final here = <Member>[], missing = <Member>[];
    for (final m in members.values) {
      (rollReplies.containsKey(m.id) ? here : missing).add(m);
    }
    return (here: here, missing: missing);
  }

  Member _memberFor(String id, String name) => members.putIfAbsent(
    id,
    () =>
        Member(id: id, name: name, isBellwether: false)
          ..lastHeard = DateTime.fromMillisecondsSinceEpoch(0),
  );

  Future<void> _buzz(List<int> pattern) async {
    try {
      if (await Vibration.hasVibrator()) Vibration.vibrate(pattern: pattern);
    } catch (_) {}
  }

  /// A call arrived, by relay or Bluetooth. Handled once; passed on to the other channel.
  void _onCall(Call c, {required bool viaRelay}) {
    final now = DateTime.now();
    if (c.from == myId || myId.isEmpty) return;
    if (!_calls.accept(c, now)) return;

    switch (c.kind) {
      case CallKind.sos:
        final m = _memberFor(c.from, c.fromName);
        final wasInDistress = m.inDistress;
        m.sosAt = c.at;
        if (c.lat != null && c.lon != null) {
          m.sosLat = c.lat;
          m.sosLon = c.lon;
        }
        if (!wasInDistress) {
          _buzz([0, 700, 200, 700, 200, 700, 200, 1200]);
          _updateGpsMode();
        }
      case CallKind.sosOff:
        members[c.from]?.sosAt = null;
      case CallKind.baa:
        if (c.to == myId && allowBaa) _startBaa(c);
      case CallKind.roll:
        rollFromName = c.fromName;
        rollReceivedAt = now;
        _buzz([0, 200, 100, 200]);
        _sendCall(_make(CallKind.here, to: c.from)); // checking in
      case CallKind.outing:
        _adoptOuting(c);
      case CallKind.battery:
        _onBattery(c);
      case CallKind.here:
        if (c.to == myId) {
          if (rollStartedAt != null) rollReplies[c.from] = now;
          final m = _memberFor(c.from, c.fromName);
          if (c.lat != null && c.lon != null) {
            m.absorb(
              Sighting(
                id: c.from,
                name: c.fromName,
                ageSeconds: 0,
                lat: c.lat!,
                lon: c.lon!,
              ),
              via: c.fromName,
              now: now,
            );
          }
        }
    }

    // Pass it on: to Bluetooth neighbours (outbox) and, if we are online, to the relay.
    _calls.queue(c);
    if (!viaRelay) _relay?.sendCall(c);
    notifyListeners();
  }

  /// Lets tests feed a call in as if it had arrived.
  @visibleForTesting
  void debugReceiveCall(Call c, {bool viaRelay = false}) =>
      _onCall(c, viaRelay: viaRelay);

  Future<void> _startBaa(Call c) async {
    baaFrom = c.fromName;
    _baaFromId = c.from;
    notifyListeners();
    _baaTimer?.cancel();
    var ticks = 0;
    _buzz([0, 800, 300, 800]);
    _baaTimer = Timer.periodic(const Duration(seconds: 3), (t) {
      ticks++;
      if (ticks >= 10) {
        stopBaa(); // gives up after 30 s so a pocketed phone doesn't bleat forever
        return;
      }
      _buzz([0, 800, 300, 800]);
    });
    if (!playSounds) return;
    try {
      _player ??= AudioPlayer();
      await _player!.setReleaseMode(ReleaseMode.loop);
      await _player!.setVolume(1.0);
      await _player!.play(AssetSource('sound/baa.wav'));
    } catch (_) {}
  }

  Future<void> _stopBaaSound() async {
    _baaTimer?.cancel();
    if (!playSounds) return;
    try {
      await _player?.stop();
    } catch (_) {}
  }

  /// Dismiss the Baa and let the caller know I'm here.
  Future<void> stopBaa({bool notifyCaller = true}) async {
    if (baaFrom == null) return;
    final callerId = _baaFromId;
    baaFrom = null;
    _baaFromId = null;
    await _stopBaaSound();
    if (notifyCaller && callerId != null) {
      _sendCall(_make(CallKind.here, to: callerId));
    }
    notifyListeners();
  }

  // ---- Gossip ----------------------------------------------------------------

  /// What I know about everyone else, as "saw them N seconds ago, about here".
  List<Sighting> _mySightings() {
    final out = <Sighting>[];
    for (final m in members.values) {
      if (!m.everSeen) continue;
      final directFresher =
          m.bleSeen &&
          (m.gossipTime == null || m.lastHeard.isAfter(m.gossipTime!));
      final double? lat, lon;
      final int hops;
      if (directFresher) {
        lat = m.lastSpot?.latitude;
        lon = m.lastSpot?.longitude;
        hops = 0;
      } else {
        lat = m.gossipLat;
        lon = m.gossipLon;
        hops = m.gossipHops;
      }
      if (lat == null || lon == null) continue;
      out.add(
        Sighting(
          id: m.id,
          name: m.name,
          ageSeconds: m.secondsSinceSeen,
          lat: lat,
          lon: lon,
          hops: hops,
        ),
      );
    }
    return out;
  }

  void _onReadRequested(GATTCharacteristicReadRequestedEventArgs e) {
    if (e.characteristic.uuid.toString() != _gossipUuid.toString()) return;
    final all = Gossip.encode(
      _mySightings(),
      calls: _calls.outgoing(DateTime.now()),
    );
    final off = e.request.offset;
    final value = off >= all.length ? Uint8List(0) : all.sublist(off);
    _peripheral.respondReadRequestWithValue(e.request, value: value);
  }

  /// Every so often, ask one nearby phone what it has seen.
  Future<void> _gossipRound() async {
    if (_identifying || _uuid == null) return;
    final now = DateTime.now();
    final every = (gpsMode == GpsMode.alert || _calls.hasActive(now))
        ? gossipAlertSeconds
        : gossipSleepySeconds;
    if (_lastGossipRead != null &&
        now.difference(_lastGossipRead!).inSeconds < every) {
      return;
    }

    // Pick the nearby phone I've asked least recently.
    String? pick;
    var pickAt = now;
    for (final addr in _lastHeard.keys) {
      if (now.difference(_lastHeard[addr]!).inSeconds > memberFreshSeconds) {
        continue;
      }
      if (!_peripherals.containsKey(addr)) continue;
      final at = _lastGossipAt[addr] ?? DateTime.fromMillisecondsSinceEpoch(0);
      if (pick == null || at.isBefore(pickAt)) {
        pick = addr;
        pickAt = at;
      }
    }
    if (pick == null) return;
    _lastGossipRead = now;
    _lastGossipAt[pick] = now;
    final bytes = await _readChar(_peripherals[pick]!, _gossipUuid);
    if (bytes == null) return;
    final viaId = _addrToId[pick];
    final via = viaId == null
        ? 'a herd mate'
        : (members[viaId]?.name ?? 'a herd mate');
    var changed = false;
    for (final sight in Gossip.decode(bytes)) {
      if (sight.id == myId || sight.id == viaId) {
        continue; // I know me; I hear them directly
      }
      final m = members.putIfAbsent(
        sight.id,
        () => Member(
          id: sight.id,
          name: sight.name.isEmpty ? 'Someone' : sight.name,
          isBellwether: false,
        )..lastHeard = DateTime.fromMillisecondsSinceEpoch(0),
      );
      if (m.absorb(sight, via: via)) changed = true;
    }
    for (final c in Gossip.decodeCalls(bytes)) {
      _onCall(c, viaRelay: false);
    }
    if (changed) notifyListeners();
  }

  /// Members I can currently hear.
  List<Member> get membersInRange => members.values
      .where((m) => m.bleSeen && m.secondsSinceHeard <= memberFreshSeconds)
      .toList();

  /// Members I have lost touch with (and not silenced).
  List<Member> get membersMissing =>
      members.values
          .where(
            (m) =>
                m.everSeen && m.secondsSinceSeen >= strayAfter && !m.silenced,
          )
          .toList()
        ..sort((a, b) => b.secondsSinceSeen.compareTo(a.secondsSinceSeen));

  void silence(Member m) {
    m.silenced = true;
    notifyListeners();
  }

  ({double lat, double lon})? _memberTarget(Member m) {
    if (m.inDistress &&
        m.sosLat != null &&
        DateTime.now().difference(m.sosAt!).inSeconds < 300) {
      return (lat: m.sosLat!, lon: m.sosLon!);
    }
    if (m.hasLive()) return (lat: m.liveLat!, lon: m.liveLon!);
    final spot = m.lastSpot;
    final g = m.gossipTime;
    final gossipFresher =
        g != null &&
        m.gossipLat != null &&
        (!m.bleSeen || g.isAfter(m.lastHeard) || spot == null);
    if (gossipFresher) return (lat: m.gossipLat!, lon: m.gossipLon!);
    return spot == null ? null : (lat: spot.latitude, lon: spot.longitude);
  }

  /// Where to send the Bellwether's map app: live position if fresh, else last-heard spot.
  ({double lat, double lon, bool live})? navTargetFor(Member m) {
    final t = _memberTarget(m);
    return t == null ? null : (lat: t.lat, lon: t.lon, live: m.hasLive());
  }

  /// Where to send a straying phone's map app: the herd.
  ({double lat, double lon, bool live})? get navTargetToHerd {
    final t = _herdTarget;
    return t == null
        ? null
        : (lat: t.lat, lon: t.lon, live: pointingAtLiveHerd);
  }

  double? bearingToMember(Member m) {
    final t = _memberTarget(m);
    if (me == null || t == null) return null;
    return Geolocator.bearingBetween(
          me!.latitude,
          me!.longitude,
          t.lat,
          t.lon,
        ) %
        360;
  }

  double? metresToMember(Member m) {
    final t = _memberTarget(m);
    if (me == null || t == null) return null;
    return Geolocator.distanceBetween(
      me!.latitude,
      me!.longitude,
      t.lat,
      t.lon,
    );
  }

  double? arrowAngleFor(Member m) {
    final b = bearingToMember(m);
    if (b == null) return null;
    final h = heading;
    if (h == null) return null;
    return (b - h) * pi / 180;
  }

  /// The Bellwether is told when someone drops out of range.
  void _checkMissingMembers() {
    if (!isBellwether) return;
    final missing = membersMissing;
    var newlyMissing = false;
    for (final m in members.values) {
      final isMissing = missing.contains(m);
      if (isMissing && !m.wasMissing) newlyMissing = true;
      m.wasMissing = isMissing;
    }
    if (missing.isEmpty) return;
    final now = DateTime.now();
    final due =
        _lastBellwetherBuzz == null ||
        now.difference(_lastBellwetherBuzz!).inSeconds >=
            bellwetherRebuzzSeconds;
    if ((newlyMissing || due) && !snoozed) {
      _lastBellwetherBuzz = now;
      Vibration.hasVibrator().then((has) {
        if (has) Vibration.vibrate(pattern: [0, 250, 120, 250, 120, 250]);
      });
    }
  }

  void _evaluate() {
    _checkMissingMembers();
    _checkPasture();
    _checkMembersOutside();
    _updateGpsMode();
    final near = membersNearby > 0;
    final before = status;
    if (near) {
      status = HerdStatus.together;
      // Keep refreshing the spot while we are with the herd.
      if (me != null) lastHerdSpot = me;
    } else if (lastHerdTime == null) {
      status =
          HerdStatus.alone; // never met the herd yet; nothing to stray from
    } else if (secondsSinceHerd >= strayAfter) {
      status = HerdStatus.straying;
      _buzzIfDue();
    } else {
      status = before == HerdStatus.straying
          ? HerdStatus.straying
          : HerdStatus.together;
    }
    notifyListeners();
  }

  Future<void> _buzzIfDue() async {
    if (snoozed) return;
    final now = DateTime.now();
    if (_lastBuzz != null &&
        now.difference(_lastBuzz!).inSeconds < rebuzzSeconds) {
      return;
    }
    _lastBuzz = now;
    if (await Vibration.hasVibrator()) {
      Vibration.vibrate(pattern: [0, 400, 150, 400, 150, 700]);
    }
  }

  /// For testing the buzz and arrow without a second phone.
  void debugForceStray() {
    lastHerdTime = DateTime.now().subtract(Duration(seconds: strayAfter + 1));
    _lastHeard.clear();
    lastHerdSpot ??= me;
    // Give a one-phone tester something to chase: a pretend member who wandered north.
    if (members.isEmpty && me != null) {
      final ghost = Member(id: 'test', name: 'Test sheep', isBellwether: false)
        ..bleSeen = true
        ..lastHeard = DateTime.now().subtract(
          Duration(seconds: strayAfter + 20),
        )
        ..lastSpot = Position(
          latitude: me!.latitude + 0.0004,
          longitude: me!.longitude,
          timestamp: DateTime.now(),
          accuracy: 5,
          altitude: 0,
          altitudeAccuracy: 0,
          heading: 0,
          headingAccuracy: 0,
          speed: 0,
          speedAccuracy: 0,
        );
      members['test'] = ghost;
    }
    _evaluate();
  }

  Future<void> _stopRadios() async {
    await _discSub?.cancel();
    await _posSub?.cancel();
    _tick?.cancel();
    _scanRestart?.cancel();
    _gossipTimer?.cancel();
    _batteryTimer?.cancel();
    _sosTimer?.cancel();
    _outingTimer?.cancel();
    outingShared = false;
    sosActive = false;
    await _stopBaaSound();
    await _readReqSub?.cancel();
    _setCompass(false);
    _stopRelay();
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
    members.clear();
    snoozedUntil = null;
    baaFrom = null;
    rollStartedAt = null;
    rollReplies.clear();
    rollFromName = null;
    _addrToId.clear();
    _peripherals.clear();
    _lastGossipAt.clear();
    lastHerdTime = null;
    lastHerdSpot = null;
    status = HerdStatus.idle;
    notifyListeners();
  }
}
