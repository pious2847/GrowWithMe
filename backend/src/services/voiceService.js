const axios = require('axios');
const env = require('../config/env');
const logger = require('../utils/logger');

const QUOTA_COOLDOWN_MS = 10 * 60 * 1000;
const quotaBlocks = {
  elevenlabs: 0,
  fish_audio: 0,
};

const getActiveProvider = (provider) => provider || env.voiceProvider;

const configured = (provider) => {
  const active = getActiveProvider(provider);
  if (active === 'fish_audio') return Boolean(env.fishaudio.apiKey);
  return Boolean(env.elevenlabs.apiKey);
};

const quotaBlocked = (provider) =>
  Date.now() < (quotaBlocks[getActiveProvider(provider)] || 0);

const blockQuota = (provider) => {
  quotaBlocks[getActiveProvider(provider)] = Date.now() + QUOTA_COOLDOWN_MS;
};

// Friendly names only — raw provider/voice IDs never reach the app UI.
const ELEVENLABS_VOICES = [
  {
    key: 'elevenlabs:nana',
    label: 'Nana · warm storyteller',
    provider: 'elevenlabs',
    id: env.elevenlabs.voiceId,
  },
  {
    key: 'elevenlabs:elli',
    label: 'Elli · gentle and clear',
    provider: 'elevenlabs',
    id: 'MF3mGyEYCl7XYWbV9V6O',
  },
  {
    key: 'elevenlabs:antoni',
    label: 'Antoni · calm and deep',
    provider: 'elevenlabs',
    id: 'ErXwobaYiN019PkySvjV',
  },
];

const FISH_VOICES = [
  {
    key: 'fish_audio:default',
    label: 'Nana · expressive',
    provider: 'fish_audio',
    id: env.fishaudio.voiceId,
  },
  ...env.fishaudio.extraVoices
    .filter((v) => v && (v.referenceId || v.id))
    .map((v, i) => ({
      key: `fish_audio:${v.key || `voice${i + 1}`}`,
      label: String(v.label || `Voice ${i + 1}`),
      provider: 'fish_audio',
      id: String(v.referenceId || v.id),
    })),
];

/** Voices the app may offer, with no provider internals exposed. */
function catalog() {
  return [...ELEVENLABS_VOICES, ...FISH_VOICES]
    .filter((v) => v.id && configured(v.provider))
    .map(({ key, label, provider }) => ({ key, label, provider }));
}

function resolveVoice(voiceKey, provider) {
  const all = [...ELEVENLABS_VOICES, ...FISH_VOICES];
  if (voiceKey) {
    const found = all.find((v) => v.key === voiceKey);
    if (found) return found;
  }
  const active = getActiveProvider(provider);
  return all.find((v) => v.provider === active) || all[0];
}

/**
 * Natural-voice TTS via ElevenLabs. Returns an MP3 buffer.
 */
async function synthesizeElevenLabs(text, voiceId) {
  const id = voiceId || env.elevenlabs.voiceId;
  const url = `https://api.elevenlabs.io/v1/text-to-speech/${id}`;
  try {
    const res = await axios.post(
      url,
      {
        text,
        model_id: 'eleven_turbo_v2_5',
        voice_settings: {
          stability: 0.45,
          similarity_boost: 0.75,
          style: 0.25,
          use_speaker_boost: true,
        },
      },
      {
        headers: {
          'xi-api-key': env.elevenlabs.apiKey,
          'Content-Type': 'application/json',
          Accept: 'audio/mpeg',
        },
        responseType: 'arraybuffer',
        timeout: 15000,
      }
    );
    logger.info(`[voice-elevenlabs] synthesized ${text.length} chars`);
    return Buffer.from(res.data);
  } catch (err) {
    const status = err.response && err.response.status;
    // Some free keys cannot use every premade voice. Fall back to the known
    // working default instead of leaving the caregiver with no audio.
    if (
      id !== env.elevenlabs.voiceId &&
      [401, 402, 403, 404].includes(status)
    ) {
      logger.warn(`[voice-elevenlabs] voice ${id} unavailable (${status}) — using default`);
      return synthesizeElevenLabs(text, env.elevenlabs.voiceId);
    }
    if (status === 402 || status === 401 || status === 429) {
      blockQuota('elevenlabs');
      logger.error(
        `[voice-elevenlabs] quota/credits exhausted (${status}) — pausing natural voice for 10 min`
      );
    } else {
      logger.error(`[voice-elevenlabs] synthesis failed (${status || err.message})`);
    }
    throw err;
  }
}

/**
 * Natural-voice TTS via Fish Audio. Returns an MP3 buffer.
 */
async function synthesizeFishAudio(text, referenceId) {
  const ref = referenceId || env.fishaudio.voiceId;
  try {
    const res = await axios.post(
      'https://api.fish.audio/v1/tts',
      {
        text,
        reference_id: ref,
        format: 'mp3',
      },
      {
        headers: {
          Authorization: `Bearer ${env.fishaudio.apiKey}`,
          'Content-Type': 'application/json',
          Accept: 'audio/mpeg',
          model: env.fishaudio.model,
        },
        responseType: 'arraybuffer',
        timeout: 15000,
      }
    );
    logger.info(`[voice-fishaudio] synthesized ${text.length} chars`);
    return Buffer.from(res.data);
  } catch (err) {
    const status = err.response && err.response.status;
    if (status === 402 || status === 401 || status === 429) {
      blockQuota('fish_audio');
      logger.error(
        `[voice-fishaudio] quota/credits exhausted (${status}) — pausing natural voice for 10 min`
      );
    } else {
      logger.error(`[voice-fishaudio] synthesis failed (${status || err.message})`);
    }
    throw err;
  }
}

/**
 * Synthesize voice. Repeated phrases (greetings, daily briefing, demo script)
 * are cached in memory — no provider latency or quota burn on replay.
 */
const audioCache = new Map();
const AUDIO_CACHE_MAX = 120;

async function synthesize(text, provider = null, voiceKey = null) {
  const voice = resolveVoice(voiceKey, provider);
  const active = voice.provider;
  if (!configured(active)) {
    throw new Error(`Voice provider not configured: ${active}`);
  }
  const key = `${voice.id}|${text}`;
  if (audioCache.has(key)) {
    const hit = audioCache.get(key);
    audioCache.delete(key);
    audioCache.set(key, hit);
    logger.info(`[voice] cache hit (${text.length} chars)`);
    return hit;
  }
  const audio =
    active === 'fish_audio'
      ? await synthesizeFishAudio(text, voice.id)
      : await synthesizeElevenLabs(text, voice.id);
  audioCache.set(key, audio);
  if (audioCache.size > AUDIO_CACHE_MAX) {
    audioCache.delete(audioCache.keys().next().value);
  }
  return audio;
}

module.exports = { synthesize, configured, quotaBlocked, catalog, resolveVoice };
