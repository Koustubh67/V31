// Realtime Database security-rules tests. Run with:  npm run test:rules
// The app signs merchants in anonymously; each business lives under users/{uid}. Values mirror
// exactly what the Swift app writes (dates as milliseconds; see DatabaseCoding.swift).

import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';

// Anonymous Firebase user IDs look like this (28 letters and digits).
const UID = 'Ownr7mQ2xYc9LpT4vB1nK8sD3fGh';
const OTHER_UID = 'Othr3kW8pZq1VbN6yR5tJ2mC9xLs';
const DAY = 86400000;
const now = () => Date.now();
const increment = (by) => ({ '.sv': { increment: by } });

const profile = (overrides = {}) => ({
  name: 'Roast & Crumb Café', category: 'cafe', tagline: 'Freshly brewed', phone: '98765 43210',
  address: '12, 4th Cross', city: 'Bengaluru', openingHours: '8 am – 10 pm',
  accentColor: '#B45309', currency: 'INR', templateId: 'cafe', createdAt: now(), updatedAt: now(), ...overrides,
});

const product = (id, overrides = {}) => ({
  id, name: 'Cappuccino', category: 'Coffee', price: 180, cost: 45, kind: 'product', isActive: true,
  sortOrder: 0, createdAt: now(), ...overrides,
});

const sale = (id, overrides = {}) => ({
  id, date: now(), items: [{ productId: 'P1', name: 'Cappuccino', quantity: 2, unitPrice: 180, unitCost: 45 }],
  discount: 0, total: 360, paymentMethod: 'upi', customerId: 'CUST-1', ...overrides,
});

const customer = (id, overrides = {}) => ({
  id, name: 'Asha', phone: '9000000000', note: '', createdAt: now(), visitCount: 0, totalSpend: 0, ...overrides,
});

const campaign = (id, overrides = {}) => ({
  id, title: 'MG Road hoarding', format: 'banner', style: 'boldOffer', palette: 'brand', headline: 'Weekend Special',
  subheadline: 'Freshly brewed', offerText: '20% OFF', details: '', callToAction: 'Visit us today',
  featuredProductIds: ['P1'], showContact: true, startDate: now(), endDate: now() + 7 * DAY,
  placement: 'MG Road', spend: 12000, createdAt: now(), updatedAt: now(), ...overrides,
});

const session = (overrides = {}) => ({
  signedInAt: now() - DAY, lastOpenedAt: now(), appVersion: '1.0.0 (1)', osVersion: 'iOS 18.5', device: 'iPhone',
  ...overrides,
});

let env;
let db;      // the signed-in owner of UID's business
let other;   // a different signed-in (anonymous) user
let anon;    // not signed in
const ws = (path = '', uid = UID, as = db) => as.ref(`users/${uid}${path}`);

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-localpulse',
    database: { rules: readFileSync(new URL('../database.rules.json', import.meta.url), 'utf8') },
  });
});

after(async () => {
  await env?.cleanup();
});

beforeEach(async () => {
  await env.clearDatabase();
  await env.withSecurityRulesDisabled(async (context) => {
    await context.database().ref().set({
      users: {
        [UID]: {
          profile: profile(),
          products: { P1: product('P1') },
          sales: { S1: sale('S1') },
          customers: { 'CUST-1': customer('CUST-1') },
          campaigns: { C1: campaign('C1') },
        },
        [OTHER_UID]: { profile: profile({ name: 'Other' }) },
      },
    });
  });
  db = env.authenticatedContext(UID).database();
  other = env.authenticatedContext(OTHER_UID).database();
  anon = env.unauthenticatedContext().database();
});

