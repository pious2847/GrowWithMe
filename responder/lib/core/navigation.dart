import 'dart:math' as math;

import 'package:url_launcher/url_launcher.dart';

/// Hands a coordinate to whatever navigation app the responder already has
/// installed. The `geo:` scheme is vendor-neutral — no map SDK, no API key,
/// no cloud billing — and is understood by the map app already present on
/// most Android devices (verified on-device with Google Maps). It also works
/// with offline-first alternatives such as CoMaps, Organic Maps, HERE WeGo,
/// OsmAnd and Maps.me when those are installed.
Future<bool> openInDeviceMaps(double lat, double lng) async {
  final position = '$lat,$lng';

  // Try the zoomed URI first. Some OEM map apps ignore query parameters on
  // geo: links, so retry with a bare coordinate URI before giving up.
  final candidates = <Uri>[
    Uri(
      scheme: 'geo',
      path: position,
      queryParameters: const {'z': '17'},
    ),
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
      // Try the next URI shape.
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
