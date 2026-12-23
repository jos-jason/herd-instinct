import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../herd_service.dart';
import '../theme.dart';

class HerdScreen extends StatelessWidget {
  const HerdScreen({super.key, required this.service});
  final HerdService service;

  @override
  Widget build(BuildContext context) {
    final s = service;
    final straying = s.status == HerdStatus.straying;
    final alone = s.status == HerdStatus.alone;
    final bg = straying ? HerdColors.ink : HerdColors.paper;
    final fg = straying ? HerdColors.paper : HerdColors.ink;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      color: bg,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: HerdColors.thistle.withValues(alpha: straying ? 0.9 : 0.3),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text('Herd ${s.herdCode.toUpperCase()}',
                      style: TextStyle(fontWeight: FontWeight.w700, color: straying ? HerdColors.ink : fg)),
                ),
                const Spacer(),
                TextButton(
                  onPressed: s.leave,
                  child: Text('Leave', style: TextStyle(color: fg)),
                ),
              ]),
              const SizedBox(height: 24),
              Text(
                straying
                    ? 'You\'re straying'
                    : alone
                        ? 'Looking for your herd…'
                        : 'You\'re with the herd',
                style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: fg, height: 1.05),
              ),
              const SizedBox(height: 8),
              Text(_subtitle(s), style: TextStyle(fontSize: 16, color: fg.withValues(alpha: 0.65))),
              Expanded(
                child: Center(
                  child: straying ? _Arrow(service: s) : _Calm(service: s, alone: alone),
                ),
              ),
              if (s.me == null)
                Text('Waiting for a GPS fix…',
                    style: TextStyle(color: fg.withValues(alpha: 0.6))),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: s.debugForceStray,
                style: OutlinedButton.styleFrom(
                  foregroundColor: fg,
                  side: BorderSide(color: fg.withValues(alpha: 0.3)),
                  minimumSize: const Size.fromHeight(44),
                ),
                child: const Text('Test: pretend I wandered off'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _subtitle(HerdService s) {
    switch (s.status) {
      case HerdStatus.straying:
        final m = s.metresToHerd;
        final far = m == null ? '' : ' · about ${m.round()} m from where you last had them';
        return 'No herd for ${s.secondsSinceHerd}s$far';
      case HerdStatus.together:
        final n = s.membersNearby;
        return '$n ${n == 1 ? 'member' : 'members'} in range';
      default:
        return 'Ask the others to join with the same code.';
    }
  }
}

class _Calm extends StatelessWidget {
  const _Calm({required this.service, required this.alone});
  final HerdService service;
  final bool alone;
  @override
  Widget build(BuildContext context) {
    final n = service.membersNearby;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 200, height: 200,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: alone ? HerdColors.sky.withValues(alpha: 0.25) : HerdColors.grass.withValues(alpha: 0.5),
        ),
        alignment: Alignment.center,
        child: Text(alone ? '…' : '$n',
            style: const TextStyle(fontSize: 80, fontWeight: FontWeight.w800)),
      ),
    ]);
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow({required this.service});
  final HerdService service;
  @override
  Widget build(BuildContext context) {
    final angle = service.arrowAngle;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 240, height: 240,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: HerdColors.grass, width: 4),
        ),
        child: angle == null
            ? const Center(
                child: Text('Finding your way…', style: TextStyle(color: Colors.white70)))
            : AnimatedRotation(
                turns: angle / (2 * math.pi),
                duration: const Duration(milliseconds: 250),
                child: CustomPaint(painter: _ArrowPainter()),
              ),
      ),
      const SizedBox(height: 16),
      const Text('Walk this way to rejoin', style: TextStyle(color: Colors.white70, fontSize: 16)),
    ]);
  }
}

class _ArrowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width * 0.34;
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..lineTo(c.dx + r * 0.62, c.dy + r * 0.2)
      ..lineTo(c.dx + r * 0.2, c.dy + r * 0.2)
      ..lineTo(c.dx + r * 0.2, c.dy + r)
      ..lineTo(c.dx - r * 0.2, c.dy + r)
      ..lineTo(c.dx - r * 0.2, c.dy + r * 0.2)
      ..lineTo(c.dx - r * 0.62, c.dy + r * 0.2)
      ..close();
    canvas.drawPath(path, Paint()..color = HerdColors.grass);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
