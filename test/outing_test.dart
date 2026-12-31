import 'package:flutter_test/flutter_test.dart';
import 'package:herd_instinct/calls.dart';
import 'package:herd_instinct/herd_service.dart';
import 'package:herd_instinct/member.dart';
import 'package:herd_instinct/outing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  test(
    'presets are ordered sensibly and unknown ids fall back to the default',
    () {
      expect(
        presetById('kids').strayAfter,
        lessThan(presetById('default').strayAfter),
      );
      expect(
        presetById('festival').strayAfter,
        greaterThan(presetById('default').strayAfter),
      );
      expect(presetById('nope').id, 'default');
      expect(presetById(null).strayAfter, HerdService.strayAfterSeconds);
    },
  );

  test('a member counts as missing only after the preset time', () async {
    final s = HerdService()..myId = 'me';
    final m = Member(id: 'a', name: 'Amy', isBellwether: false)
      ..bleSeen = true
      ..lastHeard = DateTime.now().subtract(const Duration(seconds: 30));
    s.members['a'] = m;
    expect(s.membersMissing, hasLength(1)); // everyday: 25 s
    await s.setPreset(presetById('festival')); // 45 s
    expect(s.membersMissing, isEmpty);
    await s.setPreset(presetById('kids')); // 15 s
    expect(s.membersMissing, hasLength(1));
  });

  test('snooze turns on, expires, and can be ended', () {
    final s = HerdService();
    expect(s.snoozed, isFalse);
    s.snooze(15);
    expect(s.snoozed, isTrue);
    s.endSnooze();
    expect(s.snoozed, isFalse);
    s.snoozedUntil = DateTime.now().subtract(const Duration(seconds: 1));
    expect(s.snoozed, isFalse);
  });

  test('pasture geometry: inside, outside, and distance', () {
    const p = Pasture(51.5, -0.1, 100);
    expect(p.contains(51.5, -0.1), isTrue);
    expect(p.contains(51.5004, -0.1), isTrue); // about 45 m north
    expect(p.contains(51.502, -0.1), isFalse); // about 222 m north
    expect(p.distanceTo(51.501, -0.1), closeTo(111, 3));
  });

  test('pasture needs a GPS fix to be drawn', () async {
    final s = HerdService();
    expect(await s.setPastureHere(100), isFalse);
    expect(s.pasture, isNull);
    expect(s.outsidePasture, isFalse);
  });

  test('outing codec round trips and rejects junk', () {
    final p = decodeOuting(
      encodeOuting(presetById('hike'), const Pasture(51.5, -0.1, 250)),
    )!;
    expect(p.preset.id, 'hike');
    expect(p.pasture!.radius, 250);
    expect(
      decodeOuting(encodeOuting(presetById('kids'), null))!.pasture,
      isNull,
    );
    for (final bad in [
      null,
      '',
      'x;;;',
      'kids;1;2',
      'kids;99;0;100',
      'kids;0;0;5',
      'kids;0;0;99999',
      'kids;a;b;c',
    ]) {
      expect(decodeOuting(bad), isNull, reason: '$bad');
    }
  });

  Call outingCall(String from, String data, {String nonce = 'n1'}) => Call(
    kind: CallKind.outing,
    from: from,
    fromName: 'Maya',
    nonce: nonce,
    at: DateTime.now(),
    data: data,
  );

  test('members follow a known Bellwether, and ignore everyone else', () async {
    final s = HerdService()..myId = 'me';
    s.members['bell'] = Member(id: 'bell', name: 'Maya', isBellwether: true);
    s.members['sheep'] = Member(id: 'sheep', name: 'Sam', isBellwether: false);
    s.debugReceiveCall(outingCall('sheep', 'kids;51.5;-0.1;250'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(s.preset.id, 'default');
    s.debugReceiveCall(
      outingCall('stranger', 'kids;51.5;-0.1;250', nonce: 'n2'),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(s.preset.id, 'default');
    s.debugReceiveCall(outingCall('bell', 'kids;51.5;-0.1;250', nonce: 'n3'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(s.preset.id, 'kids');
    expect(s.pasture!.radius, 250);
    expect(s.outingFrom, 'Maya');
    s.debugReceiveCall(outingCall('bell', 'default;;;', nonce: 'n4'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(s.pasture, isNull);
  });

  test('the Bellwether sees which members are outside the pasture', () {
    final s = HerdService()
      ..myId = 'me'
      ..isBellwether = true
      ..pasture = const Pasture(51.5, -0.1, 100);
    final inside = Member(id: 'a', name: 'In', isBellwether: false)
      ..gossipLat = 51.5
      ..gossipLon = -0.1
      ..gossipTime = DateTime.now();
    final outside = Member(id: 'b', name: 'Out', isBellwether: false)
      ..gossipLat = 51.51
      ..gossipLon = -0.1
      ..gossipTime = DateTime.now();
    final unknown = Member(id: 'c', name: 'Unknown', isBellwether: false);
    s.members.addAll({'a': inside, 'b': outside, 'c': unknown});
    expect(s.membersOutsidePasture.map((m) => m.id), ['b']);
  });
}
