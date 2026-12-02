import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/navigation.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/triage.dart';
import '../../../core/ui/app_widgets.dart';

/// Field locator — a fast, tile-free way for a responder to understand what
/// is nearby and get directions. Instead of embedding a third-party basemap
/// (which needs keys, billing and a good connection), it shows bearing and
/// distance on a simple radar and hands off navigation to the map app already
/// installed on the phone via the vendor-neutral `geo:` scheme.
class MapTab extends StatefulWidget {
  const MapTab({
    super.key,
    required this.position,
    required this.alerts,
    required this.mine,
    required this.facilities,
    required this.onOpenAlert,
    required this.locationKnown,
  });

  final Position? position;
  final List<Map<String, dynamic>> alerts;
  final List<Map<String, dynamic>> mine;
  final List<Map<String, dynamic>> facilities;
  final ValueChanged<Map<String, dynamic>> onOpenAlert;
  final bool locationKnown;

  @override
  State<MapTab> createState() => _MapTabState();
}

enum _Layer { all, mine, facilities }

class _NearbyItem {
  _NearbyItem({
    required this.data,
    required this.facility,
    required this.distance,
    required this.bearing,
  });

  final Map<String, dynamic> data;
  final bool facility;
  final double? distance;
  final double? bearing;

  String get key => '${facility ? 'f' : 'a'}:${data['_id'] ?? data['name'] ?? ''}';

  String get label {
    if (facility) return data['name'] as String? ?? 'Facility';
    final caregiver = data['caregiver'];
    if (caregiver is Map && caregiver['name'] != null) {
      return caregiver['name'] as String;
    }
    return data['summary'] as String? ?? 'Urgent case';
  }

  String get kindLabel {
    if (facility) return data['type'] as String? ?? 'Facility';
    return triageOf(data).level == TriageLevel.critical
        ? 'Critical case'
        : 'Case';
  }

  Color get color {
    if (facility) return AppColors.teal;
    return triageOf(data).level == TriageLevel.critical
        ? AppColors.coral
        : AppColors.amber;
  }

  String? get phone {
    if (facility) return data['phone'] as String?;
    final caregiver = data['caregiver'];
    if (caregiver is Map) return caregiver['phone'] as String?;
    return null;
  }
}

class _MapTabState extends State<MapTab> {
  _Layer _layer = _Layer.all;
  String? _selectedKey;

  ({double lat, double lng})? _coords(dynamic location) {
    final coords = (location is Map) ? location['coordinates'] : null;
    if (coords is List && coords.length == 2) {
      return (
        lat: (coords[1] as num).toDouble(),
        lng: (coords[0] as num).toDouble(),
      );
    }
    return null;
  }

  List<_NearbyItem> get _items {
    final me = widget.position;
    final items = <_NearbyItem>[];

    if (_layer != _Layer.facilities) {
      for (final alert in widget.alerts) {
        final coords = _coords(alert['location']);
        if (coords == null) continue;
        items.add(_NearbyItem(
          data: alert,
          facility: false,
          distance: me == null
              ? null
              : distanceMeters(alert, me.latitude, me.longitude),
          bearing: me == null
              ? null
              : bearingBetween(me.latitude, me.longitude, coords.lat, coords.lng),
        ));
      }
    }

    if (_layer != _Layer.mine) {
      for (final facility in widget.facilities) {
        final coords = _coords(facility['location']);
        if (coords == null) continue;
        items.add(_NearbyItem(
          data: facility,
          facility: true,
          distance: me == null
              ? null
              : distanceMeters(facility, me.latitude, me.longitude),
          bearing: me == null
              ? null
              : bearingBetween(me.latitude, me.longitude, coords.lat, coords.lng),
        ));
      }
    }

    items.sort((a, b) {
      if (a.distance == null && b.distance == null) return 0;
      if (a.distance == null) return 1;
      if (b.distance == null) return -1;
      return a.distance!.compareTo(b.distance!);
    });
    return items;
  }

  _NearbyItem? _focus(List<_NearbyItem> items) {
    if (items.isEmpty) return null;
    for (final item in items) {
      if (item.key == _selectedKey) return item;
    }
    return items.first;
  }

