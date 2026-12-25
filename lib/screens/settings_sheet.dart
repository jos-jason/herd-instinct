import 'package:flutter/material.dart';

import '../herd_service.dart';
import '../relay.dart';
import '../theme.dart';

/// Live locations are optional. With them off, the herd runs purely on Bluetooth.
void showLiveSettings(BuildContext context, HerdService service) {
  final url = TextEditingController(text: service.relayUrl);
  var on = service.relayEnabled;
  String? problem;
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: HerdColors.paper,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          24,
          24,
          24 + MediaQuery.of(ctx).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Live locations',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              const Text(
                'Optional. Uses the internet to share positions through a relay server, so arrows point '
                'to where people are now. Off, Herd Instinct runs on Bluetooth alone and works anywhere, '
                'with no signal needed.',
                style: TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeThumbColor: HerdColors.ink,
                activeTrackColor: HerdColors.sky,
                title: const Text(
                  'Share live locations',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                value: on,
                onChanged: (v) => setState(() => on = v),
              ),
              if (on) ...[
                TextField(
                  controller: url,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    hintText: 'wss://your-relay.example.com',
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Positions and names are encrypted on your phone with a key made from the herd code, so '
                  'the relay only passes sealed messages. It can still see that phones are connected and '
                  'when they send. That privacy is only as strong as the code, so use a generated one '
                  'and a wss:// server.',
                  style: TextStyle(fontSize: 13, color: Colors.black45),
                ),
              ],
              if (problem != null) ...[
                const SizedBox(height: 8),
                Text(
                  problem!,
                  style: const TextStyle(color: Color(0xFFB3261E)),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  if (on && !validRelayUrl(url.text)) {
                    setState(
                      () => problem = 'Enter a server address starting with wss:// (or ws://).',
                    );
                    return;
                  }
                  service.setRelay(on, url.text);
                  Navigator.of(ctx).pop();
                },
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
