import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:herd_instinct/herd_crypto.dart';

void main() {
  late HerdCrypto meadow, same, other;
  setUpAll(() async {
    meadow = await HerdCrypto.derive('Meadow-7');
    same = await HerdCrypto.derive(' meadow7 ');
    other = await HerdCrypto.derive('pasture-9');
  });

  test(
    'same code (however typed) opens what it sealed; room is stable',
    () async {
      final sealed = await meadow.seal({'lat': 51.5, 'lon': -0.1});
      expect((await same.open(sealed))!['lat'], 51.5);
      expect(meadow.room, same.room);
      expect(meadow.room.length, 64);
    },
  );

  test('another herd cannot read it and has another room', () async {
    final sealed = await meadow.seal({'lat': 1.0});
    expect(await other.open(sealed), isNull);
    expect(meadow.room, isNot(other.room));
  });

  test('tampering is detected', () async {
    final sealed = await meadow.seal({'lat': 1.0});
    final chars = sealed.split('');
    chars[chars.length ~/ 2] = chars[chars.length ~/ 2] == 'A' ? 'B' : 'A';
    expect(await meadow.open(chars.join()), isNull);
    expect(await meadow.open('not base64 !!'), isNull);
  });

  test('sealed text hides the content and differs every time', () async {
    final a = await meadow.seal({'name': 'Maya'});
    final b = await meadow.seal({'name': 'Maya'});
    expect(a, isNot(b));
    expect(a.contains('Maya'), isFalse);
  });

  test('generated codes are strong, readable and unique', () {
    final rng = Random(1);
    final a = generateHerdCode(rng), b = generateHerdCode(rng);
    expect(a, matches(RegExp(r'^[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}$')));
    expect(a, isNot(b));
    expect(isWeakCode(a), isFalse);
  });

  test('weak codes are flagged', () {
    expect(isWeakCode('meadow'), isTrue);
    expect(isWeakCode('sheepfarmers'), isTrue);
    expect(isWeakCode('k7m2-qx9r-4tpd'), isFalse);
  });
}
