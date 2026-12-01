const asyncHandler = require('../utils/asyncHandler');
const ApiError = require('../utils/apiError');
const nana = require('../services/nanaService');
const voice = require('../services/voiceService');
const logger = require('../utils/logger');
const { userRef } = require('../utils/privacy');

/// Last-resort reply when every model provider is unavailable. The app has
/// its own local brain too, but returning a safe answer here keeps the API
/// from emitting 500s on stage and gives older app versions something kind.
function safeLocalReply(text) {
  const t = String(text || '').toLowerCase();
  if (
    /\b(fever|sick|vomit|bleed|convuls|pain|unwell|not moving|weak|cough|diarrh)\b/.test(
      t
    )
  ) {
    return {
      say: 'I hear you. Let us check this properly and safely right now.',
      action: { name: 'start_health_check', params: {} },
    };
  }
  if (/\b(visit|calendar|today|remind)\b/.test(t)) {
    return {
      say: 'Your clinic visits are all in the Calendar tab. I will remind you before each one.',
      action: null,
    };
  }
  return {
    say: 'I am here. Ask me about food, your visits, or tell me if someone is unwell.',
    action: null,
  };
}

// POST /api/v1/assistant/chat { messages: [{role, content}], context: string }
// The app builds `context` locally (children, ages, today's visits) so the
// assistant works on the caregiver's real data without extra queries.
const chat = asyncHandler(async (req, res) => {
  if (!nana.configured()) {
    throw new ApiError(503, 'Assistant is not configured on this server (NVIDIA_API_KEY missing)');
  }
  const { messages = [], context = '' } = req.body || {};
  if (!Array.isArray(messages) || messages.length === 0) {
    throw ApiError.badRequest('messages array is required');
  }
  const safeMessages = messages
    .filter((m) => m && ['user', 'assistant'].includes(m.role) && typeof m.content === 'string')
    .map((m) => ({ role: m.role, content: m.content.slice(0, 2000) }));

  let reply;
  try {
    reply = await nana.chat(safeMessages, String(context).slice(0, 4000));
    reply.source = 'llm';
  } catch (err) {
    // Never fail the turn: a caregiver mid-conversation gets a safe, curated
    // reply and a 200, while the app falls back to its own local brain.
    logger.warn(`[nana] all providers unavailable (${err.message}) — using safe local reply`);
    const last = [...safeMessages].reverse().find((m) => m.role === 'user');
    reply = { ...safeLocalReply(last?.content), source: 'local' };
  }
  logger.info(
    `[nana] user=${userRef(req.user)} action=${reply.action ? reply.action.name : 'none'} source=${reply.source}`
  );
  res.json({ success: true, reply });
});

// POST /api/v1/assistant/speak { text, provider } -> audio/mpeg
const speak = asyncHandler(async (req, res) => {
  const { text, provider, voice: voiceKey } = req.body || {};
  if (!text || typeof text !== 'string') throw ApiError.badRequest('text is required');

  const selected = voiceKey ? voice.resolveVoice(voiceKey, provider) : null;
  const activeProvider = selected ? selected.provider : provider;
  if (!voice.configured(activeProvider)) {
    throw new ApiError(503, `Voice is not configured on this server for provider: ${activeProvider || 'default'}`);
  }

  // Quota exhausted recently — answer instantly so the app switches to its
  // device TTS without waiting on a doomed upstream call.
  if (voice.quotaBlocked(activeProvider)) {
    throw new ApiError(503, 'Natural voice temporarily unavailable (provider quota)');
  }

  let audio;
  try {
    audio = await voice.synthesize(text.slice(0, 900), provider, voiceKey);
  } catch (err) {
    throw new ApiError(503, 'Natural voice temporarily unavailable');
  }
  res.set('Content-Type', 'audio/mpeg');
  res.send(audio);
});

// POST /api/v1/assistant/checkin-questions { context }
// AI-personalized pregnancy check-in questions from the caregiver's history.
// The app merges them with its fixed danger-sign core before use.
const checkinQuestions = asyncHandler(async (req, res) => {
  if (!nana.configured()) {
    throw new ApiError(503, 'Assistant is not configured on this server');
  }
  const context = String(req.body?.context || '').slice(0, 4000);
  let questions = [];
  try {
    questions = await nana.checkinQuestions(context);
  } catch (err) {
    // The app always asks its fixed danger-sign core offline; AI questions
    // are an optional enhancement, never a hard dependency.
    logger.warn(`[nana] check-in questions unavailable (${err.message}) — using app's fixed core`);
  }
  logger.info(`[nana] check-in questions generated for ${userRef(req.user)}: ${questions.length}`);
  res.json({ success: true, questions });
});

// POST /api/v1/assistant/diet-plan { context }
const dietPlan = asyncHandler(async (req, res) => {
  if (!nana.configured()) {
    throw new ApiError(503, 'Assistant is not configured on this server');
  }
  const context = String(req.body?.context || '').slice(0, 4000);
  let plan;
  try {
    plan = await nana.dietPlan(context);
  } catch (err) {
    // The app has a vetted offline cookbook; let it take over quietly
    // instead of turning a provider outage into a 500 in the logs.
    logger.warn(`[nana] diet plan unavailable (${err.message}) — app uses offline cookbook`);
    return res.json({ success: true, plan: null, fallback: true });
  }
  logger.info(`[nana] diet plan generated for ${userRef(req.user)} (${plan.meals.length} meals)`);
  res.json({ success: true, plan });
});

// POST /api/v1/assistant/daily-tips { context }
const dailyTips = asyncHandler(async (req, res) => {
  if (!nana.configured()) {
    throw new ApiError(503, 'Assistant is not configured on this server');
  }
  const context = String(req.body?.context || '').slice(0, 4000);
  let tips = [];
  try {
    tips = await nana.dailyTips(context);
  } catch (err) {
    logger.warn(`[nana] daily tips unavailable (${err.message}) — app uses its static tip library`);
  }
  logger.info(`[nana] daily tips generated for ${userRef(req.user)}: ${tips.length}`);
  res.json({ success: true, tips });
});

// GET /api/v1/assistant/voices — friendly natural-voice choices for onboarding/settings.
const voices = asyncHandler(async (_req, res) => {
  res.json({ success: true, voices: voice.catalog() });
});

module.exports = { chat, speak, voices, checkinQuestions, dietPlan, dailyTips };
