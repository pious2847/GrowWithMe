import 'nana_voice.dart';
import 'tts_service.dart';

/// Single entry point for every "read this aloud" action in the app.
/// Honours the caregiver's selected voice/mode everywhere instead of
/// silently falling back to the phone's built-in voice.
class AppVoice {
  AppVoice(this._mode, this._tts, this._nana);

  final String Function() _mode;
  final TtsService _tts;
  final NanaVoice _nana;

  Future<void> speak(String text, {bool immediate = false}) async {
    if (text.trim().isEmpty) return;
    // Urgent safety guidance and Phone-voice mode must speak with no network
    // wait. Everything else uses Nana's chosen voice, which already falls
    // back to the device voice when natural speech is unavailable.
    if (immediate || _mode() == 'device') {
      await _tts.speak(text);
      return;
    }
    await _nana.speak(text);
  }

  Future<void> stop() async {
    await _nana.stop();
  }
}
