import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

const kTtsVoiceKey = 'ttsVoiceName';
const kTtsLocaleKey = 'ttsLocale';
const kTtsRateKey = 'ttsRate';
const kTtsPitchKey = 'ttsPitch';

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
  double _rate = 1.0;
  double _pitch = 1.0;

  static const double defaultRate = 1.0;
  static const double defaultPitch = 1.0;

  String get voiceName => _voiceName;
  String get locale => _locale;
  double get rate => _rate;
  double get pitch => _pitch;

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
    _rate = prefs.getDouble(kTtsRateKey) ?? defaultRate;
    _pitch = prefs.getDouble(kTtsPitchKey) ?? defaultPitch;
    try {
      _voices = await _tts.getVoices ?? const [];
    } catch (e) {
      debugPrint('[tts] voice list unavailable: $e');
      _voices = const [];
    }
    await _tts.setLanguage(_locale);
    await _tts.setSpeechRate(_rate);
    await _tts.setPitch(_pitch);
    await _tts.setVolume(1.0);
    await _applyVoice();
  }

  Future<void> _applyVoice() async {
    if (_voiceName.isEmpty) return;
    for (final v in _voices) {
      if (v is Map && v['name']?.toString() == _voiceName) {
        await _tts.setVoice({
          'name': v['name'].toString(),
          'locale': (v['locale'] ?? _locale).toString(),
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
    await prefs.setDouble(kTtsRateKey, rate);
    await prefs.setDouble(kTtsPitchKey, pitch);
    await refresh();
  }

  Future<void> speak(String text) async {
    await _ready;
    await _tts.stop();
    final clean = _spokenText(text);
    // Short sentence chunks get natural intonation from the engine instead of
    // one flat, breathless run — and avoid long-utterance cutoffs on Android.
    for (final chunk in _chunks(clean)) {
      await _tts.speak(chunk);
    }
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
    await _tts.stop();
    await _tts.setLanguage(locale);
    await _tts.setSpeechRate(rate);
    await _tts.setPitch(pitch);
    if (voiceName.isNotEmpty) {
      for (final v in _voices) {
        if (v is Map && v['name']?.toString() == voiceName) {
          await _tts.setVoice({
            'name': v['name'].toString(),
            'locale': (v['locale'] ?? locale).toString(),
          });
          break;
        }
      }
    }
    await speak(text);
    await refresh();
  }

  Future<void> stop() async {
    await _ready;
    await _tts.stop();
  }

  static String _spokenText(String text) {
    var s = text.replaceAll(
      RegExp(r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]', unicode: true),
      ' ',
    );
    s = s.replaceAll(RegExp(r'[#*_`>\[\]]'), '');
    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static List<String> _chunks(String text) {
    if (text.isEmpty) return const [];
    final sentences = text.split(RegExp(r'(?<=[.!?])\s+'));
    final out = <String>[];
    final buffer = StringBuffer();
    for (final s in sentences) {
      if (buffer.isNotEmpty && buffer.length + s.length > 220) {
        out.add(buffer.toString().trim());
        buffer.clear();
      }
      buffer.write('$s ');
    }
    if (buffer.toString().trim().isNotEmpty) {
      out.add(buffer.toString().trim());
    }
    return out;
  }
}
