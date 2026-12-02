import 'dart:math' as math;

import 'package:url_launcher/url_launcher.dart';

/// Hands a coordinate to the map app on the responder's device. No map SDK,
/// no API key, no cloud billing: the phone draws the pins and route line.
/// Starts turn-by-turn directions from the device's current location to the
/// case pin. The device's own map app draws the origin pin, destination pin
/// and the route line — we never render a basemap ourselves.
///
/// Fallback order:
/// 1. `google.navigation:` — documented Google Maps intent; directions are
///    always from the user's current location, with a destination pin and
///    route line. Works on devices with Google Maps preinstalled.
/// 2. Google Maps directions URL — same behaviour when the app handles the
///    https link rather than the custom scheme (or opens in a browser).
/// 3. `geo:` pin — last resort so the responder still gets the coordinates
///    on a map even if nothing supports turn-by-turn.
Future<bool> openInDeviceMaps(double lat, double lng) async {
  final position = '$lat,$lng';

  final candidates = <Uri>[
    Uri.parse('google.navigation:q=$position&mode=d'),
    Uri.https('www.google.com', '/maps/dir/', <String, String>{
      'api': '1',
      'destination': position,
      'travelmode': 'driving',
      'dir_action': 'navigate',
    }),
    Uri(scheme: 'geo', path: position),
  ];

  for (final uri in candidates) {
    try {
      // Launch directly instead of gating on canLaunchUrl(): on Android 11+
      // the visibility query in AndroidManifest.xml is required for
      // canLaunchUrl() to see map apps, and some OEM builds still return
      // false there while launchUrl() works fine.
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        return true;
      }
    } catch (_) {
      // Try the next candidate.
    }
  }
  return false;
}

/// Initial bearing in degrees clockwise from true north (0–360).
double bearingBetween(
  double fromLat,
  double fromLng,
  double toLat,
  double toLng,
) {
  final lat1 = fromLat * math.pi / 180;
  final lat2 = toLat * math.pi / 180;
  final dLng = (toLng - fromLng) * math.pi / 180;
  final y = math.sin(dLng) * math.cos(lat2);
  final x = math.cos(lat1) * math.sin(lat2) -
      math.sin(lat1) * math.cos(lat2) * math.cos(dLng);
  return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
}

/// One of eight compass points for a bearing in degrees.
String compassLabel(double degrees) {
  const points = <String>['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
  return points[((degrees + 22.5) % 360 / 45).floor() % 8];
}

/// Rough walking-time copy used in the locator. 5 km/h ≈ 83 m/min.
String walkingEstimate(double? meters) {
  if (meters == null) return 'Waiting for a GPS fix to estimate walking time.';
  final minutes = (meters / 83.3).round();
  if (minutes < 1) return 'Under a minute away on foot.';
  if (minutes < 60) return 'About $minutes min on foot.';
  return 'About ${(minutes / 60).toStringAsFixed(1)} h on foot.';
}
