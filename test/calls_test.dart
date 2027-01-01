import 'package:flutter_test/flutter_test.dart';
import 'package:herd_instinct/calls.dart';
import 'package:herd_instinct/gossip.dart';

final t0 = DateTime(2026, 1, 1, 12);
Call call(
  String kind, {
  String from = 'a',
  String nonce = 'n1',
  int ageSec = 0,
  String? to,
  int hops = 0,
}) => Call(
  kind: kind,
  from: from,
  fromName: 'Maya',
  nonce: nonce,
  at: t0.subtract(Duration(seconds: ageSec)),
  to: to,
  lat: 51.5,
  lon: -0.1,
  hops: hops,
);

void main() {
  group('CallBook', () {
    test(
      'handles a call once, even if it arrives by relay and by Bluetooth',
      () {
        final b = CallBook();
        expect(b.accept(call('sos'), t0), isTrue);
        expect(b.accept(call('sos'), t0), isFalse);
        expect(
          b.accept(call('sos', nonce: 'n2'), t0),
          isTrue,
        ); // the 30-second refresh
      },
    );
    test('stale calls are ignored', () {
      expect(CallBook().accept(call('sos', ageSec: 500), t0), isFalse);
    });
    test('my own call is not handled again when it echoes back', () {
      final b = CallBook();
      b.addOwn(call('roll'), t0);
      expect(b.accept(call('roll'), t0), isFalse);
    });
    test('outbox passes on fresh calls only, newest first, capped', () {
      final b = CallBook();
      for (var i = 0; i < 6; i++) {
        b.queue(call('here', from: 'm$i', ageSec: i * 10));
      }
      b.queue(call('baa', from: 'old', ageSec: 200));
      b.queue(call('baa', from: 'far', hops: 3));
      final out = b.outgoing(t0);
      expect(out.length, CallBook.maxOutgoing);
      expect(out.first.from, 'm0');
      expect(out.any((c) => c.from == 'old' || c.from == 'far'), isFalse);
      expect(b.hasActive(t0), isTrue);
    });
  });

  group('Call encoding', () {
    test('gossip round trip converts ages to local time and adds a hop', () {
      final c = call('baa', to: 'sam', ageSec: 20, hops: 1);
      final back = Call.fromGossip(c.toGossip(t0), now: t0)!;
      expect(back.kind, 'baa');
      expect(back.to, 'sam');
      expect(back.hops, 2);
      expect(t0.difference(back.at).inSeconds, 20);
      expect(back.lat, closeTo(51.5, 1e-6));
    });
    test(
      'relay payload is accepted when fresh and refused when replayed later',
      () {
        final c = call('sos');
        final json = c.toRelayJson(t0);
        expect(
          Call.fromRelayJson(json, now: t0.add(const Duration(seconds: 3))),
          isNotNull,
        );
        expect(
          Call.fromRelayJson(json, now: t0.add(const Duration(minutes: 10))),
          isNull,
        );
        expect(
          Call.fromRelayJson(
            json,
            now: t0.subtract(const Duration(minutes: 10)),
          ),
          isNull,
        );
      },
    );
    test('malformed or unknown calls are dropped', () {
      expect(
        Call.fromRelayJson({
          'k': 'format-disk',
          'f': 'a',
          'n': 'x',
          'ts': t0.millisecondsSinceEpoch,
        }, now: t0),
        isNull,
      );
      expect(Call.fromRelayJson({'k': 'sos'}, now: t0), isNull);
      expect(Call.fromGossip(['sos', 'a'], now: t0), isNull);
      expect(
        Call.fromRelayJson({
          'k': 'sos',
          'f': 'a',
          'n': 'x',
          'ts': t0.millisecondsSinceEpoch,
          'lat': 999,
          'lon': 5,
        }, now: t0)!.lat,
        isNull,
      );
    });
  });

  group('Gossip with calls', () {
    test('calls ride along and decode; message stays small', () {
      final calls = [
        call('sos'),
        call('baa', to: 'sam', nonce: 'n2'),
        call('roll', nonce: 'n3'),
        call('here', nonce: 'n4'),
      ];
      final sights = [
        for (var i = 0; i < 20; i++)
          Sighting(
            id: 'member$i',
            name: 'Name$i',
            ageSeconds: i,
            lat: 51.5,
            lon: -0.1,
          ),
      ];
      final bytes = Gossip.encode(sights, calls: calls, now: t0);
      expect(bytes.length, lessThanOrEqualTo(Gossip.maxBytes));
      final back = Gossip.decodeCalls(bytes, now: t0);
      expect(back.map((c) => c.kind).toSet(), {'sos', 'baa', 'roll', 'here'});
      expect(Gossip.decode(bytes), isNotEmpty);
    });
    test('old-format gossip without calls still decodes', () {
      final bytes = Gossip.encode([
        Sighting(id: 'a', name: 'A', ageSeconds: 1, lat: 1, lon: 1),
      ]);
      expect(Gossip.decodeCalls(bytes), isEmpty);
    });
  });

  test('an outing call carries its data through relay and gossip', () {
    final now = DateTime.now();
    final c = Call(
      kind: CallKind.outing,
      from: 'bell',
      fromName: 'Maya',
      nonce: 'abcd1234',
      at: now,
      data: 'kids;51.50000;-0.10000;250',
    );
    final r = Call.fromRelayJson(c.toRelayJson(now), now: now)!;
    expect(r.data, 'kids;51.50000;-0.10000;250');
    final g = Call.fromGossip(c.toGossip(now), now: now)!;
    expect(g.data, 'kids;51.50000;-0.10000;250');
    expect(g.kind, CallKind.outing);
  });

  test('battery codec', () {
    expect(decodeBattery(encodeBattery(87, false))!.level, 87);
    expect(decodeBattery(encodeBattery(5, true))!.charging, isTrue);
    expect(decodeBattery(encodeBattery(250, false))!.level, 100);
    for (final bad in [null, '', '50', '101;0', '-1;0', 'x;0', '50;2']) {
      expect(decodeBattery(bad), isNull, reason: '$bad');
    }
  });
}
