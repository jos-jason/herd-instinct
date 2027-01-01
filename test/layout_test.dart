import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:herd_instinct/herd_service.dart';
import 'package:herd_instinct/outing.dart';
import 'package:herd_instinct/member.dart';
import 'package:herd_instinct/screens/herd_screen.dart';
import 'package:herd_instinct/screens/join_screen.dart';
import 'package:herd_instinct/screens/qr_screens.dart';
import 'package:herd_instinct/screens/settings_sheet.dart';
import 'package:herd_instinct/theme.dart';

const longName = 'Bartholomew-Alexandria Featherstonehaugh';
const longCode = 'K7M2-QX9R-4TPD-WWWW-LONGERCODEHERE';

HerdService herd({bool bell = false, HerdStatus status = HerdStatus.together}) {
  final s = HerdService()
    ..herdCode = longCode
    ..myName = longName
    ..isBellwether = bell
    ..status = status
    ..relayEnabled = true
    ..relayConnected = false;
  s.members['a'] = Member(id: 'a', name: longName, isBellwether: true)
    ..bleSeen = true
    ..lastHeard = DateTime.now();
  s.members['b'] = Member(id: 'b', name: 'Sam', isBellwether: false)
    ..bleSeen = true
    ..lastHeard = DateTime.now().subtract(const Duration(seconds: 400))
    ..gossipTime = DateTime.now().subtract(const Duration(seconds: 10))
    ..gossipVia = longName
    ..gossipLat = 51.0
    ..gossipLon = 0.0;
  s.members['c'] = Member(id: 'c', name: longName, isBellwether: false)
    ..bleSeen = true
    ..lastHeard = DateTime.now().subtract(const Duration(seconds: 400));
  if (status == HerdStatus.straying) {
    s.lastHerdTime = DateTime.now().subtract(const Duration(seconds: 90));
  }
  return s;
}

Future<void> show(WidgetTester t, Widget home, Size size, double scale) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: herdTheme(),
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: home,
    ),
  );
  await t.pump();
}

void noOverflow(WidgetTester t) {
  final ex = t.takeException();
  if (ex != null) {
    fail(
      ex is FlutterError
          ? ex.toStringDeep().split('\n').take(14).join('\n')
          : '$ex',
    );
  }
}

void main() {
  const sizes = [Size(320, 568), Size(360, 640), Size(411, 800)];
  const scales = [1.0, 1.4, 2.0];

  for (final size in sizes) {
    for (final scale in scales) {
      final tag = '${size.width.toInt()}x${size.height.toInt()} @${scale}x';

      testWidgets('join screen $tag', (t) async {
        final s = HerdService()..relayEnabled = true;
        s.error = 'Bluetooth permission is needed to find your herd, and location too, please check settings.';
        await show(t, JoinScreen(service: s), size, scale);
        await t.enterText(find.byType(TextField).last, 'meadow');
        await t.pump();
        noOverflow(t);
      });

      for (final bell in [false, true]) {
        testWidgets('herd together bell=$bell $tag', (t) async {
          await show(t, HerdScreen(service: herd(bell: bell)), size, scale);
          noOverflow(t);
        });
      }

      testWidgets('herd alone $tag', (t) async {
        await show(
          t,
          HerdScreen(service: herd(status: HerdStatus.alone)),
          size,
          scale,
        );
        noOverflow(t);
      });

      for (final bell in [false, true]) {
        testWidgets('herd straying bell=$bell $tag', (t) async {
          await show(
            t,
            HerdScreen(
              service: herd(bell: bell, status: HerdStatus.straying),
            ),
            size,
            scale,
          );
          noOverflow(t);
        });
      }

      for (final bell in [false, true]) {
        testWidgets('safety states bell=$bell $tag', (t) async {
          final s = herd(bell: bell)
            ..sosActive = true
            ..rollStartedAt = DateTime.now()
            ..rollReceivedAt = DateTime.now()
            ..rollFromName = longName;
          for (final m in s.members.values) {
            m.battery = 9;
            m.batteryAt = DateTime.now();
          }
          s.members['a']!
            ..sosAt = DateTime.now()
            ..sosLat = 51.0
            ..sosLon = 0.0;
          s.members['c']!
            ..sosAt = DateTime.now()
            ..sosLat = 51.0
            ..sosLon = 0.0;
          await show(t, HerdScreen(service: s), size, scale);
          noOverflow(t);
        });
      }

      testWidgets('quiet time + outing sheet $tag', (t) async {
        final s = herd(bell: true)
          ..snooze(30)
          ..outingShared = true
          ..pasture = const Pasture(51.5, -0.1, 100);
        for (final m in s.members.values) {
          m.gossipLat = 52.0;
          m.gossipLon = -0.1;
          m.gossipTime = DateTime.now();
          m.battery = 7;
          m.batteryAt = DateTime.now();
        }
        await show(t, HerdScreen(service: s), size, scale);
        noOverflow(t);
        await t.tap(find.byTooltip('Outing: presets, quiet time, pasture'));
        await t.pumpAndSettle();
        noOverflow(t);
      });

      testWidgets('baa overlay $tag', (t) async {
        final s = herd(bell: false)..baaFrom = longName;
        await show(t, HerdScreen(service: s), size, scale);
        noOverflow(t);
      });

      testWidgets('qr + settings sheets $tag', (t) async {
        final s = herd();
        await show(
          t,
          Builder(
            builder: (c) => Scaffold(
              body: Column(
                children: [
                  TextButton(
                    onPressed: () => showHerdQr(c, longCode),
                    child: const Text('qr'),
                  ),
                  TextButton(
                    onPressed: () => showLiveSettings(c, s),
                    child: const Text('set'),
                  ),
                ],
              ),
            ),
          ),
          size,
          scale,
        );
        await t.tap(find.text('qr'));
        await t.pumpAndSettle();
        noOverflow(t);
        Navigator.of(t.element(find.text('Join this herd'))).pop();
        await t.pumpAndSettle();
        await t.tap(find.text('set'));
        await t.pumpAndSettle();
        noOverflow(t);
      });
    }
  }
}
