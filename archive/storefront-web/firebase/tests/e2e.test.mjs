// End-to-end: Realtime Database + Cloud Functions + Hosting emulators together.
// Run with:  npm run test:e2e
//
// Writes go in with the Admin SDK (the triggers fire the same way as for app writes), and pages
// are fetched through the Hosting emulator exactly as a phone scanning a QR code would.

import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { after, before, describe, test } from 'node:test';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getDatabase } from 'firebase-admin/database';

const HOSTING = 'http://127.0.0.1:5050';
const SAFARI = 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1';
const UID = 'E2eOwner7mQ2xYc9LpT4vB1nK8sD';
const ATTACKER = 'E2eAttacker3kW8pZq1VbN6yR5tJ';
const SLUG = 'e2eslug234';
const CODE = 'e2ecode567';
const DAY = 86400000;

let app;
let db;

const today = () => new Intl.DateTimeFormat('en-CA', {
  timeZone: 'Asia/Kolkata', year: 'numeric', month: '2-digit', day: '2-digit',
}).format(new Date());

async function waitFor(check, what, timeout = 20000) {
  const start = Date.now();
  while (Date.now() - start < timeout) {
    const result = await check();
    if (result) return result;
    await new Promise((resolve) => setTimeout(resolve, 250));
  }
  throw new Error(`Timed out waiting for ${what}`);
}

const pause = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
const value = async (path) => (await db.ref(path).get()).val();
const exists = (path) => async () => (await db.ref(path).get()).exists();
const missing = (path) => async () => !(await db.ref(path).get()).exists();
const visit = (path, userAgent = SAFARI, method = 'GET') => fetch(`${HOSTING}${path}`, {
  method, headers: userAgent ? { 'user-agent': userAgent } : {}, redirect: 'manual',
});

const profile = (overrides = {}) => ({
  name: 'Roast & Crumb Café', category: 'cafe', tagline: 'Freshly brewed', phone: '98765 43210',
  address: '12, 4th Cross, Indiranagar', city: 'Bengaluru', openingHours: '8 am – 10 pm',
  accentColor: '#B45309', currency: 'INR', timeZone: 'Asia/Kolkata', publicSlug: SLUG, templateId: 'cafe',
  createdAt: Date.now(), updatedAt: Date.now(), ...overrides,
});

const sitePage = (overrides = {}) => ({
  style: 'classic', headline: 'Welcome to Roast & Crumb', about: 'Small-batch coffee.', featuredProductIds: ['P1'],
  showPrices: true, showHours: true, showContact: true, showOffers: true, isPublished: true,
  publishedAt: Date.now(), updatedAt: Date.now(),
  snapshot: {
    style: 'classic', businessName: 'Roast & Crumb Café', tagline: 'Freshly brewed', category: 'Café',
    accentColor: '#B45309', headline: 'Welcome to Roast & Crumb', about: 'Small-batch coffee.',
    phone: '98765 43210', address: '12, 4th Cross', city: 'Bengaluru',
    openingHours: '8 am – 10 pm', currency: 'INR',
    items: [{ name: 'Cappuccino', price: 180 }, { name: '<b>Bold</b> brownie', price: 140 }],
    offers: [{ headline: 'Happy hours', offerText: '20% OFF', details: '3–6 pm', validUntil: Date.now() + 3 * DAY }],
  },
  ...overrides,
});

const campaign = (overrides = {}) => ({
  id: 'C1', title: 'MG Road hoarding', format: 'banner', style: 'boldOffer', palette: 'brand',
  headline: 'Weekend Special', subheadline: 'Freshly brewed, every day', offerText: '20% OFF',
  details: 'On all hot coffees', callToAction: 'Visit us today', showQRCode: true, showContact: true,
  startDate: Date.now() - DAY, endDate: Date.now() + 7 * DAY, placement: 'MG Road metro pillar 42', spend: 12000,
  publicCode: CODE, createdAt: Date.now(), updatedAt: Date.now(), ...overrides,
});

before(async () => {
  const host = process.env.FIREBASE_DATABASE_EMULATOR_HOST;
  assert.ok(host, 'Run through `npm run test:e2e` so the emulators are up');
  // The emulator applies firebase.json's rules to a placeholder namespace, while the functions'
  // Admin SDK defaults to `<project>` for demo projects. Load the rules (and their indexes)
  // there, and use the same namespace for test data.
  const rules = readFileSync(new URL('../database.rules.json', import.meta.url), 'utf8');
  const loaded = await fetch(`http://${host}/.settings/rules.json?ns=demo-localpulse`, {
    method: 'PUT', headers: { Authorization: 'Bearer owner' }, body: rules,
  });
  assert.equal(loaded.status, 200, await loaded.text());
  app = initializeApp({ projectId: 'demo-localpulse', databaseURL: 'https://demo-localpulse.firebaseio.com' });
  db = getDatabase(app);
  await db.ref().set(null);
});

