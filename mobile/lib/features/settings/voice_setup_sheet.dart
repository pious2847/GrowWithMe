import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../data/voice/tts_service.dart';

const _sample = 'Hello, I am Nana. Let us check on the baby together.';

/// Opens Nana's voice setup. Reachable from Settings and straight from the
/// Nana chat header, so a caregiver can choose a voice before a demo or a
/// clinic visit without hunting through menus.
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
  late String _provider;
  late String _voiceName;
  late String _locale;
  late double _rate;
  late double _pitch;
  List<String> _voices = const [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final tts = ref.read(ttsProvider);
    _provider = ref.read(voiceProviderProvider).value ?? 'elevenlabs';
    _voiceName = tts.voiceName;
    _locale = tts.locale;
    _rate = tts.rate;
    _pitch = tts.pitch;
    tts.availableVoices().then((found) {
      if (mounted) setState(() => _voices = found);
    });
  }

  Future<void> _previewNatural() async {
    setState(() => _busy = true);
    try {
      await ref.read(nanaVoiceProvider).speak(_sample);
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
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.88,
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
            'Pick how Nana sounds to you. You can change this any time.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'ONLINE · NATURAL VOICE',
            style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 1.1),
          ),
          const SizedBox(height: 8),
          RadioGroup<String>(
            groupValue: _provider,
            onChanged: (v) async {
              if (v == null) return;
              setState(() => _provider = v);
              await ref.read(voiceProviderProvider.notifier).setProvider(v);
            },
            child: const Column(
              children: [
                RadioListTile<String>(
                  value: 'elevenlabs',
                  title: Text('Warm storyteller'),
                  subtitle: Text('ElevenLabs · needs internet'),
                ),
                RadioListTile<String>(
                  value: 'fish_audio',
                  title: Text('Expressive voice'),
                  subtitle: Text('Fish Audio · needs internet'),
                ),
              ],
            ),
          ),
          OutlinedButton.icon(
            onPressed: _busy ? null : _previewNatural,
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Hear the online voice'),
          ),
          const SizedBox(height: 22),
          Text(
            'OFFLINE · PHONE VOICE',
            style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 1.1),
          ),
          const SizedBox(height: 8),
          Text(
            'This voice always works, even with no signal. It is used whenever '
            'the natural voice cannot be reached.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _voices.contains(_voiceName) ? _voiceName : null,
            decoration: const InputDecoration(
              labelText: 'Phone voice',
              border: OutlineInputBorder(),
            ),
            items: [
              const DropdownMenuItem(value: '', child: Text('Phone default')),
              for (final v in _voices)
                DropdownMenuItem(value: v, child: Text(v, overflow: TextOverflow.ellipsis)),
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
            min: 0.8,
            max: 1.2,
            divisions: 8,
            label: _pitch.toStringAsFixed(2),
            onChanged: (v) => setState(() => _pitch = v),
          ),
          OutlinedButton.icon(
            onPressed: _busy ? null : _previewPhone,
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Hear the phone voice'),
          ),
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
