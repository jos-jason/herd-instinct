import 'package:flutter/material.dart';

import '../herd_crypto.dart';
import '../herd_service.dart';
import '../theme.dart';
import 'qr_screens.dart';
import 'settings_sheet.dart';

class JoinScreen extends StatefulWidget {
  const JoinScreen({super.key, required this.service});
  final HerdService service;
  @override
  State<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends State<JoinScreen> {
  final code = TextEditingController();
  final name = TextEditingController();
  bool bellwether = false;

  @override
  Widget build(BuildContext context) {
    final err = widget.service.error;
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Align(
                alignment: const Alignment(0, -0.2),
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 64,
                        height: 10,
                        decoration: BoxDecoration(
                          color: HerdColors.grass,
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Herd\nInstinct',
                        style: TextStyle(
                          fontSize: 52,
                          height: 1.0,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Stay together. If you wander too far, your phone buzzes and points you back.',
                        style: TextStyle(fontSize: 17, color: Colors.black54),
                      ),
                      const SizedBox(height: 32),
                      TextField(
                        controller: name,
                        decoration: const InputDecoration(
                          hintText: 'Your name',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: code,
                        textCapitalization: TextCapitalization.characters,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Herd code (everyone types the same one)',
                          suffixIcon: IconButton(
                            tooltip: 'Make a strong code',
                            icon: const Icon(Icons.casino_outlined),
                            onPressed: () =>
                                setState(() => code.text = generateHerdCode()),
                          ),
                        ),
                      ),
                      if (widget.service.relayEnabled &&
                          code.text.trim().isNotEmpty &&
                          isWeakCode(code.text))
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text(
                            'Live locations are only as private as this code. Tap the dice for a strong one.',
                            style: TextStyle(
                              fontSize: 13,
                              color: Color(0xFF7A5C99),
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final scanned = await Navigator.of(context)
                              .push<String>(
                                MaterialPageRoute(
                                  builder: (_) => const QrScanScreen(),
                                ),
                              );
                          if (scanned != null) {
                            setState(() => code.text = scanned);
                          }
                        },
                        icon: const Icon(Icons.qr_code_scanner),
                        label: const Text('Scan a herd QR code'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: HerdColors.ink,
                          side: const BorderSide(
                            color: HerdColors.grass,
                            width: 2,
                          ),
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        activeThumbColor: HerdColors.ink,
                        activeTrackColor: HerdColors.thistle,
                        title: const Text(
                          'I\'m the Bellwether',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: const Text(
                          'The leader gets alerted when someone wanders off.',
                        ),
                        value: bellwether,
                        onChanged: (v) => setState(() => bellwether = v),
                      ),
                      TextButton.icon(
                        onPressed: () =>
                            showLiveSettings(context, widget.service),
                        icon: const Icon(Icons.public, size: 18),
                        label: Text(
                          widget.service.relayEnabled
                              ? 'Live locations: on'
                              : 'Live locations: off (Bluetooth only)',
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.black54,
                          padding: EdgeInsets.zero,
                        ),
                      ),
                      if (err != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          err,
                          style: const TextStyle(color: Color(0xFFB3261E)),
                        ),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: () {
                          if (code.text.trim().isEmpty) return;
                          widget.service.join(
                            code.text,
                            name.text,
                            bellwether: bellwether,
                          );
                        },
                        child: const Text('Join the herd'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