describe('no way to see someone else\'s business', () => {
  test('the signed-in owner can read their own business', async () => {
    await assertSucceeds(ws('/profile').get());
    await assertSucceeds(ws('/sales').get());
    await assertSucceeds(ws().get());
  });

  test('a new user with no business yet gets an empty result, not an error', async () => {
    const fresh = env.authenticatedContext('Nw9pQ2rS4tU6vW8xY1zA3bC5dE7f').database();
    const snapshot = await assertSucceeds(fresh.ref('users/Nw9pQ2rS4tU6vW8xY1zA3bC5dE7f/profile').get());
    assert.equal(snapshot.exists(), false);
  });

  test('another signed-in user can\'t read, change or delete it', async () => {
    await assertFails(ws('/profile', UID, other).get());
    await assertFails(ws('/sales', UID, other).get());
    await assertFails(ws('', UID, other).get());
    await assertFails(ws('/profile', UID, other).set(profile({ name: 'Hijacked' })));
    await assertFails(ws('/sales/S9', UID, other).set(sale('S9')));
    await assertFails(ws('/session', UID, other).set(session()));
    await assertFails(ws('', UID, other).remove());
  });

  test('signed-out clients can\'t read or write anything', async () => {
    await assertFails(ws('/profile', UID, anon).get());
    await assertFails(ws('/profile', UID, anon).set(profile()));
    await assertFails(ws('', UID, anon).remove());
    await assertFails(anon.ref('users').get());
  });

  test('the list of businesses can\'t be read or queried', async () => {
    await assertFails(db.ref('users').get());
    await assertFails(db.ref('users').orderByChild('profile/name').equalTo('Roast & Crumb Café').get());
    await assertFails(db.ref().get());
  });

  test('nothing outside users/{uid} can be read or written', async () => {
    for (const path of ['publicPages/anything', 'slugOwners/anything', 'anything/else']) {
      await assertFails(db.ref(path).get());
      await assertFails(db.ref(path).set({ uid: UID }));
    }
  });

  test('a business can\'t be overwritten wholesale, only deleted', async () => {
    await assertFails(ws().set({ profile: profile() }));
    await assertFails(ws('/hidden').set({ anything: true }));
  });
});

describe('session details', () => {
  test('the app saves and updates this iPhone\'s session', async () => {
    await assertSucceeds(ws('/session').set(session()));
    await assertSucceeds(ws('/session').set(session({ lastOpenedAt: now() + 1000 })));
    assert.equal((await ws('/session/device').get()).val(), 'iPhone');
  });

  test('sessions must have the expected shape', async () => {
    await assertFails(ws('/session').set(session({ lastOpenedAt: 'yesterday' })));
    await assertFails(ws('/session').set(session({ ipAddress: '1.2.3.4' })));
    await assertFails(ws('/session').set(session({ device: 'x'.repeat(61) })));
    await assertFails(ws('/session').set({ device: 'iPhone' }));
  });
});

describe('business profile', () => {
  test('creating a business with its starter catalogue in one multi-path update', async () => {
    const uid = 'Nw9pQ2rS4tU6vW8xY1zA3bC5dE7f';
    const fresh = env.authenticatedContext(uid).database();
    await assertSucceeds(fresh.ref().update({
      [`users/${uid}/profile`]: profile(),
      [`users/${uid}/products/P1`]: product('P1'),
      [`users/${uid}/products/P2`]: product('P2', { kind: 'service', durationMinutes: 45 }),
    }));
  });

  test('only the name is required; contact details can be left out', async () => {
    const uid = 'Mn4bV6cX8zL1kJ3hG5fD7sA9pO2i';
    const fresh = env.authenticatedContext(uid).database();
    await assertSucceeds(fresh.ref(`users/${uid}/profile`).set({
      name: 'Sharma Tea Stall', createdAt: now(), updatedAt: now(),
    }));
  });

  test('profiles must have the expected shape', async () => {
    const uid = 'Dd5eF7gH9jK2lM4nP6qR8sT1uV3w';
    const at = env.authenticatedContext(uid).database().ref(`users/${uid}/profile`);
    await assertFails(at.set(profile({ name: '' })));
    await assertFails(at.set(profile({ name: 'x'.repeat(121) })));
    await assertFails(at.set(profile({ publicSlug: 'roastcrumb' }))); // no public page any more
    await assertFails(at.set(profile({ accentColor: 'red' })));
    await assertFails(at.set(profile({ createdAt: '2026-03-15' })));
    await assertFails(at.set(profile({ isAdmin: true })));
    await assertFails(at.set(profile({ whatsapp: '9876543210' }))); // WhatsApp numbers aren't stored any more
    await assertSucceeds(at.set(profile()));
  });

  test('editing the profile', async () => {
    await assertSucceeds(ws('/profile').set(profile({ name: 'Roast & Crumb', phone: '', updatedAt: now() })));
    await assertFails(ws('/profile').set(profile({ name: '' })));
  });

  test('empty text is stored as-is (the app relies on it decoding back)', async () => {
    await assertSucceeds(ws('/profile').set(profile({ tagline: '' })));
    const value = (await ws('/profile/tagline').get()).val();
    assert.ok(value === '' || value === null);
  });
});

