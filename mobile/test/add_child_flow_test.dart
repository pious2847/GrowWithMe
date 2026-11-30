import 'package:flutter_test/flutter_test.dart';
import 'package:grow_with_me/data/assistant/nana_assistant.dart';

/// Regression cover for the demo-day defect: "add a baby" used to be routed
/// to the diet planner. The guided add-child conversation is deterministic,
/// so these helpers are the contract that keeps it that way.
void main() {
  group('asksToAddChild', () {
    test('recognises caregiver phrasing', () {
      const phrases = [
        'add a baby',
        'lets add a baby',
        'I want to add my child',
        'register my newborn',
        'I had a baby',
        'we just had a baby girl',
      ];
      for (final p in phrases) {
        expect(NanaAssistant.asksToAddChild(p.toLowerCase()), isTrue, reason: p);
      }
    });

    test('does not hijack food or symptom questions', () {
      const phrases = [
        'what should I feed my baby',
        'my baby has fever',
        'how much food does my child need',
        'today\'s visits',
      ];
      for (final p in phrases) {
        expect(NanaAssistant.asksToAddChild(p.toLowerCase()), isFalse, reason: p);
      }
    });
  });

  group('cleanName', () {
    test('strips speech prefixes and punctuation', () {
      expect(NanaAssistant.cleanName('her name is Ama.'), 'Ama');
      expect(NanaAssistant.cleanName('called Kofi'), 'Kofi');
      expect(NanaAssistant.cleanName('  akosua  '), 'Akosua');
      expect(NanaAssistant.cleanName(''), '');
    });
  });

  group('parseBirthDate', () {
    test('accepts ISO, numeric, month-name and age answers', () {
      expect(NanaAssistant.parseBirthDate('2026-03-12'), '2026-03-12');
      expect(NanaAssistant.parseBirthDate('12/03/2026'), '2026-03-12');
      expect(NanaAssistant.parseBirthDate('12 March 2026'), isNotNull);
      expect(NanaAssistant.parseBirthDate('3 months'), isNotNull);
      expect(NanaAssistant.parseBirthDate('2 weeks old'), isNotNull);
      expect(NanaAssistant.parseBirthDate('newborn'), isNotNull);
    });

    test('rejects nonsense instead of creating a bad care calendar', () {
      expect(NanaAssistant.parseBirthDate('I do not know'), isNull);
      expect(NanaAssistant.parseBirthDate('2099-01-01'), isNull);
      expect(NanaAssistant.parseBirthDate('40 years'), isNull);
    });
  });
}
