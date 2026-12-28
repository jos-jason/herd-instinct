import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:herd_instinct/calls.dart';
import 'package:herd_instinct/herd_service.dart';

Call incoming(
  String kind, {
  String from = 'maya',
  String? to,
  String nonce = 'n1',
  double? lat = 51.5,
  double? lon = -0.1,
}) => Call(
  kind: kind,
  from: from,
  fromName: 'Maya',
  nonce: nonce,
  at: DateTime.now(),
  to: to,
  lat: lat,
  lon: lon,
);

HerdService me() => HerdService()
  ..myId = 'me'
  ..myName = 'Sam'
  ..playSounds = false;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  test('an SOS marks the sender in distress with their position; sos_off clears it', () {
    final s = me();
    s.debugReceiveCall(incoming('sos'));
    final m = s.members['maya']!;
    expect(m.inDistress, isTrue);
    expect(m.sosLat, 51.5);
    expect(s.membersInDistress.length, 1);
    s.debugReceiveCall(incoming('sos_off', nonce: 'n2'));
    expect(m.inDistress, isFalse);
  });

  test(
    'the same call arriving twice (relay and Bluetooth) is handled once',
    () {
      final s = me();
      s.debugReceiveCall(incoming('sos'), viaRelay: true);
      s.members['maya']!.sosAt = null; // pretend the effect was reset
      s.debugReceiveCall(incoming('sos'));
      expect(s.members['maya']!.inDistress, isFalse);
    },
  );

  test('my own calls are ignored when they echo back', () {
    final s = me();
    s.debugReceiveCall(incoming('sos', from: 'me'));
    expect(s.members.containsKey('me'), isFalse);
  });

  test('a Baa addressed to me rings; one for someone else does not; opting out blocks it', () async {
    final s = me();
    s.debugReceiveCall(incoming('baa', to: 'someone-else'));
    expect(s.baaFrom, isNull);
    s.debugReceiveCall(incoming('baa', to: 'me', nonce: 'b2'));
    expect(s.baaFrom, 'Maya');
    await s.stopBaa(notifyCaller: false);
    expect(s.baaFrom, isNull);
    await s.setAllowBaa(false);
    s.debugReceiveCall(incoming('baa', to: 'me', nonce: 'b3'));
    expect(s.baaFrom, isNull);
  });

  test('roll call: replies to me are counted, and people who have not replied are listed', () {
    final s = me()..isBellwether = true;
    s.debugReceiveCall(incoming('here', from: 'a', to: 'me', nonce: 'x1'));
    s.debugReceiveCall(
      incoming('here', from: 'b', to: 'me', nonce: 'x2'),
    ); // before any roll call
    s.startRollCall();
    s.debugReceiveCall(incoming('here', from: 'a', to: 'me', nonce: 'x3'));
    s.debugReceiveCall(
      incoming('here', from: 'c', to: 'someone-else', nonce: 'x4'),
    );
    final r = s.rollResult;
    expect(r.here.map((m) => m.id), ['a']);
    expect(r.missing.map((m) => m.id), ['b']);
  });

  test('a roll call from the Bellwether is answered automatically', () {
    final s = me();
    s.debugReceiveCall(incoming('roll'));
    expect(s.rollFromName, 'Maya');
  });
}