describe('sales, expenses and customers', () => {
  test('recording a sale bumps the customer\'s counters atomically', async () => {
    await assertSucceeds(db.ref().update({
      [`users/${UID}/sales/S2`]: sale('S2', { total: 180, campaignId: 'C1', note: 'Came from hoarding' }),
      [`users/${UID}/customers/CUST-1/visitCount`]: increment(1),
      [`users/${UID}/customers/CUST-1/totalSpend`]: increment(180),
      [`users/${UID}/customers/CUST-1/lastVisitAt`]: now(),
    }));
    assert.equal((await ws('/customers/CUST-1/visitCount').get()).val(), 1);
  });

  test('a sale for a deleted customer can\'t leave a half-empty customer behind', async () => {
    await assertFails(db.ref().update({
      [`users/${UID}/sales/S3`]: sale('S3', { customerId: 'GONE' }),
      [`users/${UID}/customers/GONE/visitCount`]: increment(1),
    }));
  });

  test('deleting a sale reverses the counters', async () => {
    await assertSucceeds(db.ref().update({
      [`users/${UID}/sales/S1`]: null,
      [`users/${UID}/customers/CUST-1/visitCount`]: increment(-1),
      [`users/${UID}/customers/CUST-1/totalSpend`]: increment(-360),
    }));
  });

  test('sales are immutable, but an identical retry is fine', async () => {
    const stored = (await ws('/sales/S1').get()).val();
    await assertSucceeds(ws('/sales/S1').set(stored));
    await assertFails(ws('/sales/S1').set({ ...stored, total: 1 }));
    await assertFails(ws('/sales/S1/total').set(1));
  });

  test('sales must have the expected shape', async () => {
    await assertFails(ws('/sales/S3').set(sale('WRONG')));
    await assertFails(ws('/sales/S3').set(sale('S3', { paymentMethod: 'bitcoin' })));
    await assertFails(ws('/sales/S3').set(sale('S3', { total: -5 })));
    await assertFails(ws('/sales/S3').set(sale('S3', { date: '2026-03-15' })));
    await assertFails(ws('/sales/S3').set(sale('S3', { extra: 'field' })));
    await assertFails(ws('/sales/S3').set(sale('S3', { items: [{ name: 'x', quantity: 1, unitPrice: 1, secret: 1 }] })));
    await assertSucceeds(ws('/sales/S3').set(sale('S3', { customerId: null })));
  });

  test('date-range and per-customer queries inside the business work', async () => {
    const start = now() - DAY;
    await assertSucceeds(ws('/sales').orderByChild('date').startAt(start).endBefore(now() + DAY).get());
    await assertSucceeds(ws('/sales').orderByChild('customerId').equalTo('CUST-1').get());
    await assertSucceeds(ws('/expenses').orderByChild('date').startAt(start).get());
  });

  test('expenses', async () => {
    const expense = { id: 'E1', date: now(), amount: 2500, category: 'rent', note: 'March' };
    await assertSucceeds(ws('/expenses/E1').set(expense));
    await assertSucceeds(ws('/expenses/E1').set({ ...expense, amount: 2600 }));
    await assertFails(ws('/expenses/E2').set({ ...expense, id: 'E2', category: 'yacht' }));
    await assertSucceeds(ws('/expenses/E1').remove());
  });

  test('editing a customer\'s details keeps their counters and join date', async () => {
    await assertSucceeds(ws('/customers/CUST-1').update({ name: 'Asha K', phone: '9000000001', note: 'Oat milk', birthday: now() }));
    await assertSucceeds(ws('/customers/CUST-1').update({ name: 'Asha K', phone: '', note: '', birthday: null }));
    await assertFails(ws('/customers/CUST-1/createdAt').set(0));
    await assertFails(ws('/customers/CUST-1').update({ name: '' }));
  });
});

describe('campaigns (posters, posts and hoardings)', () => {
  test('creating and editing a campaign', async () => {
    await assertSucceeds(ws('/campaigns/C2').set(campaign('C2')));
    await assertSucceeds(ws('/campaigns/C1').set(campaign('C1', { headline: 'Bigger offer', spend: 15000 })));
  });

  test('deleting a campaign', async () => {
    await assertSucceeds(ws('/campaigns/C1').remove());
  });

  test('campaigns must have the expected shape', async () => {
    await assertFails(ws('/campaigns/C3').set(campaign('C3', { publicCode: 'qrcode1234' }))); // no QR codes any more
    await assertFails(ws('/campaigns/C3').set(campaign('C3', { format: 'billboard' })));
    await assertFails(ws('/campaigns/C3').set(campaign('C3', { spend: -1 })));
    await assertFails(ws('/campaigns/C3').set(campaign('C3', { featuredProductIds: Array.from({ length: 41 }, (_, i) => `P${i}`) })));
  });
});

describe('deleting a business', () => {
  test('the app removes the whole business in one call', async () => {
    await assertSucceeds(ws().remove());
    assert.equal((await ws('/profile').get()).exists(), false);
  });

  test('but can\'t delete someone else\'s, or everyone\'s', async () => {
    await assertFails(ws('', OTHER_UID).remove());
    await assertFails(db.ref('users').remove());
    assert.equal((await ws('/profile', OTHER_UID, other).get()).exists(), true);
  });
});
