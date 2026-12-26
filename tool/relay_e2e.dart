// Run with a relay on :8801 (cd server && PORT=8801 node server.js), then: dart run --enable-asserts tool/relay_e2e.dart
import 'dart:async';
import 'package:herd_instinct/calls.dart';
import 'package:herd_instinct/herd_crypto.dart';
import 'package:herd_instinct/relay.dart';

Future<void> main() async {
  final c = await HerdCrypto.derive('K7M2-QX9R-4TPD');
  final got = <PeerUpdate>[];
  final calls = <Call>[];
  final bell = RelayClient(url: 'ws://localhost:8801', crypto: c, id: 'bell', name: 'Maya', bellwether: true,
      onPeer: got.add, onGone: (_) {}, onConnected: (_) {}, onCall: (_) {})..start();
  final sheep = RelayClient(url: 'ws://localhost:8801', crypto: c, id: 'sheep', name: 'Sam', bellwether: false,
      onPeer: (_) {}, onGone: (_) {}, onConnected: (_) {}, onCall: calls.add)..start();
  await Future.delayed(const Duration(seconds: 2));
  await sheep.sendPos(51.5007, -0.1246, 6);
  await Future.delayed(const Duration(seconds: 1));
  final last = got.lastWhere((p) => p.id == 'sheep' && p.lat != null);
  assert(last.name == 'Sam' && last.lat == 51.5007 && !last.bellwether);
  await bell.sendCall(Call(kind: CallKind.baa, from: 'bell', fromName: 'Maya', nonce: 'abcd1234', at: DateTime.now(), to: 'sheep'));
  await Future.delayed(const Duration(seconds: 1));
  // ignore: avoid_print
  print('calls=${calls.map((c) => c.kind)}');
  assert(calls.length == 1 && calls.single.kind == 'baa' && calls.single.to == 'sheep' && calls.single.fromName == 'Maya');
  // a different herd code in the same room id space cannot read it
  final wrong = await HerdCrypto.derive('other-code-123');
  assert(wrong.room != c.room);
  // ignore: avoid_print
  print('e2e ok: bell saw ${last.name} at ${last.lat}, ${last.lon}; sheep got a ${calls.single.kind} from ${calls.single.fromName}');
  bell.stop(); sheep.stop();
}
