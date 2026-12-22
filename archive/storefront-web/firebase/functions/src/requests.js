// Request helpers for the public site: routing, and deciding whether a hit is a person.

import { DEFAULT_TIME_ZONE } from './config.js';

/** `/p/{slug}` is a storefront page, `/c/{code}` is a QR code on a poster or hoarding. */
export function parsePath(path) {
  if (typeof path !== 'string') return null;
  const match = /^\/([pc])\/([a-z2-7]{10})\/?$/.exec(path.toLowerCase());
  if (!match) return null;
  return { kind: match[1] === 'p' ? 'page' : 'campaign', id: match[2] };
}

// Link-preview fetchers (WhatsApp, Instagram, Slack…), search crawlers, uptime monitors and
// scripts. They fetch pages but aren't customers, so they aren't counted.
const NOT_A_PERSON = /bot|crawl|spider|slurp|preview|facebookexternalhit|meta-externalagent|whatsapp|telegram|discord|slack|skype|linkedin|embedly|pinterest|vkshare|snapchat|bitly|curl|wget|python|httpclient|okhttp|go-http|java\/|axios|node-fetch|undici|headless|lighthouse|pagespeed|monitor|uptime/i;

/** Whether this request should count as a page view or QR scan. */
export function isCountable(method, headers = {}) {
  if (method !== 'GET') return false;
  const header = (name) => String(headers[name] ?? '').toLowerCase();
  const userAgent = header('user-agent');
  if (!userAgent || NOT_A_PERSON.test(userAgent)) return false;
  // Browsers prefetching or prerendering a link the user hasn't opened yet.
  if (/prefetch|prerender/.test(header('purpose') + header('sec-purpose') + header('x-purpose') + header('x-moz'))) {
    return false;
  }
  return true;
}

/** "yyyy-MM-dd" for `date` in `timeZone`, the same key the app uses for daily buckets. */
export function dayKey(date, timeZone = DEFAULT_TIME_ZONE) {
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone, year: 'numeric', month: '2-digit', day: '2-digit',
  }).formatToParts(date);
  const part = (type) => parts.find((p) => p.type === type)?.value ?? '00';
  return `${part('year')}-${part('month')}-${part('day')}`;
}
