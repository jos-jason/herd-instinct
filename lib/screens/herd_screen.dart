import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../herd_service.dart';
import '../member.dart';
import '../theme.dart';
import 'navigate.dart';
import 'qr_screens.dart';
import 'settings_sheet.dart';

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
              _Header(service: s, straying: straying, fg: fg),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 14),
                      _LiveChip(service: s, fg: fg),
                      const SizedBox(height: 10),
                      Text(
                        straying
                            ? 'You\'re straying'
                            : alone
                            ? 'Looking for your herd…'
                            : 'You\'re with the herd',
                        style: TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          color: fg,
                          height: 1.05,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _subtitle(s),
                        style: TextStyle(
                          fontSize: 16,
                          color: fg.withValues(alpha: 0.65),
                        ),
                      ),
                      if (s.isBellwether && s.membersMissing.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        _MissingBanner(service: s),
                      ],
                      const SizedBox(height: 16),
                      if (straying)
                        Center(child: _Arrow(service: s))
                      else ...[
                        Center(
                          child: _Calm(service: s, alone: alone),
                        ),
                        const SizedBox(height: 16),
                        _MemberList(service: s),
                      ],
                      const SizedBox(height: 12),
                      if (s.me == null)
                        Text(
                          'Waiting for a GPS fix…',
                          style: TextStyle(color: fg.withValues(alpha: 0.6)),
                        ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: s.debugForceStray,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: fg,
                          side: BorderSide(color: fg.withValues(alpha: 0.3)),
                          minimumSize: const Size.fromHeight(44),
                        ),
                        child: const Text(
                          'Test: pretend I wandered off',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ),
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
        final far = m == null
            ? ''
            : s.pointingAtLiveHerd
            ? ' · herd about ${m.round()} m away (live)'
            : ' · about ${m.round()} m from where you last had them';
        return 'No herd for ${s.secondsSinceHerd}s$far';
      case HerdStatus.together:
        final n = s.membersNearby;
        return '$n ${n == 1 ? 'member' : 'members'} in range';
      default:
        return 'Ask the others to join with the same code.';
    }
  }
}

/// Herd name pill on the left, actions on the right; stacks on narrow screens so nothing is cut off.
class _Header extends StatelessWidget {
  const _Header({
    required this.service,
    required this.straying,
    required this.fg,
  });
  final HerdService service;
  final bool straying;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    final s = service;
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: HerdColors.thistle.withValues(alpha: straying ? 0.9 : 0.3),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        'Herd ${s.herdCode.toUpperCase()}${s.isBellwether ? ' · Bellwether' : ''}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: straying ? HerdColors.ink : fg,
        ),
      ),
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Live locations',
          onPressed: () => showLiveSettings(context, s),
          icon: Icon(Icons.public, color: fg),
        ),
        IconButton(
          tooltip: 'Show join QR',
          onPressed: () => showHerdQr(context, s.herdCode),
          icon: Icon(Icons.qr_code_2, color: fg),
        ),
        TextButton(
          onPressed: s.leave,
          child: Text('Leave', style: TextStyle(color: fg)),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) {
        // Room for the pill beside the actions? Otherwise put the actions underneath.
        final wide =
            box.maxWidth - 190 * MediaQuery.textScalerOf(context).scale(1) >=
            150;
        if (wide) {
          return Row(
            children: [
              Flexible(child: pill),
              const SizedBox(width: 8),
              actions,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            pill,
            Align(alignment: Alignment.centerRight, child: actions),
          ],
        );
      },
    );
  }
}

class _LiveChip extends StatelessWidget {
  const _LiveChip({required this.service, required this.fg});
  final HerdService service;
  final Color fg;
  @override
  Widget build(BuildContext context) {
    final on = service.relayEnabled;
    final up = service.relayConnected;
    final label = !on
        ? 'Bluetooth only'
        : up
        ? 'Live locations on'
        : 'Live offline · Bluetooth still working';
    return Row(
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: !on
                ? Colors.grey
                : up
                ? HerdColors.sky
                : HerdColors.thistle,
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            style: TextStyle(fontSize: 13, color: fg.withValues(alpha: 0.65)),
          ),
        ),
      ],
    );
  }
}

class _Calm extends StatelessWidget {
  const _Calm({required this.service, required this.alone});
  final HerdService service;
  final bool alone;
  @override
  Widget build(BuildContext context) {
    final n = service.membersNearby;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 130,
          height: 130,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: alone
                ? HerdColors.sky.withValues(alpha: 0.25)
                : HerdColors.grass.withValues(alpha: 0.5),
          ),
          alignment: Alignment.center,
          child: Text(
            alone ? '…' : '$n',
            style: const TextStyle(fontSize: 52, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow({required this.service});
  final HerdService service;
  @override
  Widget build(BuildContext context) {
    final angle = service.arrowAngle;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 240,
          height: 240,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: HerdColors.grass, width: 4),
          ),
          child: angle == null
              ? const Center(
                  child: Text(
                    'Finding your way…',
                    style: TextStyle(color: Colors.white70),
                  ),
                )
              : AnimatedRotation(
                  turns: angle / (2 * math.pi),
                  duration: const Duration(milliseconds: 250),
                  child: CustomPaint(painter: _ArrowPainter()),
                ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Walk this way to rejoin',
          style: TextStyle(color: Colors.white70, fontSize: 16),
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: () => navigateTo(
            context,
            label: 'the herd',
            target: service.navTargetToHerd,
            secondsSinceHeard: service.secondsSinceHerd,
          ),
          icon: const Icon(Icons.directions_walk, size: 18),
          label: const Text('Walking directions'),
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            side: const BorderSide(color: Colors.white38),
          ),
        ),
      ],
    );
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

