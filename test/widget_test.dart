import 'package:flutter_test/flutter_test.dart';
import 'package:herd_instinct/herd_service.dart';

void main() {
  test('same herd code gives same UUID, different codes differ', () {
    expect(herdUuid('Meadow').toString(), herdUuid(' meadow ').toString());
    expect(herdUuid('meadow').toString(), isNot(herdUuid('pasture').toString()));
  });
}
