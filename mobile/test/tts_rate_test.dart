import 'package:flutter_test/flutter_test.dart';
import 'package:grow_with_me/data/voice/tts_service.dart';

void main() {
  group('offline voice pacing', () {
    test('defaults to a calm pace', () {
      expect(TtsService.defaultRate, lessThan(1.0));
      expect(TtsService.defaultRate, greaterThanOrEqualTo(TtsService.minRate));
    });

    test('clamps a stale fast saved speed', () {
      expect(TtsService.safeRate(1.3), TtsService.maxRate);
      expect(TtsService.safeRate(2.0), TtsService.maxRate);
      expect(TtsService.safeRate(0.4), TtsService.minRate);
      expect(TtsService.safeRate(0.9), 0.9);
    });

    test('ignores invalid saved values', () {
      expect(TtsService.safeRate(double.nan), TtsService.defaultRate);
      expect(TtsService.safeRate(double.infinity), TtsService.defaultRate);
      expect(TtsService.safePitch(double.nan), TtsService.defaultPitch);
      expect(TtsService.safePitch(4.0), TtsService.maxPitch);
    });
  });
}
