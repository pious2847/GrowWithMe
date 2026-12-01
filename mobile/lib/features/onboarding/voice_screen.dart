import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../data/voice/voice_catalog.dart';

const _sample = 'Hello, I am Nana. Let us check on the baby together.';

/// Final onboarding step: pick how Nana sounds before entering the app.
/// Everything can be changed later in Settings.
class VoiceOnboardingScreen extends ConsumerStatefulWidget {
  const VoiceOnboardingScreen({super.key});

  @override
  ConsumerState<VoiceOnboardingScreen> createState() =>
      _VoiceOnboardingScreenState();
}

class _VoiceOnboardingScreenState extends ConsumerState<VoiceOnboardingScreen> {
  late String _mode;
  late String _voiceKey;
  List<VoiceOption> _voices = VoiceOption.fallback;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _mode = ref.read(voiceModeProvider).value ?? 'natural';
    _voiceKey = ref.read(voiceKeyProvider).value ?? 'elevenlabs:nana';
    ref.read(voiceCatalogProvider.future).then((found) {
      if (mounted) setState(() => _voices = found);
    });
  }

  Future<void> _pick(VoiceOption option) async {
    setState(() => _voiceKey = option.key);
    await ref
        .read(voiceKeyProvider.notifier)
        .setVoice(option.key, option.provider);
    await ref.read(voiceModeProvider.notifier).setMode('natural');
    setState(() => _mode = 'natural');
  }

  Future<void> _pickPhone() async {
    setState(() => _mode = 'device');
    await ref.read(voiceModeProvider.notifier).setMode('device');
  }

  Future<void> _previewVoice([String? key]) async {
    setState(() => _busy = true);
    try {
      if (key == null) {
        await ref.read(ttsProvider).speak(_sample);
      } else {
        final previousMode = _mode;
        final previousKey = _voiceKey;
        final previousProvider = previousKey.startsWith('fish_audio:')
            ? 'fish_audio'
            : 'elevenlabs';
        final option = _voices.where((v) => v.key == key).first;
        await ref.read(voiceModeProvider.notifier).setMode('natural');
        await ref
            .read(voiceKeyProvider.notifier)
            .setVoice(option.key, option.provider);
        await ref.read(nanaVoiceProvider).speak(_sample);
        await ref.read(voiceModeProvider.notifier).setMode(previousMode);
        await ref
            .read(voiceKeyProvider.notifier)
            .setVoice(previousKey, previousProvider);
      }
    } catch (_) {}
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _continue() async {
    await ref.read(voiceModeProvider.notifier).setMode(_mode);
    ref.read(authControllerProvider.notifier).signedIn();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nana\'s voice'),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 30),
          children: [
            Icon(Icons.graphic_eq_rounded,
                size: 46, color: theme.colorScheme.primary),
            const SizedBox(height: 14),
            Text('How should Nana sound?',
                style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              'Choose a voice for Nana. You can change it any time in Settings.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 22),
            Text('NATURAL VOICES · ONLINE',
                style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 1.1)),
            const SizedBox(height: 8),
            RadioGroup<String>(
              groupValue: _mode == 'natural' ? _voiceKey : '',
              onChanged: (key) async {
                final matches = _voices.where((v) => v.key == key);
                final voice = matches.isEmpty ? null : matches.first;
                if (voice != null) await _pick(voice);
              },
              child: Column(
                children: [
                  for (final voice in _voices)
                    Card(
                      child: RadioListTile<String>(
                        value: voice.key,
                        title: Text(voice.label),
                        subtitle: Text(voice.provider == 'fish_audio'
                            ? 'Fish Audio · needs internet'
                            : 'ElevenLabs · needs internet'),
                        secondary: IconButton(
                          tooltip: 'Hear this voice',
                          onPressed:
                              _busy ? null : () => _previewVoice(voice.key),
                          icon: const Icon(Icons.play_circle_outline),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text('OFFLINE · PHONE VOICE',
                style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 1.1)),
            const SizedBox(height: 8),
            RadioGroup<String>(
              groupValue: _mode == 'device' ? 'device' : '',
              onChanged: (_) => _pickPhone(),
              child: Card(
                child: RadioListTile<String>(
                  value: 'device',
                  title: const Text('Use my phone voice'),
                  subtitle: const Text(
                    'Always works, even with no signal. Sounds less natural.',
                  ),
                  secondary: IconButton(
                    tooltip: 'Hear phone voice',
                    onPressed: _busy ? null : () => _previewVoice(),
                    icon: const Icon(Icons.play_circle_outline),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 26),
            FilledButton.icon(
              onPressed: _busy ? null : _continue,
              icon: const Icon(Icons.check_rounded),
              label: const Text('Continue to GrowWithMe'),
            ),
          ],
        ),
      ),
    );
  }
}
