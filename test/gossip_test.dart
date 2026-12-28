import 'package:flutter_test/flutter_test.dart';
import 'package:herd_instinct/gossip.dart';
import 'package:herd_instinct/member.dart';

Sighting sg(String id, int age, {int hops = 0}) => Sighting(
  id: id,
  name: 'N$id',
  ageSeconds: age,
  lat: 51.50071,
  lon: -0.12462,
  hops: hops,
);

void main() {
  test('round trip keeps ids, ages, positions and hops', () {
    final back = Gossip.decode(Gossip.encode([sg('a', 12, hops: 1)]));
    expect(back.single.id, 'a');
    expect(back.single.ageSeconds, 12);
    expect(back.single.lat, closeTo(51.50071, 1e-6));
    expect(back.single.hops, 1);
  });

  test('always fits in one read, keeping the newest', () {
    final many = [for (var i = 0; i < 60; i++) sg('member$i', i * 4)];
    final bytes = Gossip.encode(many);
    expect(bytes.length, lessThanOrEqualTo(Gossip.maxBytes));
    final back = Gossip.decode(bytes);
    expect(back.isNotEmpty, isTrue);
    expect(back.first.id, 'member0');
  });

  test('old and over-travelled news is not sent', () {
    final back = Gossip.decode(
      Gossip.encode([
        sg('old', 400),
        sg('far', 5, hops: 3),
        sg('ok', 5, hops: 2),
      ]),
    );
    expect(back.map((s) => s.id), ['ok']);
  });

  test('garbage and out-of-range values are dropped', () {
    expect(Gossip.decode([1, 2, 3]), isEmpty);
    expect(
      Gossip.decode(
        '{"v":1,"s":[["a","x",5,999,0,0],["b","y",5,10,10,0]]}'.codeUnits,
      ).map((s) => s.id),
      ['b'],
    );
  });

  test('newer second-hand news replaces older; stale news is ignored', () {
    final m = Member(id: 'a', name: 'A', isBellwether: false);
    final now = DateTime(2026, 1, 1, 12);
    expect(m.absorb(sg('a', 30), via: 'Maya', now: now), isTrue);
    expect(m.absorb(sg('a', 60), via: 'Sam', now: now), isFalse); // older
    expect(m.absorb(sg('a', 10), via: 'Sam', now: now), isTrue);
    expect(m.gossipVia, 'Sam');
    expect(m.gossipHops, 1);
  });

  test('news that has already travelled three hops is refused', () {
    final m = Member(id: 'a', name: 'A', isBellwether: false);
    expect(m.absorb(sg('a', 5, hops: 3), via: 'x'), isFalse);
  });

  test('gossip counts as being seen, so a relayed member is not "missing"', () {
    final m = Member(id: 'a', name: 'A', isBellwether: false)
      ..bleSeen = true
      ..lastHeard = DateTime.now().subtract(const Duration(seconds: 90));
    expect(m.secondsSinceSeen, greaterThanOrEqualTo(90));
    m.absorb(sg('a', 5), via: 'Maya');
    expect(m.secondsSinceSeen, lessThan(10));
  });
}
