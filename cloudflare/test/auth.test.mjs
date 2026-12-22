import { test } from 'node:test';
import assert from 'node:assert/strict';
import { AuthError, verifyFirebaseToken } from '../src/auth.js';

const PROJECT = 'riberta';
const NOW = 1_800_000_000;

const encode = (value) => Buffer.from(typeof value === 'string' ? value : JSON.stringify(value)).toString('base64url');

async function makeSigner(kid) {
  const pair = await crypto.subtle.generateKey(
    { name: 'RSASSA-PKCS1-v1_5', modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: 'SHA-256' },
    true, ['sign', 'verify']);
  const jwk = { ...(await crypto.subtle.exportKey('jwk', pair.publicKey)), kid, alg: 'RS256', use: 'sig' };
  async function sign(claims, header = { alg: 'RS256', kid, typ: 'JWT' }) {
    const body = `${encode(header)}.${encode(claims)}`;
    const signature = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', pair.privateKey, new TextEncoder().encode(body));
    return `${body}.${Buffer.from(signature).toString('base64url')}`;
  }
  return { jwk, sign };
}

const good = (overrides = {}) => ({
  iss: `https://securetoken.google.com/${PROJECT}`,
  aud: PROJECT,
  auth_time: NOW - 100,
  user_id: 'user-1',
  sub: 'user-1',
  iat: NOW - 60,
  exp: NOW + 3000,
  firebase: { identities: {}, sign_in_provider: 'anonymous' },
  ...overrides,
});

const google = await makeSigner('google-key');
const stranger = await makeSigner('google-key'); // same key ID, different key
const options = { keys: async () => [google.jwk], now: NOW };

async function rejects(token, reason) {
  await assert.rejects(verifyFirebaseToken(token, PROJECT, options), AuthError, reason);
}

test('a valid anonymous ID token gives the uid', async () => {
  const token = await google.sign(good());
  assert.deepEqual(await verifyFirebaseToken(token, PROJECT, options), { uid: 'user-1' });
});

test('tokens for another project, issuer or a forged signature are refused', async () => {
  await rejects(await google.sign(good({ aud: 'someone-else' })), 'audience');
  await rejects(await google.sign(good({ iss: 'https://securetoken.google.com/someone-else' })), 'issuer');
  await rejects(await stranger.sign(good()), 'signature');
  await rejects(await google.sign(good(), { alg: 'RS256', kid: 'unknown', typ: 'JWT' }), 'unknown key');
});

test('expired and future tokens are refused', async () => {
  await rejects(await google.sign(good({ exp: NOW - 120 })), 'expired');
  await rejects(await google.sign(good({ iat: NOW + 600 })), 'issued in the future');
  await rejects(await google.sign(good({ auth_time: NOW + 600 })), 'auth time');
});

test('a token must name a user', async () => {
  await rejects(await google.sign(good({ sub: '' })), 'empty subject');
  await rejects(await google.sign(good({ sub: 'x'.repeat(129) })), 'long subject');
  await rejects(await google.sign(good({ sub: 42 })), 'number subject');
});

test('unsigned, other-algorithm and garbled tokens are refused', async () => {
  const claims = encode(good());
  await rejects(`${encode({ alg: 'none', kid: 'google-key' })}.${claims}.`, 'alg none');
  await rejects(`${encode({ alg: 'HS256', kid: 'google-key' })}.${claims}.abc`, 'HS256');
  await rejects('not-a-token', 'one part');
  await rejects('a.b.c', 'not base64 JSON');
  await rejects('', 'empty');
  await rejects(undefined, 'missing');
  await rejects('x'.repeat(5000), 'too long');
});

test('a project ID is required', async () => {
  const token = await google.sign(good());
  await assert.rejects(verifyFirebaseToken(token, undefined, options), AuthError);
});