after(async () => {
  if (app) await deleteApp(app);
});

describe('storefront page', () => {
  test('publishing creates a sanitised public copy', async () => {
    await db.ref(`users/${UID}`).set({
      profile: profile(),
      sales: { S1: { id: 'S1', total: 999, paymentMethod: 'cash', discount: 0, date: Date.now() } },
    });
    await db.ref(`users/${UID}/site/page`).set(sitePage());
    await waitFor(exists(`publicPages/${SLUG}`), 'the public page');

    const mirror = await value(`publicPages/${SLUG}`);
    assert.equal(mirror.businessName, 'Roast & Crumb Café');
    assert.equal(mirror.timeZone, 'Asia/Kolkata');
    assert.equal(typeof mirror.offers[0].validUntil, 'number');
    assert.equal(JSON.stringify(mirror).includes(UID), false, 'the owner\'s account ID is never public');
    assert.equal(JSON.stringify(mirror).includes('999'), false, 'sales are never public');
    assert.equal(await value(`slugOwners/${SLUG}/uid`), UID);
  });

  test('a visit renders the page and counts one view', async () => {
    const response = await visit(`/p/${SLUG}`);
    assert.equal(response.status, 200);
    assert.match(response.headers.get('content-security-policy'), /default-src 'none'/);
    assert.equal(response.headers.get('cache-control'), 'no-store');
    const html = await response.text();
    assert.match(html, /Roast &amp; Crumb Café/);
    assert.match(html, /₹180/);
    assert.match(html, /&lt;b&gt;Bold&lt;\/b&gt; brownie/);
    assert.match(html, /Happy hours/);
    assert.equal(html.includes('<script'), false);

    const stats = await waitFor(async () => {
      const current = await value(`users/${UID}/stats/site`);
      return current?.views === 1 ? current : null;
    }, 'one page view');
    assert.deepEqual(stats.viewsByDay, { [today()]: 1 });
  });

  test('link previews and HEAD requests don\'t count', async () => {
    assert.equal((await visit(`/p/${SLUG}`, 'WhatsApp/2.24.1 i')).status, 200);
    assert.equal((await visit(`/p/${SLUG}`, 'facebookexternalhit/1.1')).status, 200);
    assert.equal((await visit(`/p/${SLUG}`, SAFARI, 'HEAD')).status, 200);
    assert.equal(await value(`users/${UID}/stats/site/views`), 1);
  });

  test('unknown or malformed links get the same not-found page', async () => {
    const unknown = await visit('/p/zzzzzzzzzz');
    const malformed = await visit('/p/../../users');
    assert.equal(unknown.status, 404);
    assert.equal(malformed.status, 404);
    assert.match(await unknown.text(), /isn’t available/);
  });

  test('another business can\'t take over a published slug', async () => {
    await db.ref(`users/${ATTACKER}`).set({
      profile: profile({ name: 'Impostor', publicSlug: SLUG }),
      site: { page: sitePage({ snapshot: { ...sitePage().snapshot, businessName: 'Impostor' } }) },
    });
    await pause(3000);
    assert.equal(await value(`publicPages/${SLUG}/businessName`), 'Roast & Crumb Café');
    assert.equal(await value(`slugOwners/${SLUG}/uid`), UID);
  });
});

