// Turns an app request into a Gemini prompt, calls Gemini, and cleans up the answer.
// The worker only does these two jobs; it isn't a general chat proxy.

export const LANGUAGES = {
  en: ['English', 'Latin'],
  hi: ['Hindi', 'Devanagari'],
  mr: ['Marathi', 'Devanagari'],
  gu: ['Gujarati', 'Gujarati'],
  pa: ['Punjabi', 'Gurmukhi'],
  bn: ['Bengali', 'Bengali'],
  or: ['Odia', 'Odia'],
  ta: ['Tamil', 'Tamil'],
  te: ['Telugu', 'Telugu'],
  kn: ['Kannada', 'Kannada'],
  ml: ['Malayalam', 'Malayalam'],
  ur: ['Urdu', 'Urdu (Perso-Arabic)'],
  ne: ['Nepali', 'Devanagari'],
  ar: ['Arabic', 'Arabic'],
};

const FORMATS = {
  square: 'Instagram post',
  portrait: 'portrait social media post',
  story: 'story / WhatsApp status',
  poster: 'printed poster or flyer',
  banner: 'shop banner or hoarding',
};

/** What each kind of request returns: how many suggestions, and how long each may be. */
export const KINDS = {
  text: { count: 6, maxLength: 80, maxOutputTokens: 1024 },
  caption: { count: 3, maxLength: 700, maxOutputTokens: 2048 },
};

export const LIMITS = { request: 300, shopName: 120, place: 120, designName: 120, texts: 12, textLength: 200 };

export class BadRequest extends Error {}
export class UpstreamError extends Error {
  constructor(message, status) {
    super(message);
    this.status = status;
  }
}
export class BlockedError extends Error {}

/** Trims and shortens to at most `max` characters (code points, so letters aren't cut in half). */
function clean(value, max) {
  if (value === undefined || value === null) return '';
  if (typeof value !== 'string') throw new BadRequest('expected text');
  const chars = Array.from(value.replace(/\s+/g, ' ').trim());
  return chars.slice(0, max).join('').trim();
}

/** Checks the app's JSON body and returns only the fields the prompt uses. */
export function readRequest(body) {
  if (typeof body !== 'object' || body === null || Array.isArray(body)) throw new BadRequest('expected an object');
  const kind = body.kind;
  if (!Object.hasOwn(KINDS, kind)) throw new BadRequest('kind');
  const shop = body.shop ?? {};
  const design = body.design ?? {};
  if (typeof shop !== 'object' || typeof design !== 'object') throw new BadRequest('shop or design');
  const texts = design.texts ?? [];
  if (!Array.isArray(texts)) throw new BadRequest('texts');
  const language = typeof body.language === 'string' && Object.hasOwn(LANGUAGES, body.language) ? body.language : 'en';
  const format = typeof design.format === 'string' && Object.hasOwn(FORMATS, design.format) ? design.format : 'square';
  return {
    kind,
    language,
    request: clean(body.request, LIMITS.request),
    shop: { name: clean(shop.name, LIMITS.shopName), place: clean(shop.place, LIMITS.place) },
    design: {
      name: clean(design.name, LIMITS.designName),
      format,
      texts: texts.slice(0, LIMITS.texts).map((text) => clean(text, LIMITS.textLength)).filter(Boolean),
    },
  };
}

/** The system instruction and the user message for a request. */
export function buildPrompt(input, today = new Date()) {
  const [language, script] = LANGUAGES[input.language];
  const { count } = KINDS[input.kind];
  const facts = [
    '- Keep every fact the owner gives exactly as given: discounts, prices, dates and product names.',
    "- Don't make up facts about the shop, such as prices, dates, phone numbers or addresses. If the owner asks for offer ideas, you may suggest offers.",
    '- Only write marketing text for this shop. If the request asks for anything else, return an empty list.',
  ];
  const system = input.kind === 'text'
    ? [
      'You help the owner of a small local shop write the words on a poster or social media post they are designing.',
      'Rules:',
      `- Write every suggestion in ${language} (${script} script). Numbers, prices, brand names and the shop's name may stay as written.`,
      `- Give ${count} different suggestions. Each is one short line for the design: at most 8 words and 50 characters. Vary the tone: some bold and punchy, some warm.`,
      ...facts,
      '- No hashtags, quotation marks or numbering.',
    ].join('\n')
    : [
      'You help the owner of a small local shop write the caption they post with a design on WhatsApp, Instagram or Facebook.',
      'Rules:',
      `- Write in ${language} (${script} script). Hashtags may be in English. If a hashtag has a year, use the current one.`,
      `- Give ${count} different captions. Each has 2 to 4 short sentences, a few fitting emoji, a clear call to action (visit, call, order or message), and at most 5 relevant hashtags at the end. At most 450 characters each.`,
      ...facts,
    ].join('\n');

  const lines = [
    `Today: ${today.toISOString().slice(0, 10)}`,
    `Shop: ${input.shop.name || 'a local shop'}`,
    input.shop.place ? `Place: ${input.shop.place}` : null,
    `Design: ${input.design.name || 'untitled'} (${FORMATS[input.design.format]})`,
    input.design.texts.length ? `Text on the design now:\n${input.design.texts.map((text) => `- ${text}`).join('\n')}` : null,
    `Owner's request: ${input.request || (input.kind === 'text' ? 'Suggest text that suits this design.' : 'Write a caption to post with this design.')}`,
  ].filter(Boolean);
  return { system, user: lines.join('\n') };
}

