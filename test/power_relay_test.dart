import 'package:flutter_test/flutter_test.dart';
import 'package:herd_instinct/power.dart';
import 'package:herd_instinct/relay.dart';

void main() {
  group('PowerPolicy', () {
    test('wakes GPS immediately when someone is lost', () {
      expect(
        PowerPolicy.decide(
          needsFast: true,
          current: GpsMode.sleepy,
          calmFor: Duration.zero,
        ),
        GpsMode.alert,
      );
    });
    test('holds alert briefly after calm, then sleeps', () {
      expect(
        PowerPolicy.decide(
          needsFast: false,
          current: GpsMode.alert,
          calmFor: const Duration(seconds: 5),
        ),
        GpsMode.alert,
      );
      expect(
        PowerPolicy.decide(
          needsFast: false,
          current: GpsMode.alert,
          calmFor: const Duration(seconds: 30),
        ),
        GpsMode.sleepy,
      );
    });
    test('sleepy is cheap, alert is precise', () {
      expect(
        PowerPolicy.distanceFilter(GpsMode.sleepy) >
            PowerPolicy.distanceFilter(GpsMode.alert),
        isTrue,
      );
      expect(PowerPolicy.compassWanted(GpsMode.sleepy), isFalse);
      expect(PowerPolicy.compassWanted(GpsMode.alert), isTrue);
    });
    test('publishing is rare when together, frequent when alert', () {
      bool pub(GpsMode m, int s, double d) => PowerPolicy.shouldPublish(
        mode: m,
        sinceLast: Duration(seconds: s),
        movedMetres: d,
      );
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
    test('url validation', () {
      expect(validRelayUrl('wss://herd.example.com'), isTrue);
      expect(validRelayUrl('http://x.com'), isFalse);
      expect(validRelayUrl('nonsense'), isFalse);
    });
    test('peer decoding keeps fresh positions and drops replayed old ones', () {
      final now = DateTime(2026, 1, 1, 12);
      int ms(int agoSeconds) =>
          now.subtract(Duration(seconds: agoSeconds)).millisecondsSinceEpoch;
      final info = {'n': 'Maya', 'b': 1};
      final fresh = peerFromPlain('a', info, {
        'lat': 51.5,
        'lon': -0.1,
        'ts': ms(5),
      }, now: now)!;
      expect(fresh.bellwether, isTrue);
      expect(fresh.lat, 51.5);
      final replayed = peerFromPlain('a', info, {
        'lat': 51.5,
        'lon': -0.1,
        'ts': ms(3600),
      }, now: now)!;
      expect(replayed.lat, isNull); // still a member, but no position
      expect(
        peerFromPlain('a', info, {
          'lat': 999,
          'lon': 0,
          'ts': ms(1),
        }, now: now)!.lat,
        isNull,
      );
      expect(peerFromPlain('a', null, null), isNull);
      expect(peerFromPlain('', info, null), isNull);
    });
  });
}
