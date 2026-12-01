import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/providers.dart';
import '../api/api_client.dart';
import 'tts_service.dart';

/// Nana's voice: natural speech from ElevenLabs/Fish Audio (via our backend proxy) when
/// online, falling back to the phone's built-in TTS ONLY when no natural speech
/// audio could be obtained — never both at once.
class NanaVoice {
  NanaVoice(this._api, this._tts, this._ref);

  final ApiClient _api;
  final TtsService _tts;
  final Ref _ref;
  final AudioPlayer _player = AudioPlayer();
  int _generation = 0;

  /// Natural speech is cached on device. Demo lines and common replies then
  /// play instantly with no network call, even if the venue Wi-Fi drops.
  Future<Directory> get _cacheDir async {
    final dir = await getApplicationSupportDirectory();
    final cache = Directory('${dir.path}/voice_cache');
    if (!await cache.exists()) await cache.create(recursive: true);
    return cache;
  }

  Future<File> _cacheFile(String provider, String voiceKey, String text) async {
    final key = md5.convert(utf8.encode('$provider|$voiceKey|$text')).toString();
    return File('${(await _cacheDir).path}/$key.mp3');
  }

  /// Speaks and resolves when playback FINISHES — so callers can chain
  /// "speak, then listen" like a phone call. A new speak() silences any
  /// previous one (both engines) before starting.
  Future<void> speak(String text) async {
    if (text.trim().isEmpty) return;
    final myGeneration = ++_generation;
    await stop();

    // 1. Try to obtain natural speech audio. Cache first, then network —
    //    nothing is audible until step 3, so there is never double audio.
    Uint8List? bytes;
    final voiceProvider =
        _ref.read(voiceProviderProvider).value ?? 'elevenlabs';
    final voiceKey =
        _ref.read(voiceKeyProvider).value ?? 'elevenlabs:nana';
    final voiceMode = _ref.read(voiceModeProvider).value ?? 'natural';
    File? cacheFile;
    if (voiceMode != 'device') {
      try {
        cacheFile = await _cacheFile(voiceProvider, voiceKey, text);
        if (await cacheFile.exists()) {
          bytes = await cacheFile.readAsBytes();
          debugPrint('[nana_voice] cache hit: ${bytes.length} bytes');
        }
      } catch (_) {
        cacheFile = null;
      }
    }

    if (bytes == null && voiceMode != 'device') {
      try {
        final res = await _api.dio.post<List<int>>(
          '/assistant/speak',
          data: {'text': text, 'provider': voiceProvider, 'voice': voiceKey},
          options: Options(
            responseType: ResponseType.bytes,
            // Short timeout: a slow venue network must not leave the
            // caregiver staring at a silent phone.
            receiveTimeout: const Duration(seconds: 12),
          ),
        );
        if (res.data != null && res.data!.isNotEmpty) {
          bytes = Uint8List.fromList(res.data!);
          if (cacheFile != null) {
            try {
              await cacheFile.writeAsBytes(bytes, flush: true);
            } catch (_) {}
          }
        }
        debugPrint('[nana_voice] fetch ok: ${bytes?.length ?? 0} bytes');
      } catch (e) {
        debugPrint('[nana_voice] fetch FAILED: $e');
        bytes = null;
      }
    }
    // A newer speak() started while we were fetching — abandon quietly.
    if (myGeneration != _generation) return;

    // 2. No audio obtained (offline / quota / error) → phone voice, alone.
    if (bytes == null) {
      debugPrint('[nana_voice] no audio -> phone TTS fallback');
      try {
        await _tts.speak(text);
      } catch (_) {}
      return;
    }

    // 3. Audio obtained → play it from a temp FILE (byte-source playback is
    //    unreliable on some Android builds). If playback still breaks,
    //    SILENCE the player first, then let the phone voice take over —
    //    never overlap.
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/nana_voice_$myGeneration.mp3');
      await file.writeAsBytes(bytes, flush: true);
      debugPrint('[nana_voice] wrote ${file.path}');
      if (myGeneration != _generation) return;
      await _player.play(DeviceFileSource(file.path));
      debugPrint('[nana_voice] playback started');
      try {
        await _player.onPlayerComplete.first.timeout(
          const Duration(seconds: 90),
        );
      } on TimeoutException {
        debugPrint('[nana_voice] gave up waiting for completion');
      }
      debugPrint('[nana_voice] playback completed');
      // Best-effort cleanup of this clip.
      try {
        await file.delete();
      } catch (_) {}
    } catch (e) {
      debugPrint('[nana_voice] playback FAILED: $e -> phone TTS fallback');
      await _player.stop();
      if (myGeneration == _generation) {
        try {
          await _tts.speak(text);
        } catch (_) {}
      }
    }
  }

  Future<void> stop() async {
    await _player.stop();
    await _tts.stop();
  }
}
