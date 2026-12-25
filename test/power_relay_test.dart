import 'package:flutter_test/flutter_test.dart';
import 'package:herd_instinct/power.dart';
import 'package:herd_instinct/relay.dart';

void main() {
  group('PowerPolicy', () {
    test('wakes GPS immediately when someone is lost', () {
      expect(PowerPolicy.decide(needsFast: true, current: GpsMode.sleepy, calmFor: Duration.zero), GpsMode.alert);
    });
    test('holds alert briefly after calm, then sleeps', () {
      expect(PowerPolicy.decide(needsFast: false, current: GpsMode.alert, calmFor: const Duration(seconds: 5)), GpsMode.alert);
      expect(PowerPolicy.decide(needsFast: false, current: GpsMode.alert, calmFor: const Duration(seconds: 30)), GpsMode.sleepy);
    });
    test('sleepy is cheap, alert is precise', () {
      expect(PowerPolicy.distanceFilter(GpsMode.sleepy) > PowerPolicy.distanceFilter(GpsMode.alert), isTrue);
      expect(PowerPolicy.compassWanted(GpsMode.sleepy), isFalse);
      expect(PowerPolicy.compassWanted(GpsMode.alert), isTrue);
    });
    test('publishing is rare when together, frequent when alert', () {
      bool pub(GpsMode m, int s, double d) =>
          PowerPolicy.shouldPublish(mode: m, sinceLast: Duration(seconds: s), movedMetres: d);
      expect(pub(GpsMode.sleepy, 10, 100), isFalse);
      expect(pub(GpsMode.sleepy, 70, 40), isTrue);
      expect(pub(GpsMode.sleepy, 70, 2), isFalse);
      expect(pub(GpsMode.sleepy, 301, 0), isTrue);
      expect(pub(GpsMode.alert, 6, 8), isTrue);
      expect(pub(GpsMode.alert, 6, 1), isFalse);
      expect(pub(GpsMode.alert, 21, 0), isTrue);
    });
  });

  group('relay', () {
    test('room is a stable hash that hides the code', () {
      expect(relayRoom('Meadow'), relayRoom(' meadow '));
      expect(relayRoom('meadow'), isNot(relayRoom('pasture')));
      expect(relayRoom('meadow').length, 64);
      expect(relayRoom('meadow').contains('meadow'), isFalse);
    });
    test('url validation', () {
      expect(validRelayUrl('wss://herd.example.com'), isTrue);
      expect(validRelayUrl('http://x.com'), isFalse);
      expect(validRelayUrl('nonsense'), isFalse);
    });
    test('peer parsing', () {
      final p = parsePeer({'id': 'a', 'name': 'Maya', 'b': 1, 'lat': 51.5, 'lon': -0.1, 'ts': 1700000000000})!;
      expect(p.bellwether, isTrue);
      expect(p.lat, 51.5);
      expect(parsePeer({'name': 'x'}), isNull);
      expect(parsePeer({'id': 'a'})!.lat, isNull);
    });
  });
}
