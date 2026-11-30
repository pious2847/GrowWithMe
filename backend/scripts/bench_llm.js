/**
 * Demo-readiness latency probe for the Nana assistant.
 *
 * Usage:  node scripts/bench_llm.js
 * Prints time-to-first-byte and total time for a short ping and for a
 * realistic Nana chat turn against the configured NVIDIA NIM model.
 * API keys are read from .env and are never printed.
 */
require('dotenv').config({ path: require('path').join(__dirname, '..', '.env') });
const axios = require('axios');

const URL = 'https://integrate.api.nvidia.com/v1/chat/completions';
const KEY = process.env.NVIDIA_API_KEY;
const MODEL = process.env.NVIDIA_MODEL || 'meta/llama-3.1-8b-instruct';
const CANDIDATES = [
  'nvidia/nemotron-3.5-lightning-30b-a3b',
  'deepseek-ai/deepseek-v4.1-flash',
  'meta/llama-3.3-70b-instruct',
  'meta/llama-3.2-3b-instruct',
  'qwen/qwen3-235b-a22b',
  'google/gemma-3-4b-it',
  'mistralai/mistral-nemo-instruct-2407',
  'nvidia/llama-3.3-nemotron-super-49b-v1.5',
];

const SYSTEM = `You are Nana, a warm African grandmother helping a caregiver. Reply with ONLY JSON: {"say":"...","action":null}. Keep it short.`;
const CONTEXT = `Today: 2026-11-30\nCaregiver Name: Abdul\nCountry: Ghana (GH)\nChildren:\n- Ama, female, 4 months old\nNext visits:\n- 2026-12-02: Weighing`;

async function probe(model, system, user, maxTokens) {
  const started = Date.now();
  let firstByte = null;
  try {
    const res = await axios.post(
      URL,
      {
        model,
        temperature: 0.4,
        max_tokens: maxTokens,
        stream: true,
        messages: [
          { role: 'system', content: system },
          { role: 'user', content: user },
        ],
      },
      {
        headers: {
          Authorization: `Bearer ${KEY}`,
          'Content-Type': 'application/json',
          Accept: 'text/event-stream',
        },
        responseType: 'stream',
        timeout: 45000,
      }
    );
    await new Promise((resolve, reject) => {
      let done = false;
      res.data.on('data', (chunk) => {
        if (firstByte === null) firstByte = Date.now() - started;
      });
      res.data.on('end', resolve);
      res.data.on('error', reject);
      setTimeout(() => {
        if (!done) {
          done = true;
          res.data.destroy();
          resolve();
        }
      }, 45000);
    });
    return {
      model,
      ttfb: firstByte,
      total: Date.now() - started,
      ok: true,
    };
  } catch (err) {
    return {
      model,
      ttfb: firstByte,
      total: Date.now() - started,
      ok: false,
      error: `${err.response?.status || err.code || err.message}`.slice(0, 80),
    };
  }
}

(async () => {
  if (!KEY) {
    console.error('NVIDIA_API_KEY missing from backend/.env');
    process.exit(1);
  }
  console.log(`Configured model: ${MODEL}`);
  console.log('\n-- short ping (64 max tokens) --');
  for (const m of [...new Set(CANDIDATES)]) {
    const r = await probe(m, SYSTEM, 'Say hello in one short sentence.', 64);
    console.log(
      `${m.padEnd(48)} ${r.ok ? 'OK ' : 'ERR'} ` +
        `ttfb=${r.ttfb ?? '-'}ms total=${r.total}ms ${r.error || ''}`
    );
  }
  console.log('\n-- realistic Nana turn (700 max tokens, app context) --');
  for (const m of ['nvidia/nemotron-3.5-lightning-30b-a3b', MODEL]) {
    const r = await probe(
      m,
      SYSTEM,
      `CONTEXT:\n${CONTEXT}\n\nQUESTION: I want to add a baby. What should I do?`,
      700
    );
    console.log(
      `${m.padEnd(48)} ${r.ok ? 'OK ' : 'ERR'} ` +
        `ttfb=${r.ttfb ?? '-'}ms total=${r.total}ms ${r.error || ''}`
    );
  }
})();
