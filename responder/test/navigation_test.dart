import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:grow_with_me_responder/core/navigation.dart';

void main() {
  group('field locator helpers', () {
    test('bearing points north, east, south and west correctly', () {
      expect(bearingBetween(5.6, -0.2, 5.61, -0.2), closeTo(0, 1));
      expect(bearingBetween(5.6, -0.2, 5.6, -0.19), closeTo(90, 1));
      expect(bearingBetween(5.6, -0.2, 5.59, -0.2), closeTo(180, 1));
      expect(bearingBetween(5.6, -0.2, 5.6, -0.21), closeTo(270, 1));
    });

    test('bearing is normalised into eight compass points', () {
      expect(compassLabel(0), 'N');
      expect(compassLabel(45), 'NE');
      expect(compassLabel(90), 'E');
      expect(compassLabel(179), 'S');
      expect(compassLabel(225), 'SW');
      expect(compassLabel(359), 'N');
    });

    test('walking estimate explains missing GPS and rounds sensibly', () {
      expect(walkingEstimate(null), contains('GPS fix'));
      expect(walkingEstimate(40), 'Under a minute away on foot.');
      expect(walkingEstimate(1600), 'About 19 min on foot.');
      expect(walkingEstimate(10000), contains('h on foot'));
    });
  });

  group('Android map handoff', () {
    test('manifest declares package visibility for geo: links', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      expect(manifest, contains('<data android:scheme="geo"/>'));
    });

    test('manifest declares package visibility for turn-by-turn handoff', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      expect(manifest, contains('<data android:scheme="google.navigation"/>'));
    });
  });
}