  Future<void> _navigate(_NearbyItem item) async {
    final coords = _coords(item.data['location']);
    if (coords == null) return;
    final opened = await openInDeviceMaps(coords.lat, coords.lng);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text(
          'No map app found. Install CoMaps or Organic Maps, then tap Navigate again.',
        ),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final focus = _focus(items);

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
      children: [
        _header(context, items),
        const SizedBox(height: 12),
        if (!widget.locationKnown)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: NoticeBanner(
              icon: Icons.location_off_rounded,
              message: 'Location is off. Enable GPS so the closest cases can '
                  'be found and responders can find you.',
              color: const Color(0xFF8A4A00),
              action: TextButton(
                onPressed: () => Geolocator.openLocationSettings(),
                child: const Text('Enable'),
              ),
            ),
          ),
        _radar(context, items),
        const SizedBox(height: 12),
        _focusCard(context, focus),
        const SizedBox(height: 14),
        _filters(context),
        const SizedBox(height: 10),
        if (items.isEmpty)
          SurfaceCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Icon(Icons.radar_rounded, size: 30, color: AppColors.faint),
                const SizedBox(height: 8),
                Text(
                  'Nothing in this view yet',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                const Text(
                  'Cases and facilities with a location will appear here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 11.5,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          )
        else
          for (final item in items.take(12)) _itemTile(context, item),
      ],
    );
  }

