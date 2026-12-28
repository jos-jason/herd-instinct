import 'package:flutter/material.dart';

import '../herd_service.dart';
import '../outing.dart';
import '../theme.dart';

/// Presets, snooze and pasture, all in one place.
void showOutingSheet(BuildContext context, HerdService service) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: HerdColors.paper,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => ListenableBuilder(
      listenable: service,
      builder: (ctx, _) => Padding(
        padding: const EdgeInsets.all(24),
        child: SingleChildScrollView(child: _OutingBody(service: service)),
      ),
    ),
  );
}

class _OutingBody extends StatefulWidget {
  const _OutingBody({required this.service});
  final HerdService service;
  @override
  State<_OutingBody> createState() => _OutingBodyState();
}

class _OutingBodyState extends State<_OutingBody> {
  double radius = 250;
  String? note;

  @override
  Widget build(BuildContext context) {
    final s = widget.service;
    const sub = TextStyle(fontSize: 13, color: Color(0xFF555555));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Outing',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        const Text(
          'Tune how quickly the herd decides someone has strayed.',
          style: sub,
        ),
        const SizedBox(height: 14),
        for (final p in outingPresets)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            onTap: () => s.setPreset(p),
            trailing: s.preset.id == p.id
                ? const Icon(Icons.check_circle, color: HerdColors.ink)
                : const Icon(Icons.circle_outlined, color: Color(0xFF999999)),
            title: Text(
              '${p.name} · ${p.strayAfter} s',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(p.blurb, style: sub),
          ),
        const Divider(height: 28),
        const Text(
          'Quiet time',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        const Text(
          'For a planned split. No stray buzzing while quiet; SOS and calls still get through.',
          style: sub,
        ),
        const SizedBox(height: 8),
        if (s.snoozed)
          OutlinedButton(
            onPressed: s.endSnooze,
            child: Text('Quiet until ${_clock(s.snoozedUntil!)} · end now'),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in snoozeMinutes)
                OutlinedButton(
                  onPressed: () => s.snooze(m),
                  child: Text('$m min'),
                ),
            ],
          ),
        const Divider(height: 28),
        const Text(
          'Pasture',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        const Text(
          'A circle around where you are now. This phone buzzes if you leave it. Only you see it.',
          style: sub,
        ),
        const SizedBox(height: 8),
        if (s.pasture != null) ...[
          Text(
            'Set: ${s.pasture!.radius.round()} m around its centre'
            '${s.metresFromPastureCentre == null ? '' : ' · you are ${s.metresFromPastureCentre!.round()} m from it'}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: s.clearPasture,
            child: const Text('Remove pasture'),
          ),
        ] else ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final r in pastureRadii)
                ChoiceChip(
                  label: Text(r >= 1000 ? '${r ~/ 1000} km' : '$r m'),
                  selected: radius == r,
                  selectedColor: HerdColors.grass,
                  onSelected: (_) => setState(() => radius = r.toDouble()),
                ),
            ],
          ),
          const SizedBox(height: 10),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: HerdColors.ink,
              minimumSize: const Size.fromHeight(46),
            ),
            onPressed: () async {
              final ok = await s.setPastureHere(radius);
              if (!ok) {
                setState(
                  () => note = 'Waiting for a GPS fix. Try again in a moment.',
                );
              }
            },
            child: const Text('Draw it here'),
          ),
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(note!, style: sub),
            ),
        ],
      ],
    );
  }
}

String _clock(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
