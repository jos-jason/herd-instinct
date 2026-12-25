import 'package:flutter/material.dart';

import '../maps.dart';
import '../theme.dart';

/// Opens walking directions to a person (or the herd), offering a choice of map
/// app on iPhones that have Google Maps. Warns when the spot is only where they were last heard.
Future<void> navigateTo(
  BuildContext context, {
  required String label,
  required ({double lat, double lon, bool live})? target,
  int? secondsSinceHeard,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  if (target == null) {
    messenger.showSnackBar(
      const SnackBar(content: Text('No position to navigate to yet.')),
    );
    return;
  }
  MapApp? app;
  if (await googleMapsAppInstalledOnIos() && context.mounted) {
    app = await showModalBottomSheet<MapApp>(
      context: context,
      backgroundColor: HerdColors.paper,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            ListTile(
              leading: const Icon(Icons.map_outlined),
              title: const Text('Apple Maps'),
              onTap: () => Navigator.pop(ctx, MapApp.apple),
            ),
            ListTile(
              leading: const Icon(Icons.directions_walk),
              title: const Text('Google Maps'),
              onTap: () => Navigator.pop(ctx, MapApp.google),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (app == null) return; // dismissed
  }
  final ok = await openDirections(target.lat, target.lon, label, app: app);
  if (!ok) {
    messenger.showSnackBar(
      const SnackBar(content: Text('Could not open a maps app.')),
    );
  } else if (!target.live) {
    final ago = secondsSinceHeard == null ? '' : ' ${secondsSinceHeard}s ago';
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Heading to where $label was last heard$ago; they may have moved.',
        ),
      ),
    );
  }
}
