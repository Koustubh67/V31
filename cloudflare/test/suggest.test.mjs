import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  BadRequest, BlockedError, KINDS, UpstreamError, buildPrompt, geminiBody, parseSuggestions, readRequest, suggest, thinkingConfig,
} from '../src/suggest.js';

const body = (overrides = {}) => ({
  kind: 'text',
  language: 'hi',
  request: 'Diwali sale, 20% off on kaju katli',
  shop: { name: 'Shree Krishna Sweets', place: 'Pune, Maharashtra, India' },
  design: { name: 'Mega sale', format: 'square', texts: ['MEGA SALE', '50% OFF'] },
  ...overrides,
});

const geminiReply = (suggestions, extra = {}) => ({
  candidates: [{ content: { parts: [{ text: JSON.stringify({ suggestions }) }] }, finishReason: 'STOP', ...extra }],
});

test('a request is checked and trimmed to what the prompt uses', () => {
  const input = readRequest(body({ request: `  ${'a'.repeat(400)}  `, extra: 'ignored', design: { texts: Array(20).fill('x'), format: 'nope' } }));
  assert.equal(input.kind, 'text');
  assert.equal(input.request.length, 300);
  assert.equal(input.design.texts.length, 12);
  assert.equal(input.design.format, 'square', 'unknown formats fall back');
  assert.equal(input.extra, undefined);
  assert.equal(readRequest(body({ language: 'xx' })).language, 'en', 'unknown languages fall back to English');
  // Letters made of several code units aren't cut in half.
  assert.equal(readRequest(body({ request: 'दि'.repeat(200) })).request, 'दि'.repeat(150));
});

test('bad requests are refused', () => {
  for (const bad of [null, [], 'text', body({ kind: 'chat' }), body({ kind: undefined }), body({ request: 42 }),
    body({ design: { texts: 'MEGA SALE' } }), body({ shop: { name: ['x'] } })]) {
    assert.throws(() => readRequest(bad), BadRequest, JSON.stringify(bad));
  }
});

