import 'dart:math' as math;

import 'package:url_launcher/url_launcher.dart';

/// Hands a coordinate to whatever navigation app the responder already has
/// installed. The `geo:` scheme is vendor-neutral — no map SDK, no API key,
/// no cloud billing — and works with Google Maps, CoMaps, Organic Maps,
/// HERE WeGo, OsmAnd, Maps.me and the built-in map apps on most Android
/// devices. Offline-first apps such as CoMaps and Organic Maps are the
/// recommended choice for field responders with weak coverage.
Future<bool> openInDeviceMaps(double lat, double lng) async {
  final uri = Uri(
    scheme: 'geo',
    path: '$lat,$lng',
    queryParameters: const {'z': '17'},
  );
  try {
    if (await canLaunchUrl(uri)) {
      return launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  } catch (_) {
    return false;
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