describe('QR codes on posters and hoardings', () => {
  test('saving a campaign publishes its landing page without private fields', async () => {
    await db.ref(`users/${UID}/campaigns/C1`).set(campaign());
    await waitFor(exists(`publicCampaigns/${CODE}`), 'the public campaign');
    const mirror = await value(`publicCampaigns/${CODE}`);
    assert.equal(mirror.headline, 'Weekend Special');
    for (const field of ['spend', 'placement', 'scanCount', 'title', 'id']) assert.equal(field in mirror, false, field);
    assert.equal(await value(`campaignOwners/${CODE}/campaignId`), 'C1');
  });

  test('a scan shows the offer, links to the page and counts once', async () => {
    const publishedAt = await value(`publicCampaigns/${CODE}/updatedAt`);
    const response = await visit(`/c/${CODE}`);
    assert.equal(response.status, 200);
    const html = await response.text();
    assert.match(html, /Weekend Special/);
    assert.match(html, /20% OFF/);
    assert.match(html, new RegExp(`href="/p/${SLUG}"`));
    assert.match(html, /noindex/);

    const stats = await waitFor(async () => {
      const current = await value(`users/${UID}/campaignStats/C1`);
      return current?.scanCount === 1 ? current : null;
    }, 'one scan');
    assert.deepEqual(stats.scansByDay, { [today()]: 1 });

    // Counting a scan touches only campaignStats, so nothing is republished.
    await pause(1500);
    assert.equal(await value(`publicCampaigns/${CODE}/updatedAt`), publishedAt);
  });

  test('renaming the business refreshes its public campaign', async () => {
    await db.ref(`users/${UID}/profile`).update({ name: 'Roast & Crumb', updatedAt: Date.now() });
    await waitFor(async () => (await value(`publicCampaigns/${CODE}/businessName`)) === 'Roast & Crumb',
      'the new name on the campaign');
  });

  test('hiding contact details on the design removes them from the scan page', async () => {
    await db.ref(`users/${UID}/campaigns/C1`).update({ showContact: false, updatedAt: Date.now() });
    await waitFor(async () => !(await value(`publicCampaigns/${CODE}/phone`)), 'contact removed');
    const html = await (await visit(`/c/${CODE}`, 'curl/8')).text();
    assert.equal(html.includes('tel:'), false);
    assert.equal(html.includes('wa.me'), false);
  });

  test('another business can\'t reuse a printed QR code', async () => {
    await db.ref(`users/${ATTACKER}/campaigns/X1`).set(campaign({ id: 'X1', headline: 'Fake offer' }));
    await pause(3000);
    assert.equal(await value(`publicCampaigns/${CODE}/headline`), 'Weekend Special');
    assert.equal(await value(`campaignOwners/${CODE}/uid`), UID);
  });
});

describe('unpublishing and deleting', () => {
  test('unpublishing removes the page, and campaigns stop linking to it', async () => {
    await db.ref(`users/${UID}/site/page`).update({ isPublished: false, updatedAt: Date.now() });
    await waitFor(missing(`publicPages/${SLUG}`), 'the page to be removed');
    assert.equal((await visit(`/p/${SLUG}`)).status, 404);
    const html = await (await visit(`/c/${CODE}`, 'curl/8')).text();
    assert.equal(html.includes(`/p/${SLUG}`), false);
  });

  test('deleting a campaign kills its QR link', async () => {
    await db.ref().update({ [`users/${UID}/campaigns/C1`]: null, [`users/${UID}/campaignStats/C1`]: null });
    await waitFor(missing(`publicCampaigns/${CODE}`), 'the campaign to be removed');
    await waitFor(missing(`campaignOwners/${CODE}`), 'the code to be released');
    assert.equal((await visit(`/c/${CODE}`)).status, 404);
  });

  test('a scan racing a deletion doesn\'t recreate the campaign\'s stats', async () => {
    await db.ref(`campaignOwners/${CODE}`).set({ uid: UID, campaignId: 'C1' });
    await db.ref(`publicCampaigns/${CODE}`).set({ headline: 'Weekend Special', businessName: 'Roast & Crumb' });
    assert.equal((await visit(`/c/${CODE}`)).status, 200);
    await pause(500);
    assert.equal(await value(`users/${UID}/campaignStats/C1`), null);
    await db.ref().update({ [`campaignOwners/${CODE}`]: null, [`publicCampaigns/${CODE}`]: null });
  });

  test('deleting the business removes every public trace', async () => {
    await db.ref(`users/${UID}/campaigns/C2`).set(campaign({ id: 'C2', publicCode: 'e2ecode765' }));
    await db.ref(`users/${UID}/site/page`).set(sitePage());
    await waitFor(exists('publicCampaigns/e2ecode765'), 'the second campaign');
    await waitFor(exists(`publicPages/${SLUG}`), 'the page to be republished');

    await db.ref(`users/${UID}`).remove();
    await waitFor(missing(`publicPages/${SLUG}`), 'the page to go');
    await waitFor(missing(`slugOwners/${SLUG}`), 'the slug to be released');
    await waitFor(missing('publicCampaigns/e2ecode765'), 'the campaign to go');
    await waitFor(missing('campaignOwners/e2ecode765'), 'the code to be released');
    assert.equal(await value(`users/${UID}`), null, 'nothing recreated under the deleted business');
  });

  test('only GET and HEAD are served', async () => {
    const response = await fetch(`${HOSTING}/p/${SLUG}`, { method: 'POST', body: 'x' });
    assert.notEqual(response.status, 200);
  });
});