test('the prompt asks for the shop language and keeps the facts', () => {
  const { system, user } = buildPrompt(readRequest(body()), new Date('2026-12-16T10:00:00Z'));
  assert.match(user, /^Today: 2026-12-16$/m, 'so hashtags and dates use the right year');
  assert.match(system, /Hindi \(Devanagari script\)/);
  assert.match(system, /Give 6 different suggestions/);
  assert.match(user, /Shop: Shree Krishna Sweets/);
  assert.match(user, /- MEGA SALE/);
  assert.match(user, /Owner's request: Diwali sale, 20% off on kaju katli/);
  const caption = buildPrompt(readRequest(body({ kind: 'caption', language: 'ta', request: '' })));
  assert.match(caption.system, /Tamil \(Tamil script\)/);
  assert.match(caption.system, /Give 3 different captions/);
  assert.match(caption.user, /Write a caption to post with this design/);
});

test('the Gemini request asks for JSON with thinking turned down', () => {
  const request = geminiBody(readRequest(body()), 'gemini-2.5-flash');
  assert.equal(request.generationConfig.responseMimeType, 'application/json');
  assert.equal(request.generationConfig.responseSchema.properties.suggestions.maxItems, KINDS.text.count);
  assert.deepEqual(thinkingConfig('gemini-2.5-flash'), { thinkingBudget: 0 });
  assert.deepEqual(thinkingConfig('gemini-3.5-flash-lite'), { thinkingLevel: 'minimal' });
  assert.deepEqual(thinkingConfig('gemini-3.8-flash'), { thinkingLevel: 'low' });
});

test('replies are cleaned: no quotes, numbering, duplicates or empty lines, and limited in number and length', () => {
  const reply = geminiReply(['"Diwali Dhamaka"', '1. Mega offer', 'diwali dhamaka', '  ', 42, 'x'.repeat(200), 'a', 'b', 'c', 'd']);
  const out = parseSuggestions(reply, 'text');
  assert.deepEqual(out.slice(0, 3), ['Diwali Dhamaka', 'Mega offer', 'x'.repeat(80)]);
  assert.equal(out.length, 6);
  // Thought parts are skipped, and JSON wrapped in other text is still found.
  const wrapped = { candidates: [{ content: { parts: [{ text: 'thinking…', thought: true }, { text: 'Here: {"suggestions":["Hi"]}' }] } }] };
  assert.deepEqual(parseSuggestions(wrapped, 'text'), ['Hi']);
  // Captions keep their line breaks.
  assert.deepEqual(parseSuggestions(geminiReply(['Line one.\nLine two #sale']), 'caption'), ['Line one.\nLine two #sale']);
});

test('blocked and unreadable replies are reported', () => {
  assert.throws(() => parseSuggestions({ promptFeedback: { blockReason: 'SAFETY' } }, 'text'), BlockedError);
  assert.throws(() => parseSuggestions({ candidates: [{ finishReason: 'SAFETY' }] }, 'text'), BlockedError);
  assert.throws(() => parseSuggestions({ candidates: [{ content: { parts: [{ text: 'no json' }] } }] }, 'text'), UpstreamError);
});

function fakeFetch(responses) {
  const calls = [];
  const fetchImpl = async (url, init) => {
    calls.push({ url, init });
    const next = responses.shift();
    if (next instanceof Error) throw next;
    return new Response(JSON.stringify(next.body), { status: next.status });
  };
  return { calls, fetchImpl };
}

const env = { GEMINI_API_KEY: 'test-key', MODEL: 'gemini-2.5-flash', FALLBACK_MODEL: 'gemini-3.5-flash-lite' };

test('the key goes in a header, never in the URL', async () => {
  const { calls, fetchImpl } = fakeFetch([{ status: 200, body: geminiReply(['Hello']) }]);
  assert.deepEqual(await suggest(readRequest(body()), env, { fetchImpl }), ['Hello']);
  assert.equal(calls.length, 1);
  assert.match(calls[0].url, /models\/gemini-2\.5-flash:generateContent$/);
  assert.ok(!calls[0].url.includes('test-key'));
  assert.equal(calls[0].init.headers['x-goog-api-key'], 'test-key');
});

test('a busy or failing main model falls back to the second model', async () => {
  for (const first of [{ status: 503, body: {} }, { status: 429, body: {} }, new TypeError('network'), { status: 200, body: { candidates: [] } }]) {
    const { calls, fetchImpl } = fakeFetch([first, { status: 200, body: geminiReply(['From fallback']) }]);
    assert.deepEqual(await suggest(readRequest(body()), env, { fetchImpl }), ['From fallback']);
    assert.match(calls[1].url, /gemini-3\.5-flash-lite/);
  }
});

test('a request the model refuses does not retry, and both models failing is reported', async () => {
  const blocked = fakeFetch([{ status: 200, body: { promptFeedback: { blockReason: 'SAFETY' } } }]);
  await assert.rejects(suggest(readRequest(body()), env, { fetchImpl: blocked.fetchImpl }), BlockedError);
  assert.equal(blocked.calls.length, 1);
  const down = fakeFetch([{ status: 503, body: {} }, { status: 500, body: {} }]);
  await assert.rejects(suggest(readRequest(body()), env, { fetchImpl: down.fetchImpl }), (error) => error instanceof UpstreamError && error.status === 500);
  const badKey = fakeFetch([{ status: 400, body: {} }]);
  await assert.rejects(suggest(readRequest(body()), env, { fetchImpl: badKey.fetchImpl }), UpstreamError);
  assert.equal(badKey.calls.length, 1, 'a bad request is not retried');
});

test('a missing key is reported', async () => {
  await assert.rejects(suggest(readRequest(body()), {}, { fetchImpl: async () => { throw new Error('should not call'); } }), UpstreamError);
});
