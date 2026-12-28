import 'package:flutter_test/flutter_test.dart';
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
}
