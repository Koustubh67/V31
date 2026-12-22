import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { describe, test } from 'node:test';
import {
  campaignState, escapeHtml, initials, mapsLink, money, renderCampaign, renderNotFound, renderPage,
  telLink,
} from '../src/render.js';
import { dayKey, isCountable, parsePath } from '../src/requests.js';
import {
  asList, cleanPhone, cleanText, cleanTimeZone, publicCampaignFrom, publicPageFrom, publicProfileChanged,
} from '../src/sanitize.js';
import { forDatabase } from '../src/sync.js';

const NOW = new Date('2026-03-15T06:30:00Z');
const DAY = 24 * 60 * 60 * 1000;
const SAFARI = 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1';

function snapshot(overrides = {}) {
  return {
    style: 'classic',
    businessName: 'Roast & Crumb Café',
    tagline: 'Freshly brewed, every day',
    category: 'Café',
    accentColor: '#b45309',
    headline: 'Welcome!',
    about: 'Small-batch coffee.\nBaked fresh daily.',
    phone: '98765 43210',
    // Left over from an older app version: must never be published.
    whatsapp: '9876543210',
    address: '12, 4th Cross, Indiranagar',
    city: 'Bengaluru',
    openingHours: '8 am – 10 pm',
    currency: 'INR',
    items: [{ name: 'Cappuccino', price: 180 }, { name: 'Haircut', price: 350.5, detail: '45 min' }],
    offers: [
      { headline: 'Happy hours', offerText: '20% OFF', details: '3–6 pm', validUntil: new Date(NOW.getTime() + 3 * DAY) },
      { headline: 'Diwali', offerText: '30% OFF', details: '', validUntil: new Date(NOW.getTime() - DAY) },
    ],
    ...overrides,
  };
}

function campaign(overrides = {}) {
  return {
    id: 'C1', title: 'MG Road hoarding', format: 'banner', style: 'boldOffer', palette: 'brand',
    headline: 'Weekend Special', subheadline: 'Freshly brewed', offerText: '20% OFF', details: 'On all hot coffees',
    callToAction: 'Visit us today', featuredProductIds: ['P1'], showQRCode: true, showContact: true,
    startDate: new Date(NOW.getTime() - DAY), endDate: new Date(NOW.getTime() + 7 * DAY),
    placement: 'MG Road metro pillar 42', spend: 12000, publicCode: 'mgroadhrd2',
    scanCount: 40, scansByDay: { '2026-03-14': 40 },
    ...overrides,
  };
}

const profile = {
  name: 'Roast & Crumb Café', category: 'cafe', tagline: '', phone: '98765 43210', whatsapp: '9876543210',
  address: '12, 4th Cross', city: 'Bengaluru', openingHours: '', accentColor: '#B45309', currency: 'INR',
  timeZone: 'Asia/Kolkata', publicSlug: 'roastcrumb', templateId: 'cafe',
};

