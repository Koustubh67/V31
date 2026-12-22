import { test } from 'node:test';
import assert from 'node:assert/strict';
import worker, { handle } from '../src/index.js';
import { AuthError } from '../src/auth.js';
import { BlockedError, UpstreamError } from '../src/suggest.js';

const URL = 'https://riberta-ai.example.workers.dev/v1/suggest';
const validBody = JSON.stringify({ kind: 'text', language: 'en', request: 'Weekend sale', shop: { name: 'Tea' } });

function post(body = validBody, headers = {}) {
  return new Request(URL, {
    method: 'POST',
    headers: { authorization: 'Bearer good-token', 'content-type': 'application/json', 'cf-connecting-ip': '203.0.113.5', ...headers },
    body,
  });
}

function limiter(allow = true) {
  const keys = [];
  return { keys, limit: async ({ key }) => { keys.push(key); return { success: allow }; } };
}

const deps = {
  verify: async (token, project) => {
    if (token !== 'good-token' || project !== 'riberta') throw new AuthError('bad');
    return { uid: 'user-1' };
  },
  suggest: async (input) => [`Idea for ${input.shop.name}`],
};

const env = () => ({ FIREBASE_PROJECT_ID: 'riberta', PER_IP: limiter(), PER_USER: limiter() });

async function json(response) {
  return { status: response.status, body: await response.json(), headers: response.headers };
}

test('a signed-in request gets suggestions', async () => {
  const environment = env();
  const { status, body, headers } = await json(await handle(post(), environment, deps));
  assert.equal(status, 200);
  assert.deepEqual(body, { suggestions: ['Idea for Tea'] });
  assert.equal(headers.get('access-control-allow-origin'), null, 'no CORS: browsers on other sites can’t use it');
  assert.equal(headers.get('cache-control'), 'no-store');
  assert.deepEqual(environment.PER_IP.keys, ['203.0.113.5']);
  assert.deepEqual(environment.PER_USER.keys, ['user-1']);
});

test('only POST /v1/suggest exists', async () => {
  assert.equal((await handle(new Request('https://x.dev/'), env(), deps)).status, 404);
  assert.equal((await handle(new Request('https://x.dev/v1/other', { method: 'POST' }), env(), deps)).status, 404);
  assert.equal((await handle(new Request(URL), env(), deps)).status, 405);
});

test('requests without a valid token are refused before any AI call', async () => {
  let called = false;
  const watching = { ...deps, suggest: async () => { called = true; return []; } };
  for (const headers of [{ authorization: '' }, { authorization: 'Bearer bad' }, { authorization: 'good-token' }]) {
    const { status, body } = await json(await handle(post(validBody, headers), env(), watching));
    assert.equal(status, 401);
    assert.equal(body.error, 'unauthorized');
  }
  assert.equal(called, false);
});

test('rate limits apply per IP and per user', async () => {
  const byIp = { ...env(), PER_IP: limiter(false) };
  assert.equal((await handle(post(), byIp, deps)).status, 429);
  const byUser = { ...env(), PER_USER: limiter(false) };
  const { status, body } = await json(await handle(post(), byUser, deps));
  assert.equal(status, 429);
  assert.equal(body.error, 'rate_limited');
});

test('oversized and invalid bodies are refused', async () => {
  assert.equal((await handle(post('x'.repeat(9000)), env(), deps)).status, 413);
  assert.equal((await handle(post('{not json'), env(), deps)).status, 400);
  assert.equal((await handle(post(JSON.stringify({ kind: 'chat' })), env(), deps)).status, 400);
});

test('AI failures become short, safe messages', async () => {
  const cases = [
    [new BlockedError('SAFETY-internal-detail'), 422, 'blocked'],
    [new UpstreamError('gemini-2.5-flash: HTTP 429 internal-detail', 429), 503, 'busy'],
    [new UpstreamError('gemini-2.5-flash: HTTP 500 internal-detail', 500), 502, 'unavailable'],
  ];
  for (const [error, status, code] of cases) {
    const failing = { ...deps, suggest: async () => { throw error; } };
    const result = await json(await handle(post(), env(), failing));
    assert.equal(result.status, status);
    assert.equal(result.body.error, code);
    assert.ok(!JSON.stringify(result.body).includes(error.message), 'internal details stay inside');
  }
});

test('unexpected errors are caught by the entry point', async () => {
  // No token checker can run without a project ID, and the default checker isn't faked here.
  const response = await worker.fetch(new Request('https://x.dev/nothing'), {});
  assert.equal(response.status, 404);
});
