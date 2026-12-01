import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../data/voice/tts_service.dart';
import '../../data/voice/voice_catalog.dart';

const _sample = 'Hello, I am Nana. Let us check on the baby together.';

/// Opens Nana's voice setup. Reachable from Settings, the Nana chat header,
/// and the first-run onboarding flow.
Future<void> showVoiceSetupSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _VoiceSetupSheet(),
  );
}

class _VoiceSetupSheet extends ConsumerStatefulWidget {
  const _VoiceSetupSheet();

  @override
  ConsumerState<_VoiceSetupSheet> createState() => _VoiceSetupSheetState();
}

class _VoiceSetupSheetState extends ConsumerState<_VoiceSetupSheet> {
  late String _mode;
  late String _voiceKey;
  late String _voiceName;
  late String _locale;
  late double _rate;
  late double _pitch;
  List<VoiceOption> _online = VoiceOption.fallback;
  List<Map<String, String>> _deviceVoices = const [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final tts = ref.read(ttsProvider);
    _mode = ref.read(voiceModeProvider).value ?? 'natural';
    _voiceKey = ref.read(voiceKeyProvider).value ?? 'elevenlabs:nana';
    _voiceName = tts.voiceName;
    _locale = tts.locale;
    _rate = tts.rate;
    _pitch = tts.pitch;
    ref.read(voiceCatalogProvider.future).then((found) {
      if (mounted) setState(() => _online = found);
    });
    tts.availableVoices().then((_) {
      if (!mounted) return;
      final language = _locale.split('-').first.toLowerCase();
      final entries = tts.voiceEntries;
      final matching = entries
          .where((e) => (e['locale'] ?? '').toLowerCase().startsWith(language))
          .toList();
      // Several engine voices share a locale and variant; keep one per label
      // so the picker never shows the same-looking option twice.
      final seen = <String>{};
      final unique = <Map<String, String>>[];
      for (final entry in matching.isNotEmpty ? matching : entries) {
        final label = _deviceVoiceLabel(
          entry['name'] ?? '',
          entry['locale'] ?? '',
        );
        if (seen.add(label)) unique.add(entry);
      }
      setState(() => _deviceVoices = unique);
    });
  }

  static const _languages = {
    'en': 'English',
    'dag': 'Dagbani',
    'tw': 'Twi',
    'ha': 'Hausa',
    'ar': 'Arabic',
    'fr': 'French',
    'yo': 'Yoruba',
    'ig': 'Igbo',
  };
  static const _regions = {
    'US': 'United States',
    'GB': 'United Kingdom',
    'AU': 'Australia',
    'GH': 'Ghana',
    'NG': 'Nigeria',
    'CA': 'Canada',
    'IN': 'India',
  };