describe('sanitising', () => {
  test('strips invisible and bidi characters, collapses whitespace and caps by character', () => {
    assert.equal(cleanText('  Hi‮there​  you  ', 50), 'Hithere you');
    assert.equal(cleanText('😀😀😀', 2), '😀😀');
    assert.equal(cleanText('a\r\n\n\n\nb', 10, { multiline: true }), 'a\n\nb');
    assert.equal(cleanText(42, 10), '');
  });

  test('keeps only plausible phone numbers', () => {
    assert.equal(cleanPhone('+91 98765-43210'), '+91 98765-43210');
    assert.equal(cleanPhone('javascript:alert(1)'), '');
    assert.equal(cleanPhone('call 123'), '');
  });

  test('falls back to the default time zone for junk', () => {
    assert.equal(cleanTimeZone('Europe/London'), 'Europe/London');
    assert.equal(cleanTimeZone('Mars/Olympus'), 'Asia/Kolkata');
    assert.equal(cleanTimeZone({}), 'Asia/Kolkata');
  });

  test('a public page contains only whitelisted fields', () => {
    const page = publicPageFrom(snapshot({ sales: [{ total: 999 }], businessKey: 'secret', style: 'weird' }), {
      timeZone: 'Asia/Kolkata', now: NOW,
    });
    assert.deepEqual(Object.keys(page).sort(), [
      'about', 'accentColor', 'address', 'businessName', 'category', 'city', 'currency', 'headline', 'items',
      'offers', 'openingHours', 'phone', 'style', 'tagline', 'timeZone',
    ]);
    assert.equal(page.style, 'classic');
    assert.equal(page.accentColor, '#B45309');
    assert.equal(page.offers.length, 1, 'ended offers are dropped');
    assert.deepEqual(page.items[1], { name: 'Haircut', price: 350.5, detail: '45 min' });
  });

  test('a public page caps items and rejects bad values', () => {
    const items = Array.from({ length: 60 }, (_, i) => ({ name: `Item ${i}`, price: i === 0 ? -5 : i }));
    const page = publicPageFrom(snapshot({ items, accentColor: 'red;}body{display:none', currency: 'inr' }), { now: NOW });
    assert.equal(page.items.length, 40);
    assert.equal(page.items[0].price, null);
    assert.equal(page.accentColor, '#4F46E5');
    assert.equal(page.currency, 'INR');
  });

  test('a public campaign never includes spend, placement, counters or the catalogue', () => {
    const c = publicCampaignFrom(campaign(), profile);
    for (const field of ['spend', 'placement', 'scanCount', 'scansByDay', 'featuredProductIds', 'title', 'id', 'publicCode']) {
      assert.equal(field in c, false, field);
    }
    assert.equal(c.phone, '98765 43210');
    assert.equal('whatsapp' in c, false, 'WhatsApp numbers are no longer published');
    assert.equal(c.pageSlug, 'roastcrumb');
  });

  test('campaign dates stored as milliseconds are understood', () => {
    const c = publicCampaignFrom(campaign({ startDate: NOW.getTime(), endDate: NOW.getTime() + DAY }), profile);
    assert.equal(c.startDate.getTime(), NOW.getTime());
    assert.equal(c.endDate.getTime(), NOW.getTime() + DAY);
  });

  test('contact details stay off a campaign page when the design hides them', () => {
    const c = publicCampaignFrom(campaign({ showContact: false }), profile);
    assert.equal(c.phone, '');
    assert.equal(c.address, '');
    assert.equal(c.city, '');
  });

  test('lists read back from the Realtime Database, with or without gaps', () => {
    assert.deepEqual(asList(['a', null, 'b']), ['a', 'b']);
    assert.deepEqual(asList({ 2: 'c', 0: 'a', 10: 'z' }), ['a', 'c', 'z']);
    assert.deepEqual(asList(undefined), []);
    const page = publicPageFrom(snapshot({ items: { 0: { name: 'Tea', price: 20 }, 3: { name: 'Bun' } } }), { now: NOW });
    assert.deepEqual(page.items.map((item) => item.name), ['Tea', 'Bun']);
  });

  test('stored mirrors hold plain JSON: dates as milliseconds, nothing undefined', () => {
    const stored = forDatabase(publicPageFrom(snapshot(), { now: NOW }));
    assert.equal(typeof stored.offers[0].validUntil, 'number');
    assert.equal(JSON.stringify(stored).includes('undefined'), false);
    assert.deepEqual(forDatabase({ a: undefined, b: new Date(5), c: [new Date(6)] }), { b: 5, c: [6] });
  });

  test('profile changes that matter to public pages are detected', () => {
    assert.equal(publicProfileChanged(profile, { ...profile, name: 'New name' }), true);
    assert.equal(publicProfileChanged(profile, { ...profile, openingHours: '9–5' }), false);
    assert.equal(publicProfileChanged(profile, { ...profile, updatedAt: new Date() }), false);
  });
});

describe('requests', () => {
  test('routes only well-formed slugs and codes', () => {
    assert.deepEqual(parsePath('/p/roastcrumb'), { kind: 'page', id: 'roastcrumb' });
    assert.deepEqual(parsePath('/c/MGROADHRD2/'), { kind: 'campaign', id: 'mgroadhrd2' });
    for (const path of ['/p/', '/p/short', '/p/roastcrumb1', '/p/roast0rumb', '/x/roastcrumb', '/p/../c/roastcrumb', '/p/roastcrumb/extra']) {
      assert.equal(parsePath(path), null, path);
    }
  });

  test('counts people, not link previews, bots or prefetches', () => {
    assert.equal(isCountable('GET', { 'user-agent': SAFARI }), true);
    assert.equal(isCountable('HEAD', { 'user-agent': SAFARI }), false);
    assert.equal(isCountable('GET', {}), false);
    assert.equal(isCountable('GET', { 'user-agent': 'WhatsApp/2.24.1 i' }), false);
    assert.equal(isCountable('GET', { 'user-agent': 'facebookexternalhit/1.1' }), false);
    assert.equal(isCountable('GET', { 'user-agent': 'Mozilla/5.0 (compatible; Googlebot/2.1)' }), false);
    assert.equal(isCountable('GET', { 'user-agent': 'curl/8.4.0' }), false);
    assert.equal(isCountable('GET', { 'user-agent': SAFARI, 'sec-purpose': 'prefetch;prerender' }), false);
  });

  test('day keys use the merchant\'s time zone', () => {
    const lateEveningUtc = new Date('2026-03-14T19:00:00Z'); // 00:30 on the 15th in India
    assert.equal(dayKey(lateEveningUtc, 'Asia/Kolkata'), '2026-03-15');
    assert.equal(dayKey(lateEveningUtc, 'Europe/London'), '2026-03-14');
  });
});

