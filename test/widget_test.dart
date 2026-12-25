import 'package:flutter_test/flutter_test.dart';
import 'package:herd_instinct/herd_service.dart';
import 'package:herd_instinct/member.dart';

void main() {
  memberTests();
  test('same herd code gives same UUID, different codes differ', () {
    expect(herdUuid('Meadow').toString(), herdUuid(' meadow ').toString());
    expect(herdUuid('meadow').toString(), isNot(herdUuid('pasture').toString()));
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
