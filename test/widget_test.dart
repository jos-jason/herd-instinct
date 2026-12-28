import 'package:flutter_test/flutter_test.dart';
import 'package:herd_instinct/herd_service.dart';
import 'package:herd_instinct/member.dart';
import 'package:herd_instinct/maps.dart';
import 'package:herd_instinct/qr.dart';

void main() {
  memberTests();
  qrTests();
  mapTests();
  test('same herd code gives same UUID, different codes differ', () {
    expect(herdUuid('Meadow').toString(), herdUuid(' meadow ').toString());
    expect(
      herdUuid('meadow').toString(),
      isNot(herdUuid('pasture').toString()),
    );
  });
}

void memberTests() {
  test('member info survives a round trip', () {
    final bytes = encodeMemberInfo(id: 'ab12', name: 'Maya', bellwether: true);
    final m = decodeMemberInfo(bytes)!;
    expect(m.id, 'ab12');
    expect(m.name, 'Maya');
    expect(m.isBellwether, isTrue);
  });
  test('garbage member info is rejected', () {
    expect(decodeMemberInfo([1, 2, 3]), isNull);
    expect(decodeMemberInfo('{"n":"x"}'.codeUnits), isNull);
  });
}

void qrTests() {
  test('QR payload round trips, even with odd characters', () {
    for (final c in ['MEADOW', 'blue sheep & co', 'ñandú 7']) {
      expect(parseHerdQr(herdQrPayload(c)), c);
    }
  });
  test('foreign QR codes are ignored', () {
    expect(parseHerdQr('https://example.com'), isNull);
    expect(parseHerdQr('herdinstinct://join'), isNull);
    expect(parseHerdQr(null), isNull);
  });
}

void mapTests() {
  test('map links carry coordinates, walking mode and an escaped label', () {
    final l = MapLinks(51.5007, -0.1246, 'Maya & Co');
    expect(l.apple.toString(), contains('daddr=51.500700,-0.124600'));
    expect(l.apple.toString(), contains('dirflg=w'));
    expect(l.apple.toString(), contains('Maya%20%26%20Co'));
    expect(
      l.androidNav.toString(),
      'google.navigation:q=51.500700,-0.124600&mode=w',
    );
    expect(l.web.toString(), contains('travelmode=walking'));
    expect(l.googleApp.toString(), contains('directionsmode=walking'));
  });
}