  Widget _header(BuildContext context, List<_NearbyItem> items) {
    final cases = widget.alerts.length;
    final facilities = widget.facilities.length;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Field locator',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 3),
              Text(
                '$cases open cases  ·  $facilities facilities nearby',
                style: const TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 11.5,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.limeSoft,
            borderRadius: BorderRadius.circular(AppRadii.pill),
            border: Border.all(color: AppColors.lime),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bolt_rounded, size: 13, color: AppColors.limeInk),
              SizedBox(width: 4),
              Text(
                'LIVE',
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: AppColors.limeInk,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _radar(BuildContext context, List<_NearbyItem> items) {
    final width = MediaQuery.sizeOf(context).width - 28;
    final side = width.clamp(260.0, 380.0);
    final height = side * 0.72;
    final cx = side / 2;
    final cy = height / 2;
    final maxR = math.min(cx, cy) - 32;

    return Center(
      child: Container(
        width: side,
        height: height,
        decoration: BoxDecoration(
          gradient: AppColors.heroGradient,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          boxShadow: AppShadows.card,
        ),
        child: Stack(
          children: [
            const CustomPaint(painter: _RadarPainter()),
            const Positioned(
              left: 8,
              top: 10,
              child: _CompassLabel(label: 'N'),
            ),
            Positioned(
              left: cx - 8,
              bottom: 10,
              child: const _CompassLabel(label: 'S'),
            ),
            Positioned(
              left: 10,
              top: cy - 7,
              child: const _CompassLabel(label: 'W'),
            ),
            Positioned(
              right: 10,
              top: cy - 7,
              child: const _CompassLabel(label: 'E'),
            ),
            Positioned(
              left: cx - 12,
              top: cy - 12,
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.lime,
                  border: Border.all(color: AppColors.white, width: 2.5),
                  boxShadow: AppShadows.floating,
                ),
              ),
            ),
            Positioned(
              left: cx - 22,
              top: cy + 21,
              child: SizedBox(
                width: 44,
                child: Text(
                  'YOU',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: AppColors.lime.withValues(alpha: 0.9),
                  ),
                ),
              ),
            ),
            if (widget.position == null)
              Positioned(
                left: 18,
                right: 18,
                bottom: 14,
                child: Text(
                  'Enable GPS to place yourself at the centre',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 10.5,
                    color: AppColors.white.withValues(alpha: 0.72),
                  ),
                ),
              )
            else
              for (final item in items.take(10))
                if (item.bearing != null && item.distance != null)
                  Positioned(
                    left: cx +
                        math.cos((item.bearing! - 90) * math.pi / 180) *
                            maxR *
                            (item.distance! / 4000).clamp(0.30, 1.0) -
                        13,
                    top: cy +
                        math.sin((item.bearing! - 90) * math.pi / 180) *
                            maxR *
                            (item.distance! / 4000).clamp(0.30, 1.0) -
                        13,
                    child: GestureDetector(
                      onTap: () => setState(() => _selectedKey = item.key),
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: item.color.withValues(alpha: 0.25),
                          border: Border.all(color: item.color, width: 2),
                        ),
                        child: Icon(
                          item.facility
                              ? Icons.local_hospital_rounded
                              : Icons.warning_rounded,
                          size: 13,
                          color: AppColors.white,
                        ),
                      ),
                    ),
                  ),
          ],
        ),
      ),
    );
  }

  Widget _focusCard(BuildContext context, _NearbyItem? item) {
    if (item == null) return const SizedBox.shrink();
    final phone = item.phone;
    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBubble(
                icon: item.facility
                    ? Icons.local_hospital_rounded
                    : Icons.warning_rounded,
                color: item.color,
                size: 38,
                iconSize: 19,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        item.kindLabel,
                        distanceLabel(item.distance),
                        if (item.bearing != null)
                          '${compassLabel(item.bearing!)} of you',
                      ].join('  ·  '),
                      style: const TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 11.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _navigate(item),
                  icon: const Icon(Icons.navigation_rounded, size: 17),
                  label: const Text('Navigate'),
                ),
              ),
              if (phone != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => launchUrl(Uri.parse('tel:$phone')),
                    icon: const Icon(Icons.call_rounded, size: 17),
                    label: const Text('Call'),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            walkingEstimate(item.distance),
            style: const TextStyle(
              fontFamily: 'Manrope',
              fontSize: 10.5,
              color: AppColors.faint,
            ),
          ),
        ],
      ),
    );
  }

  Widget _filters(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _LayerChip(
                  label: 'All',
                  active: _layer == _Layer.all,
                  onTap: () => setState(() => _layer = _Layer.all),
                ),
                const SizedBox(width: 7),
                _LayerChip(
                  label: 'My cases',
                  active: _layer == _Layer.mine,
                  onTap: () => setState(() => _layer = _Layer.mine),
                ),
                const SizedBox(width: 7),
                _LayerChip(
                  label: 'Facilities',
                  active: _layer == _Layer.facilities,
                  onTap: () => setState(() => _layer = _Layer.facilities),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        _MapButton(
          icon: Icons.center_focus_strong_rounded,
          onTap: () {
            if (widget.position == null) {
              Geolocator.openLocationSettings();
              return;
            }
            setState(() => _selectedKey = null);
          },
        ),
      ],
    );
  }

  Widget _itemTile(BuildContext context, _NearbyItem item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppRadii.md),
        child: InkWell(
          onTap: () {
            if (item.facility) {
              setState(() => _selectedKey = item.key);
            } else {
              widget.onOpenAlert(item.data);
            }
          },
          borderRadius: BorderRadius.circular(AppRadii.md),
          child: SurfaceCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: item.color,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${item.kindLabel}  ·  ${distanceLabel(item.distance)}',
                        style: const TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 10.5,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (item.bearing != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 7, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.creamDeep,
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                    ),
                    child: Text(
                      compassLabel(item.bearing!),
                      style: const TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: AppColors.inkSoft,
                      ),
                    ),
                  ),
                const SizedBox(width: 6),
                const Icon(Icons.chevron_right_rounded,
                    size: 18, color: AppColors.faint),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  const _RadarPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(center.dx, center.dy) - 32;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.16);
    for (final scale in <double>[0.34, 0.67, 1.0]) {
      canvas.drawCircle(center, radius * scale, paint);
    }
    canvas.drawLine(
      Offset(center.dx - radius, center.dy),
      Offset(center.dx + radius, center.dy),
      paint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - radius),
      Offset(center.dx, center.dy + radius),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _RadarPainter oldDelegate) => false;
}

class _CompassLabel extends StatelessWidget {
  const _CompassLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        fontFamily: 'Manrope',
        fontSize: 10,
        fontWeight: FontWeight.w800,
        color: Colors.white.withValues(alpha: 0.65),
      ),
    );
  }
}

class _LayerChip extends StatelessWidget {
  const _LayerChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppMotion.fast,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: active ? AppColors.forestDeep : AppColors.white,
          borderRadius: BorderRadius.circular(AppRadii.pill),
          border: Border.all(
            color: active ? AppColors.forestDeep : AppColors.line),
          boxShadow: AppShadows.card,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Manrope',
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            color: active ? AppColors.cream : AppColors.inkSoft,
          ),
        ),
      ),
    );
  }
}

class _MapButton extends StatelessWidget {
  const _MapButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.white,
      shape: const CircleBorder(side: BorderSide(color: AppColors.line)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, size: 19, color: AppColors.forest),
        ),
      ),
    );
  }
}
