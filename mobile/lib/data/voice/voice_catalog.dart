/// A friendly, user-facing voice choice. Provider/voice IDs stay on the
/// server; the app only ever displays [label].
class VoiceOption {
  const VoiceOption({
    required this.key,
    required this.label,
    required this.provider,
  });

  final String key;
  final String label;
  final String provider;

  bool get isOnline => provider == 'elevenlabs' || provider == 'fish_audio';

  factory VoiceOption.fromJson(Map<String, dynamic> json) => VoiceOption(
        key: json['key']?.toString() ?? '',
        label: json['label']?.toString() ?? '',
        provider: json['provider']?.toString() ?? 'elevenlabs',
      );

  /// Used when the backend is unreachable during onboarding or setup.
  static const List<VoiceOption> fallback = [
    VoiceOption(key: 'elevenlabs:nana', label: 'Nana · warm storyteller', provider: 'elevenlabs'),
    VoiceOption(key: 'elevenlabs:elli', label: 'Elli · gentle and clear', provider: 'elevenlabs'),
    VoiceOption(key: 'elevenlabs:antoni', label: 'Antoni · calm and deep', provider: 'elevenlabs'),
    VoiceOption(key: 'fish_audio:default', label: 'Nana · expressive', provider: 'fish_audio'),
  ];
}
