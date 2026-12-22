// Realtime Database security-rules tests. Run with:  npm test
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

const profile = (overrides = {}) => ({
  name: 'Roast & Crumb Café', currency: 'INR', createdAt: now(), updatedAt: now(), ...overrides,
});

const item = (id, overrides = {}) => ({
  id, name: 'Cold coffee', price: 220, cost: 60, kind: 'product', createdAt: now(), ...overrides,
});

const campaign = (id, overrides = {}) => ({
  id, name: 'Diwali hoarding', channel: 'hoarding', investment: 18000, startDate: now(), endDate: now() + 14 * DAY,
  productIds: ['P1'], createdAt: now(), updatedAt: now(), ...overrides,
});

const sale = (id, overrides = {}) => ({
  id, campaignId: 'C1', productId: 'P1', productName: 'Cold coffee', unitPrice: 220, quantity: 3, unitCost: 60,
  date: now(), total: 660, createdAt: now(), ...overrides,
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
          items: { P1: item('P1') },
          campaigns: { C1: campaign('C1') },
          sales: { S1: sale('S1') },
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
    await assertSucceeds(ws('/campaigns').get());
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
    await assertFails(ws('/campaigns', UID, other).get());
    await assertFails(ws('', UID, other).get());
    await assertFails(ws('/profile', UID, other).set(profile({ name: 'Hijacked' })));
    await assertFails(ws('/sales/S9', UID, other).set(sale('S9')));
    await assertFails(ws('/campaigns/C1', UID, other).set(campaign('C1', { investment: 1 })));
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
    for (const path of ['publicPages/anything', 'anything/else']) {
      await assertFails(db.ref(path).get());
      await assertFails(db.ref(path).set({ uid: UID }));
    }
  });

  test('a business can\'t be overwritten wholesale, only deleted', async () => {
    await assertFails(ws().set({ profile: profile() }));
    await assertFails(ws('/hidden').set({ anything: true }));
    // Collections from the earlier version (customers, expenses) can't be written any more.
    await assertFails(ws('/customers/X').set({ id: 'X', name: 'Asha' }));
    await assertFails(ws('/expenses/E').set({ id: 'E', amount: 1 }));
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
  test('only the name is required', async () => {
    const uid = 'Mn4bV6cX8zL1kJ3hG5fD7sA9pO2i';
    const fresh = env.authenticatedContext(uid).database();
    await assertSucceeds(fresh.ref(`users/${uid}/profile`).set({ name: 'Sharma Tea Stall', createdAt: now(), updatedAt: now() }));
  });

  test('profiles must have the expected shape', async () => {
    const at = ws('/profile');
    await assertFails(at.set(profile({ name: '' })));
    await assertFails(at.set(profile({ name: 'x'.repeat(121) })));
    await assertFails(at.set(profile({ currency: 'rupees' })));
    await assertFails(at.set(profile({ createdAt: '2026-03-15' })));
    await assertFails(at.set(profile({ isAdmin: true })));
    await assertFails(at.set(profile({ whatsapp: '9876543210' })));   // not stored any more
    await assertFails(at.set(profile({ phone: '9876543210' })));      // not stored any more
    await assertSucceeds(at.set(profile({ name: 'Roast & Crumb', currency: 'USD' })));
  });
});

describe('products and services', () => {
  test('adding, editing and deleting the merchant\'s own products', async () => {
    await assertSucceeds(ws('/items/P2').set(item('P2', { name: 'Hair spa', kind: 'service', price: 1200 })));
    await assertSucceeds(ws('/items/P3').set(item('P3', { cost: null })));   // cost is optional
    await assertSucceeds(ws('/items/P1').set(item('P1', { price: 240 })));
    await assertSucceeds(ws('/items/P1').remove());
  });

  test('products must have the expected shape', async () => {
    await assertFails(ws('/items/P4').set(item('WRONG')));
    await assertFails(ws('/items/P4').set(item('P4', { name: '' })));
    await assertFails(ws('/items/P4').set(item('P4', { price: -1 })));
    await assertFails(ws('/items/P4').set(item('P4', { cost: -1 })));
    await assertFails(ws('/items/P4').set(item('P4', { kind: 'gadget' })));
    await assertFails(ws('/items/P4').set(item('P4', { isActive: true })));
    await assertFails(ws('/items/P4').set({ id: 'P4', name: 'No price', createdAt: now() }));
    await assertFails(ws('/items/bad id!').set(item('bad id!')));
  });
});

