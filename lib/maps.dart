import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Walking-directions links for each map app.
class MapLinks {
  MapLinks(double lat, double lon, String label) {
    final ll = '${lat.toStringAsFixed(6)},${lon.toStringAsFixed(6)}';
    final q = Uri.encodeComponent(label);
    apple = Uri.parse('https://maps.apple.com/?daddr=$ll&q=$q&dirflg=w');
    googleApp = Uri.parse('comgooglemaps://?daddr=$ll&directionsmode=walking');
    androidNav = Uri.parse('google.navigation:q=$ll&mode=w');
    web = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$ll&travelmode=walking',
    );
  }
  late final Uri apple, googleApp, androidNav, web;
}

enum MapApp { apple, google }

/// Opens walking directions. Returns false if nothing could open them.
Future<bool> openDirections(
  double lat,
  double lon,
  String label, {
  MapApp? app,
}) async {
  final links = MapLinks(lat, lon, label);
  Future<bool> go(Uri u) async {
    try {
      return await launchUrl(u, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  if (defaultTargetPlatform == TargetPlatform.iOS) {
    if (app == MapApp.google && await go(links.googleApp)) return true;
    if (await go(links.apple)) return true;
    return go(links.web);
  }
  if (defaultTargetPlatform == TargetPlatform.android &&
      await go(links.androidNav)) {
    return true;
  }
  return go(links.web);
}

Future<bool> googleMapsAppInstalledOnIos() async {
  if (defaultTargetPlatform != TargetPlatform.iOS) return false;
  try {
    return await canLaunchUrl(Uri.parse('comgooglemaps://'));
  } catch (_) {
    return false;
  }
}