/** Thinking makes these short answers much slower, so it's kept to the minimum each model allows. */
export function thinkingConfig(model) {
  if (model.startsWith('gemini-2.')) return { thinkingBudget: 0 };
  if (model.includes('lite')) return { thinkingLevel: 'minimal' };
  return { thinkingLevel: 'low' };
}

export function geminiBody(input, model) {
  const { system, user } = buildPrompt(input);
  const { count, maxOutputTokens } = KINDS[input.kind];
  return {
    systemInstruction: { parts: [{ text: system }] },
    contents: [{ role: 'user', parts: [{ text: user }] }],
    generationConfig: {
      responseMimeType: 'application/json',
      responseSchema: {
        type: 'OBJECT',
        properties: { suggestions: { type: 'ARRAY', items: { type: 'STRING' }, maxItems: count } },
        required: ['suggestions'],
      },
      temperature: 1,
      maxOutputTokens,
      thinkingConfig: thinkingConfig(model),
    },
  };
}

/** The suggestions in a Gemini reply: trimmed, without duplicates, and no longer than allowed. */
export function parseSuggestions(reply, kind) {
  if (reply?.promptFeedback?.blockReason) throw new BlockedError(reply.promptFeedback.blockReason);
  const candidate = reply?.candidates?.[0];
  if (['SAFETY', 'PROHIBITED_CONTENT', 'BLOCKLIST', 'SPII'].includes(candidate?.finishReason)) throw new BlockedError(candidate.finishReason);
  const text = (candidate?.content?.parts ?? []).filter((part) => !part.thought && typeof part.text === 'string').map((part) => part.text).join('');
  let parsed;
  try {
    parsed = JSON.parse(text);
  } catch {
    const match = /\{[\s\S]*\}/.exec(text);
    try {
      parsed = match ? JSON.parse(match[0]) : null;
    } catch {
      parsed = null;
    }
  }
  if (!parsed || !Array.isArray(parsed.suggestions)) throw new UpstreamError('unreadable reply', 502);
  const { count, maxLength } = KINDS[kind];
  const seen = new Set();
  const out = [];
  for (const item of parsed.suggestions) {
    if (typeof item !== 'string') continue;
    let value = item.trim().replace(/^["'“”‘’«»]+|["'“”‘’«»]+$/g, '').trim();
    if (kind === 'text') value = value.replace(/\s+/g, ' ').replace(/^\d+[.)]\s*/, '');
    value = Array.from(value).slice(0, maxLength).join('').trim();
    const key = value.toLocaleLowerCase();
    if (!value || seen.has(key)) continue;
    seen.add(key);
    out.push(value);
    if (out.length === count) break;
  }
  return out;
}

const RETRYABLE = new Set([408, 429, 500, 502, 503, 504]);

async function callModel(input, model, apiKey, fetchImpl, timeoutMs) {
  let response;
  try {
    response = await fetchImpl(`https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent`, {
      method: 'POST',
      headers: { 'content-type': 'application/json', 'x-goog-api-key': apiKey },
      body: JSON.stringify(geminiBody(input, model)),
      signal: AbortSignal.timeout(timeoutMs),
    });
  } catch (error) {
    throw new UpstreamError(`${model}: ${error?.name ?? 'network error'}`, 504);
  }
  if (!response.ok) throw new UpstreamError(`${model}: HTTP ${response.status}`, response.status);
  return parseSuggestions(await response.json(), input.kind);
}

/** Asks the main model, and the fallback model if the main one is busy or down. */
export async function suggest(input, env, { fetchImpl = fetch, timeoutMs = 20_000 } = {}) {
  if (!env.GEMINI_API_KEY) throw new UpstreamError('GEMINI_API_KEY is not set', 500);
  const models = [env.MODEL || 'gemini-2.5-flash', env.FALLBACK_MODEL].filter(Boolean);
  let lastError;
  for (const model of models) {
    try {
      return await callModel(input, model, env.GEMINI_API_KEY, fetchImpl, timeoutMs);
    } catch (error) {
      lastError = error;
      if (!(error instanceof UpstreamError) || !(RETRYABLE.has(error.status) || error.status === 404)) throw error;
    }
  }
  throw lastError;
}
