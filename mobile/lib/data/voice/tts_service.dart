import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

const kTtsVoiceKey = 'ttsVoiceName';
const kTtsLocaleKey = 'ttsLocale';
const kTtsRateKey = 'ttsRate';
const kTtsPitchKey = 'ttsPitch';
const kTtsRateMigratedKey = 'ttsRateCalmMigrated';

/// Voice-first support: reads any app text aloud using the phone's built-in
/// TTS engine — for caregivers with limited literacy. This is the offline
/// fallback when natural speech cannot be fetched, so it is tuned to sound
/// as close to a calm human reader as the device engine allows.
class TtsService {
  TtsService() {
    _ready = _configure();
  }

  final FlutterTts _tts = FlutterTts();
  late final Future<void> _ready;

  List<dynamic> _voices = const [];
  String _voiceName = '';
  String _locale = 'en-US';
  double _rate = defaultRate;
  double _pitch = defaultPitch;
  int _generation = 0;

  /// Calm reading pace. Several Android OEM engines sound rushed even at 1.0.
  static const double defaultRate = 0.75;
  static const double defaultPitch = 1.0;
  static const double minRate = 0.5;
  static const double maxRate = 1.0;
  static const double minPitch = 0.8;
  static const double maxPitch = 1.2;

  /// Guards against a bad saved value (older builds allowed up to 1.3×).
  static double safeRate(double value) {
    if (value.isNaN || value.isInfinite) return defaultRate;
    return value.clamp(minRate, maxRate).toDouble();
  }

  static double safePitch(double value) {
    if (value.isNaN || value.isInfinite) return defaultPitch;
    return value.clamp(minPitch, maxPitch).toDouble();
  }

  String get voiceName => _voiceName;
  String get locale => _locale;
  double get rate => _rate;
  double get pitch => _pitch;

  /// Voice entries (name + locale) available on this device.
  List<Map<String, String>> get voiceEntries => _voices
      .whereType<Map>()
      .map(
        (v) => {
          'name': v['name']?.toString() ?? '',
          'locale': v['locale']?.toString() ?? '',
        },
      )
      .where((v) => v['name']!.isNotEmpty)
      .toList();

  /// Voice names available on this device (Google/Samsung/… engines differ).
  Future<List<String>> availableVoices() async {
    await _ready;
    return _voices
        .whereType<Map>()
        .map((v) => v['name']?.toString() ?? '')
        .where((n) => n.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
  }

  Future<void> _configure() async {
    // speak() resolves when playback finishes — enables call-style loops.
    await _tts.awaitSpeakCompletion(true);
    await refresh();
  }

  /// Re-read saved voice settings. Called after the voice setup sheet saves.
  Future<void> refresh() async {
    final prefs = await SharedPreferences.getInstance();
    _voiceName = prefs.getString(kTtsVoiceKey) ?? '';
    _locale = prefs.getString(kTtsLocaleKey) ?? 'en-US';
    // One-time migration: installs saved with the old 0.9/1.3× scale keep
    // reading too fast. Move them once to the calm default.
    final migrated = prefs.getBool(kTtsRateMigratedKey) ?? false;
    final storedRate = prefs.getDouble(kTtsRateKey);
    _rate = migrated ? safeRate(storedRate ?? defaultRate) : defaultRate;
    if (!migrated) {
      await prefs.setDouble(kTtsRateKey, defaultRate);
      await prefs.setBool(kTtsRateMigratedKey, true);
    }
    _pitch = safePitch(prefs.getDouble(kTtsPitchKey) ?? defaultPitch);
    try {
      _voices = await _tts.getVoices ?? const [];
    } catch (e) {
      debugPrint('[tts] voice list unavailable: $e');
      _voices = const [];
    }
    await _applySettings(
      voiceName: _voiceName,
      locale: _locale,
      rate: _rate,
      pitch: _pitch,
    );
  }

  Future<void> _applySettings({
    required String voiceName,
    required String locale,
    required double rate,
    required double pitch,
  }) async {
    await _tts.setLanguage(locale);
    await _tts.setSpeechRate(rate);
    await _tts.setPitch(pitch);
    await _tts.setVolume(1.0);
    if (voiceName.isEmpty) return;
    for (final v in _voices) {
      if (v is Map && v['name']?.toString() == voiceName) {
        await _tts.setVoice({
          'name': v['name'].toString(),
          'locale': (v['locale'] ?? locale).toString(),
        });
        return;
      }
    }
  }

  Future<void> save({
    required String voiceName,
    required String locale,
    required double rate,
    required double pitch,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kTtsVoiceKey, voiceName);
    await prefs.setString(kTtsLocaleKey, locale);
    await prefs.setDouble(kTtsRateKey, safeRate(rate));
    await prefs.setDouble(kTtsPitchKey, safePitch(pitch));
    await refresh();
  }

  Future<void> speak(String text) async {
    await _ready;
    // Some Android engines reset rate/pitch after stop(); re-apply every time
    // so a later reply never comes out faster than the one before it.
    await _applySettings(
      voiceName: _voiceName,
      locale: _locale,
      rate: _rate,
      pitch: _pitch,
    );
    await _speakNow(text);
  }

  /// Speaks with unsaved settings from the setup sheet, then restores the
  /// saved ones so a preview can never change Nana's voice by accident.
  Future<void> preview({
    required String voiceName,
    required String locale,
    required double rate,
    required double pitch,
    required String text,
  }) async {
    await _ready;
    await _applySettings(
      voiceName: voiceName,
      locale: locale,
      rate: safeRate(rate),
      pitch: safePitch(pitch),
    );
    await _speakNow(text);
    await refresh();
  }

  Future<void> _speakNow(String text) async {
    final myGeneration = ++_generation;
    final clean = _spokenText(text);
    if (clean.isEmpty) return;
    await _tts.stop();
    if (myGeneration != _generation) return;

    // One utterance. Splitting into sentence chunks made several OEM engines
    // fire onDone before the audio finished, so the next chunk started while
    // the previous was still playing — the voice sounded like it sped up.
    // Utterances over ~4k chars are platform-limited; Nana's replies are far
    // shorter, so split only that rare case at a sentence boundary.
    for (final piece in _longTextPieces(clean)) {
      if (myGeneration != _generation) return;
      await _tts.speak(piece);
    }
  }

  Future<void> stop() async {
    _generation++;
    await _ready;
    await _tts.stop();
  }

  static String _spokenText(String text) {
    var s = text.replaceAll(
      RegExp(r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]', unicode: true),
      ' ',
    );
    s = s.replaceAll(RegExp(r'[#*_`>\[\]]'), '');
    s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    // A single long utterance has no breath pauses on many device engines.
    // Ending each clause with punctuation makes the engine pause naturally
    // without splitting into overlapping utterances.
    final clauses = s
        .split(RegExp(r'(?<=[.!?])\s+'))
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .map(
          (part) => part.endsWith('.') ||
                  part.endsWith('!') ||
                  part.endsWith('?')
              ? part
              : '$part.',
        );
    return clauses.join(' ');
  }

  static List<String> _longTextPieces(String text) {
    if (text.length <= 3500) return [text];
    final pieces = <String>[];
    var remaining = text;
    while (remaining.length > 3500) {
      var cut = remaining.lastIndexOf('. ', 3500);
      if (cut < 1000) cut = 3500;
      pieces.add(remaining.substring(0, cut + 1).trim());
      remaining = remaining.substring(cut + 1).trimLeft();
    }
    if (remaining.isNotEmpty) pieces.add(remaining);
    return pieces;
  }
}
