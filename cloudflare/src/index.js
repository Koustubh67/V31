// Riberta AI ideas: one endpoint, POST /v1/suggest.
//
// The Gemini API key lives only here, as the Worker secret GEMINI_API_KEY. The app never sees
// it. Every request needs the Firebase ID token of a signed-in Riberta user, and requests
// are rate-limited per user and per IP address. Request bodies are never logged or stored.

import { AuthError, verifyFirebaseToken } from './auth.js';
import { BadRequest, BlockedError, UpstreamError, readRequest, suggest } from './suggest.js';

const MAX_BODY_BYTES = 8 * 1024;

function reply(status, body) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' },
  });
}

function failure(status, error, message) {
  return reply(status, { error, message });
}

async function allowed(limiter, key) {
  if (!limiter) return true;
  const { success } = await limiter.limit({ key });
  return success;
}

/** The request handler. `deps` swaps in fakes for tests. */
export async function handle(request, env, deps = {}) {
  const verify = deps.verify ?? verifyFirebaseToken;
  const ask = deps.suggest ?? suggest;

  const url = new URL(request.url);
  if (url.pathname !== '/v1/suggest') return failure(404, 'not_found', 'Not found.');
  if (request.method !== 'POST') return failure(405, 'method_not_allowed', 'Use POST.');

  const ip = request.headers.get('cf-connecting-ip') ?? 'unknown';
  if (!(await allowed(env.PER_IP, ip))) return failure(429, 'rate_limited', 'Too many requests. Try again in a minute.');

  const header = request.headers.get('authorization') ?? '';
  const token = header.startsWith('Bearer ') ? header.slice(7).trim() : '';
  let uid;
  try {
    ({ uid } = await verify(token, env.FIREBASE_PROJECT_ID));
  } catch (error) {
    if (!(error instanceof AuthError)) console.error('auth check failed', error?.message);
    return failure(401, 'unauthorized', 'Sign in to the app first.');
  }
  if (!(await allowed(env.PER_USER, uid))) return failure(429, 'rate_limited', 'Too many requests. Try again in a minute.');

  if (Number(request.headers.get('content-length') ?? 0) > MAX_BODY_BYTES) return failure(413, 'too_large', 'The request is too long.');
  const raw = await request.text();
  if (new TextEncoder().encode(raw).length > MAX_BODY_BYTES) return failure(413, 'too_large', 'The request is too long.');

  let input;
  try {
    input = readRequest(JSON.parse(raw));
  } catch (error) {
    if (error instanceof SyntaxError || error instanceof BadRequest) return failure(400, 'bad_request', 'The request is not valid.');
    throw error;
  }

  try {
    const suggestions = await ask(input, env);
    return reply(200, { suggestions });
  } catch (error) {
    if (error instanceof BlockedError) return failure(422, 'blocked', 'Try asking in another way.');
    if (error instanceof UpstreamError) {
      console.error('gemini', error.message);
      if (error.status === 429) return failure(503, 'busy', 'Ideas are busy right now. Try again in a minute.');
      return failure(502, 'unavailable', 'Ideas are not available right now. Try again soon.');
    }
    throw error;
  }
}

export default {
  async fetch(request, env) {
    try {
      return await handle(request, env);
    } catch (error) {
      console.error('unexpected', error?.message);
      return failure(500, 'internal', 'Something went wrong.');
    }
  },
};
