import 'package:flutter_test/flutter_test.dart';
import 'package:herd_instinct/calls.dart';
import 'package:herd_instinct/herd_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

Call batt(String from, String data, {String nonce = 'n1'}) => Call(
  kind: CallKind.battery,
  from: from,
  fromName: 'Sam',
  nonce: nonce,
  at: DateTime.now(),
  data: data,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  test('a low, uncharging battery report marks the member low; charging or plenty clears it', () {
    final s = HerdService()..myId = 'me';
    s.debugReceiveCall(batt('a', '12;0'));
    expect(s.members['a']!.batteryLow, isTrue);
    expect(s.membersLowBattery, hasLength(1));
    s.debugReceiveCall(batt('a', '12;1', nonce: 'n2'));
    expect(s.members['a']!.batteryLow, isFalse);
    s.debugReceiveCall(batt('a', '80;0', nonce: 'n3'));
    expect(s.members['a']!.battery, 80);
    expect(s.membersLowBattery, isEmpty);
  });

  test('junk battery data is ignored', () {
    final s = HerdService()..myId = 'me';
    s.debugReceiveCall(batt('a', 'lots'));
    expect(s.members['a']?.battery, isNull);
  });

  test('my battery is shared every 5 minutes and at once when it drops past 20 percent', () async {
    final s = HerdService()..myId = 'me';
    var level = 50;
    s.batteryReader = () async => (level: level, charging: false);
    await s.shareBatteryIfDue();
    expect(s.myBattery, 50);
    final first = s.debugOutgoingCalls().length;
    expect(first, 1);
    await s.shareBatteryIfDue(); // nothing new, too soon
    expect(s.debugOutgoingCalls().length, 1);
    level = 19;
    await s.shareBatteryIfDue(); // crossed 20
    expect(s.debugOutgoingCalls().length, 2);
  });
}