describe('rendering', () => {
  const styleOf = (html) => /<style>([\s\S]*?)<\/style>/.exec(html)[1];
  const hashOf = (css) => `'sha256-${createHash('sha256').update(css, 'utf8').digest('base64')}'`;

  test('escapes merchant text everywhere and ships no script', () => {
    const evil = '<script>alert(1)</script>"><img src=x onerror=alert(2)>';
    const page = publicPageFrom(snapshot({ businessName: evil, about: evil, headline: evil, items: [{ name: evil, price: 1 }] }), { now: NOW });
    const { html } = renderPage(page, { now: NOW });
    assert.equal(html.includes('<script'), false);
    assert.equal(html.includes('<img'), false);
    assert.equal(html.includes('&lt;script&gt;'), true);
  });

  test('the CSP pins the exact inline stylesheet and allows nothing else', () => {
    for (const style of ['classic', 'bold', 'minimal']) {
      const { html, csp } = renderPage(publicPageFrom(snapshot({ style }), { now: NOW }), { now: NOW });
      assert.match(csp, /default-src 'none'/);
      assert.equal(csp.includes(hashOf(styleOf(html))), true, style);
      assert.equal(/unsafe-inline|script-src/.test(csp), false);
    }
  });

  test('a page shows live offers, prices and contact links', () => {
    const { html } = renderPage(publicPageFrom(snapshot(), { timeZone: 'Asia/Kolkata', now: NOW }), { now: NOW });
    assert.match(html, /Happy hours/);
    assert.equal(html.includes('Diwali'), false);
    assert.match(html, /Valid till 18 March/);
    assert.match(html, /₹180/);
    assert.match(html, /₹350\.50/);
    assert.match(html, /href="tel:9876543210"/);
    assert.match(html, /href="https:\/\/www\.google\.com\/maps\//);
    assert.equal(html.includes('wa.me'), false, 'no WhatsApp button');
    assert.match(html, /Small-batch coffee\.<br>Baked fresh daily\./);
  });

  test('an offer that ends after the page was published is hidden at render time', () => {
    const page = publicPageFrom(snapshot(), { now: NOW });
    const { html } = renderPage(page, { now: new Date(NOW.getTime() + 4 * DAY) });
    assert.equal(html.includes('Happy hours'), false);
  });

  test('campaign pages describe whether the offer is on', () => {
    const live = publicCampaignFrom(campaign(), profile);
    assert.equal(campaignState(live, NOW), 'live');
    assert.match(renderCampaign(live, { now: NOW, pageAvailable: true }).html, /Valid till 22 March[\s\S]*href="\/p\/roastcrumb"/);

    const ended = publicCampaignFrom(campaign({ endDate: new Date(NOW.getTime() - 1000) }), profile);
    assert.match(renderCampaign(ended, { now: NOW }).html, /This offer ended on 15 March/);

    const upcoming = publicCampaignFrom(campaign({ startDate: new Date(NOW.getTime() + 2 * DAY) }), profile);
    assert.match(renderCampaign(upcoming, { now: NOW }).html, /Starts 17 March/);
  });

  test('campaign pages only link to the storefront when it is published', () => {
    const { html } = renderCampaign(publicCampaignFrom(campaign(), profile), { now: NOW, pageAvailable: false });
    assert.equal(html.includes('/p/roastcrumb'), false);
    assert.match(html, /noindex/);
  });

  test('not-found pages give nothing away', () => {
    assert.equal(renderNotFound().html, renderNotFound().html);
    assert.match(renderNotFound().html, /isn’t available/);
  });

  test('helpers', () => {
    assert.equal(escapeHtml(`<a href="x">'&'</a>`), '&lt;a href=&quot;x&quot;&gt;&#39;&amp;&#39;&lt;/a&gt;');
    assert.equal(initials('Roast & Crumb Café'), 'RC');
    assert.equal(initials('  '), '•');
    assert.equal(telLink('+91 98765-43210'), 'tel:+919876543210');
    assert.equal(telLink('12'), null);
    assert.equal(mapsLink('12, 4th Cross\nIndiranagar', 'Bengaluru'),
      'https://www.google.com/maps/search/?api=1&query=12%2C%204th%20Cross%2C%20Indiranagar%2C%20Bengaluru');
    assert.equal(money(120000, 'INR'), '₹1,20,000');
    assert.equal(money(9.5, 'USD'), '$9.50');
  });
});
