import 'package:flutter_test/flutter_test.dart';
import 'package:grow_with_me/data/voice/voice_catalog.dart';

void main() {
  test('fallback voice choices show friendly labels, never raw IDs', () {
    expect(VoiceOption.fallback.length, greaterThan(1));
    for (final voice in VoiceOption.fallback) {
      expect(voice.label, isNotEmpty);
      expect(voice.label, isNot(contains('elevenlabs:')));
      expect(voice.label, isNot(contains('fish_audio:')));
      expect(voice.isOnline, isTrue);
    }
  });

  test('voice options parse the backend catalog shape', () {
    final voice = VoiceOption.fromJson({
      'key': 'fish_audio:auntie',
      'label': 'Warm auntie',
      'provider': 'fish_audio',
    });
    expect(voice.key, 'fish_audio:auntie');
    expect(voice.label, 'Warm auntie');
    expect(voice.provider, 'fish_audio');
  });
}