class _MemberList extends StatelessWidget {
  const _MemberList({required this.service});
  final HerdService service;
  @override
  Widget build(BuildContext context) {
    final list = service.members.values.toList()
      ..sort((a, b) => a.secondsSinceSeen.compareTo(b.secondsSinceSeen));
    if (list.isEmpty) {
      return const Center(
        child: Text(
          'Herd mates appear here once their phones are heard.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.black45),
        ),
      );
    }
    return Column(
      children: [
        for (var i = 0; i < list.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _MemberTile(service: service, m: list[i]),
        ],
      ],
    );
  }
}

class _MemberTile extends StatelessWidget {
  const _MemberTile({required this.service, required this.m});
  final HerdService service;
  final Member m;
  @override
  Widget build(BuildContext context) {
    final here =
        m.bleSeen && m.secondsSinceHeard <= HerdService.memberFreshSeconds;
    final seenByOthers = !here && m.hasGossip(60);
    final gone =
        m.everSeen && m.secondsSinceSeen >= HerdService.strayAfterSeconds;
    final known = !here && (gone || m.hasLive() || seenByOthers);
    final angle = known ? service.arrowAngleFor(m) : null;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: gone
            ? HerdColors.thistle.withValues(alpha: 0.18)
            : HerdColors.mist,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: here
                  ? HerdColors.grass
                  : gone
                  ? HerdColors.thistle
                  : HerdColors.sky,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        m.name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (m.isBellwether) ...[
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.notifications,
                        size: 16,
                        color: HerdColors.thistle,
                      ),
                    ],
                  ],
                ),
                Text(
                  [
                    here
                        ? 'In range'
                        : seenByOthers
                        ? 'Seen by ${m.gossipVia ?? 'a herd mate'} ${m.secondsSinceSeen}s ago'
                        : gone
                        ? 'Out of range for ${m.secondsSinceSeen}s'
                        : m.bleSeen
                        ? 'Fading…'
                        : 'Not in Bluetooth range',
                    if (m.hasLive() &&
                        !here &&
                        service.metresToMember(m) != null)
                      'live, ${service.metresToMember(m)!.round()} m away',
                  ].join(' · '),
                  style: const TextStyle(color: Colors.black54),
                ),
              ],
            ),
          ),
          if (angle != null)
            Transform.rotate(
              angle: angle,
              child: const Icon(
                Icons.navigation,
                size: 30,
                color: HerdColors.ink,
              ),
            ),
          if (service.isBellwether && known)
            IconButton(
              tooltip: 'Navigate to ${m.name}',
              onPressed: () => navigateTo(
                context,
                label: m.name,
                target: service.navTargetFor(m),
                secondsSinceHeard: m.everSeen ? m.secondsSinceSeen : null,
              ),
              icon: const Icon(Icons.directions_walk),
            ),
        ],
      ),
    );
  }
}

class _MissingBanner extends StatelessWidget {
  const _MissingBanner({required this.service});
  final HerdService service;
  @override
  Widget build(BuildContext context) {
    final m = service.membersMissing.first;
    final more = service.membersMissing.length - 1;
    final angle = service.arrowAngleFor(m);
    final metres = service.metresToMember(m);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: HerdColors.thistle,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (angle != null) ...[
                Transform.rotate(
                  angle: angle,
                  child: const Icon(
                    Icons.navigation,
                    size: 40,
                    color: HerdColors.ink,
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${m.name} wandered off${more > 0 ? ' (+$more more)' : ''}',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: HerdColors.ink,
                      ),
                    ),
                    Text(
                      'not seen for ${m.secondsSinceSeen}s'
                      '${metres == null ? '' : ' · last near ${metres.round()} m away'}',
                      style: const TextStyle(color: HerdColors.ink),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              TextButton(
                onPressed: () => service.silence(m),
                style: TextButton.styleFrom(foregroundColor: HerdColors.ink),
                child: const Text('Got it'),
              ),
              FilledButton.icon(
                onPressed: () => navigateTo(
                  context,
                  label: m.name,
                  target: service.navTargetFor(m),
                  secondsSinceHeard: m.secondsSinceSeen,
                ),
                icon: const Icon(Icons.directions_walk, size: 18),
                label: const Text('Navigate'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  textStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