  /// Builds a readable label from the voice's locale and engine variant,
  /// e.g. `En-us-x-tpf-local` → "English (United States) · on-device".
  String _deviceVoiceLabel(String raw, String locale) {
    final code = locale.isEmpty ? raw : locale;
    final parts = code.replaceAll('_', '-').split('-');
    final language = parts.isNotEmpty ? parts.first.toLowerCase() : '';
    final region = parts.length > 1 ? parts[1].toUpperCase() : '';
    final languageName = _languages[language] ?? language.toUpperCase();
    final variant = <String>[];
    final lowerRaw = raw.toLowerCase();
    if (lowerRaw.contains('local')) variant.add('on-device');
    if (lowerRaw.contains('network')) variant.add('online');
    if (lowerRaw.contains('compact')) variant.add('compact');
    if (lowerRaw.contains('female')) variant.add('female');
    if (lowerRaw.contains('male') && !lowerRaw.contains('female')) {
      variant.add('male');
    }
    final name = region.isEmpty
        ? languageName
        : '$languageName (${_regions[region] ?? region})';
    if (variant.isNotEmpty) return '$name · ${variant.join(' · ')}';
    if (languageName.isNotEmpty && languageName != code) return name;
    final cleaned = raw
        .replaceAll(RegExp(r'^com\.[\w.]+\s*'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return cleaned.isEmpty ? 'Phone voice' : cleaned;
  }

  Future<void> _setMode(String mode) async {
    setState(() => _mode = mode);
    await ref.read(voiceModeProvider.notifier).setMode(mode);
  }

  Future<void> _pickOnline(VoiceOption option) async {
    setState(() => _voiceKey = option.key);
    await ref
        .read(voiceKeyProvider.notifier)
        .setVoice(option.key, option.provider);
    if (_mode != 'natural') await _setMode('natural');
  }

  Future<void> _previewNatural() async {
    setState(() => _busy = true);
    try {
      final previous = _mode;
      await ref.read(voiceModeProvider.notifier).setMode('natural');
      await ref.read(nanaVoiceProvider).speak(_sample);
      await ref.read(voiceModeProvider.notifier).setMode(previous);
    } catch (_) {}
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _previewPhone() async {
    setState(() => _busy = true);
    try {
      await ref.read(ttsProvider).preview(
            voiceName: _voiceName,
            locale: _locale,
            rate: _rate,
            pitch: _pitch,
            text: _sample,
          );
    } catch (_) {}
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _save() async {
    await ref.read(ttsProvider).save(
          voiceName: _voiceName,
          locale: _locale,
          rate: _rate,
          pitch: _pitch,
        );
    await ref.read(voiceModeProvider.notifier).setMode(_mode);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      maxChildSize: 0.96,
      minChildSize: 0.6,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(22, 8, 22, 28),
        children: [
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.outline.withAlpha(80),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('Choose Nana\'s voice', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text(
            'Natural voices need internet. The phone voice always works, even '
            'with no signal.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'natural',
                label: Text('Natural'),
                icon: Icon(Icons.auto_awesome_rounded, size: 16),
              ),
              ButtonSegment(
                value: 'device',
                label: Text('Phone voice'),
                icon: Icon(Icons.phonelink_setup_rounded, size: 16),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: (s) => _setMode(s.first),
          ),
          const SizedBox(height: 22),
          if (_mode == 'natural') ...[
            Text(
              'NATURAL VOICES · ONLINE',
              style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 1.1),
            ),
            const SizedBox(height: 8),
            RadioGroup<String>(
              groupValue: _voiceKey,
              onChanged: (v) async {
                if (v == null) return;
                for (final option in _online) {
                  if (option.key == v) {
                    await _pickOnline(option);
                    return;
                  }
                }
              },
              child: Column(
                children: [
                  for (final option in _online)
                    RadioListTile<String>(
                      value: option.key,
                      title: Text(option.label),
                      subtitle: Text(
                        option.provider == 'fish_audio'
                            ? 'Fish Audio · needs internet'
                            : 'ElevenLabs · needs internet',
                      ),
                    ),
                ],
              ),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : _previewNatural,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Hear the selected voice'),
            ),
          ] else ...[
            Text(
              'PHONE VOICE · ALWAYS OFFLINE',
              style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 1.1),
            ),
            const SizedBox(height: 8),
            Text(
              'Device voices are generated on the phone, so they sound less '
              'natural than Nana\'s online voices. A slower speed often sounds '
              'calmer.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _deviceVoices.any((v) => v['name'] == _voiceName)
                  ? _voiceName
                  : (_deviceVoices.isNotEmpty
                      ? _deviceVoices.first['name']
                      : null),
              decoration: const InputDecoration(
                labelText: 'Phone voice',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem(value: '', child: Text('Phone default')),
                for (final entry in _deviceVoices)
                  DropdownMenuItem(
                    value: entry['name'],
                    child: Text(
                      _deviceVoiceLabel(
                        entry['name'] ?? '',
                        entry['locale'] ?? '',
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _voiceName = v ?? ''),
            ),
            const SizedBox(height: 14),
            Text('Speed: ${_rate.toStringAsFixed(2)}×'),
            Slider(
              value: _rate,
              min: TtsService.minRate,
              max: TtsService.maxRate,
              divisions: 8,
              label: '${_rate.toStringAsFixed(2)}×',
              onChanged: (v) => setState(() => _rate = v),
            ),
            Text('Pitch: ${_pitch.toStringAsFixed(2)}'),
            Slider(
              value: _pitch,
              min: TtsService.minPitch,
              max: TtsService.maxPitch,
              divisions: 8,
              label: _pitch.toStringAsFixed(2),
              onChanged: (v) => setState(() => _pitch = v),
            ),
            TextButton.icon(
              onPressed: () {
                final fuller = _deviceVoices
                    .where(
                      (v) => !(v['name'] ?? '').toLowerCase().contains('compact'),
                    )
                    .toList();
                setState(() {
                  _rate = 0.7;
                  _pitch = 0.95;
                  if (fuller.isNotEmpty) {
                    _voiceName = fuller.first['name'] ?? '';
                  }
                });
              },
              icon: const Icon(Icons.spa_rounded, size: 17),
              label: const Text('Use calmer reading'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : _previewPhone,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Hear the phone voice'),
            ),
          ],
          const SizedBox(height: 22),
          FilledButton.icon(
            onPressed: _busy ? null : _save,
            icon: const Icon(Icons.check_rounded),
            label: const Text('Save voice'),
          ),
        ],
      ),
    );
  }
}
