// Checks Firebase ID tokens, so only people signed in to the Riberta app can ask for ideas.
// The app signs everyone in anonymously; its ID token is a JWT signed by Google (RS256).
// See https://firebase.google.com/docs/auth/admin/verify-id-tokens#verify_id_tokens_using_a_third-party_jwt_library

const KEYS_URL = 'https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com';
const CLOCK_SKEW_SECONDS = 30;
const MAX_TOKEN_LENGTH = 4096;

export class AuthError extends Error {}

let keyCache = { keys: [], fetchedAt: 0, expiresAt: 0 };

/** Google's current public keys for Firebase ID tokens, cached for as long as Google allows. */
async function googleKeys({ refresh = false } = {}) {
  const now = Date.now();
  // A forced refresh (unknown key ID) is allowed at most once a minute.
  if (keyCache.expiresAt > now && !(refresh && now - keyCache.fetchedAt > 60_000)) return keyCache.keys;
  const response = await fetch(KEYS_URL);
  if (!response.ok) throw new AuthError(`keys ${response.status}`);
  const body = await response.json();
  const maxAge = Number(/max-age=(\d+)/.exec(response.headers.get('cache-control') ?? '')?.[1] ?? 3600);
  keyCache = { keys: Array.isArray(body.keys) ? body.keys : [], fetchedAt: now, expiresAt: now + Math.min(maxAge, 6 * 3600) * 1000 };
  return keyCache.keys;
}

function base64UrlBytes(text) {
  if (!/^[A-Za-z0-9_-]*$/.test(text)) throw new AuthError('malformed');
  let base64 = text.replace(/-/g, '+').replace(/_/g, '/');
  while (base64.length % 4) base64 += '=';
  const binary = atob(base64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes;
}

function base64UrlJSON(text) {
  try {
    return JSON.parse(new TextDecoder().decode(base64UrlBytes(text)));
  } catch {
    throw new AuthError('malformed');
  }
}

/**
 * Returns `{ uid }` for a valid Firebase ID token of `projectId`, or throws `AuthError`.
 * `options.keys` and `options.now` (seconds) are for tests.
 */
export async function verifyFirebaseToken(token, projectId, options = {}) {
  if (typeof token !== 'string' || token.length === 0 || token.length > MAX_TOKEN_LENGTH) throw new AuthError('missing');
  if (typeof projectId !== 'string' || projectId.length === 0) throw new AuthError('not configured');
  const parts = token.split('.');
  if (parts.length !== 3) throw new AuthError('malformed');
  const header = base64UrlJSON(parts[0]);
  const claims = base64UrlJSON(parts[1]);
  if (header.alg !== 'RS256' || typeof header.kid !== 'string') throw new AuthError('algorithm');

  const loadKeys = options.keys ?? googleKeys;
  let jwk = (await loadKeys()).find((key) => key.kid === header.kid);
  if (!jwk && !options.keys) jwk = (await loadKeys({ refresh: true })).find((key) => key.kid === header.kid);
  if (!jwk) throw new AuthError('unknown key');

  const key = await crypto.subtle.importKey('jwk', { kty: jwk.kty, n: jwk.n, e: jwk.e, alg: 'RS256', ext: true },
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['verify']);
  const signed = new TextEncoder().encode(`${parts[0]}.${parts[1]}`);
  const valid = await crypto.subtle.verify('RSASSA-PKCS1-v1_5', key, base64UrlBytes(parts[2]), signed);
  if (!valid) throw new AuthError('signature');

  const now = options.now ?? Math.floor(Date.now() / 1000);
  if (claims.aud !== projectId) throw new AuthError('audience');
  if (claims.iss !== `https://securetoken.google.com/${projectId}`) throw new AuthError('issuer');
  if (typeof claims.exp !== 'number' || claims.exp <= now - CLOCK_SKEW_SECONDS) throw new AuthError('expired');
  if (typeof claims.iat !== 'number' || claims.iat > now + CLOCK_SKEW_SECONDS) throw new AuthError('issued in the future');
  if (claims.auth_time !== undefined && (typeof claims.auth_time !== 'number' || claims.auth_time > now + CLOCK_SKEW_SECONDS)) {
    throw new AuthError('auth time');
  }
  if (typeof claims.sub !== 'string' || claims.sub.length === 0 || claims.sub.length > 128) throw new AuthError('subject');
  return { uid: claims.sub };
}