describe('campaigns', () => {
  test('creating, editing and deleting a campaign', async () => {
    await assertSucceeds(ws('/campaigns/C2').set(campaign('C2', { channel: 'socialMedia', endDate: null, productIds: null })));
    await assertSucceeds(ws('/campaigns/C1').set(campaign('C1', { investment: 20000, name: 'Diwali hoarding (extended)' })));
    await assertSucceeds(ws('/campaigns/C3').set(campaign('C3', { investment: 0 })));   // a free campaign
    await assertSucceeds(ws('/campaigns/C1').remove());
  });

  test('deleting a campaign together with its sales in one update', async () => {
    await assertSucceeds(ws('/sales').orderByChild('campaignId').equalTo('C1').get());
    await assertSucceeds(db.ref().update({
      [`users/${UID}/campaigns/C1`]: null,
      [`users/${UID}/sales/S1`]: null,
    }));
    assert.equal((await ws('/sales/S1').get()).exists(), false);
  });

  test('campaigns must have the expected shape', async () => {
    await assertFails(ws('/campaigns/C4').set(campaign('C4', { name: '' })));
    await assertFails(ws('/campaigns/C4').set(campaign('C4', { investment: -1 })));
    await assertFails(ws('/campaigns/C4').set(campaign('C4', { investment: '18000' })));
    await assertFails(ws('/campaigns/C4').set(campaign('C4', { channel: 'billboard' })));
    await assertFails(ws('/campaigns/C4').set(campaign('C4', { endDate: now() - 2 * DAY })));   // ends before it starts
    await assertFails(ws('/campaigns/C4').set(campaign('C4', { expectedSales: 500 })));      // no estimates
    await assertFails(ws('/campaigns/C4').set(campaign('C4', { productIds: Array.from({ length: 101 }, (_, i) => `P${i}`) })));
    await assertFails(ws('/campaigns/C4').set(campaign('C4', { productIds: ['bad id!'] })));
    const { investment, ...noInvestment } = campaign('C4');
    await assertFails(ws('/campaigns/C4').set(noInvestment));
  });
});

describe('sales', () => {
  test('recording, editing and deleting a sale', async () => {
    await assertSucceeds(ws('/sales/S2').set(sale('S2', { productId: null, unitCost: null })));
    await assertSucceeds(ws('/sales/S1').set(sale('S1', { quantity: 5, total: 1100 })));
    assert.equal((await ws('/sales/S1/quantity').get()).val(), 5);
    await assertSucceeds(ws('/sales/S1').remove());
  });

  test('sales must have the expected shape', async () => {
    await assertFails(ws('/sales/S3').set(sale('WRONG')));
    await assertFails(ws('/sales/S3').set(sale('S3', { campaignId: '' })));
    await assertFails(ws('/sales/S3').set(sale('S3', { campaignId: null })));
    await assertFails(ws('/sales/S3').set(sale('S3', { productName: '' })));
    await assertFails(ws('/sales/S3').set(sale('S3', { quantity: 0 })));
    await assertFails(ws('/sales/S3').set(sale('S3', { quantity: 1.5 })));
    await assertFails(ws('/sales/S3').set(sale('S3', { unitPrice: -1 })));
    await assertFails(ws('/sales/S3').set(sale('S3', { total: -5 })));
    await assertFails(ws('/sales/S3').set(sale('S3', { date: '2026-03-15' })));
    await assertFails(ws('/sales/S3').set(sale('S3', { customerId: 'CUST-1' })));   // no customer tracking
    await assertFails(ws('/sales/S3').set(sale('S3', { items: [{ name: 'Tea', quantity: 1 }] })));
  });

  test('per-campaign and date queries inside the business work', async () => {
    await assertSucceeds(ws('/sales').orderByChild('campaignId').equalTo('C1').get());
    await assertSucceeds(ws('/sales').orderByChild('date').startAt(now() - DAY).get());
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
