// Realtime Database security-rules tests. Run with:  npm test
// The app signs merchants in anonymously; each business lives under users/{uid}. Values mirror
// exactly what the Swift app writes (dates as milliseconds; see DatabaseCoding.swift, Design.swift).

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
  name: 'Shree Krishna Sweets', phone: '98220 12345', address: 'FC Road, Pune', handle: '@shreekrishna',
  brandColor: '#C2410C', country: 'IN', region: 'MH', language: 'mr', createdAt: now(), updatedAt: now(),
  ...overrides,
});

const textLayer = (overrides = {}) => ({
  id: 'L1-0A1B2C3D', kind: 'text', x: 500, y: 180, width: 860, height: 160, rotation: 0, opacity: 1,
  text: 'दिवाळी\nधमाका सेल', font: 'KohinoorDevanagari-Semibold', fontSize: 120, color: '#FFFFFF', align: 'center',
  letterSpacing: 2, lineSpacing: 4, highlight: '#00000080', shadow: true, ...overrides,
});

const shapeLayer = (overrides = {}) => ({
  id: 'L2-0A1B2C3D', kind: 'shape', x: 500, y: 620, width: 400, height: 400, rotation: -12.5, opacity: 0.9,
  shape: 'burst', fill: '#FACC15', stroke: '#111827', strokeWidth: 6, cornerRadius: 0, locked: true, ...overrides,
});

const photoLayer = (overrides = {}) => ({
  id: 'L3-0A1B2C3D', kind: 'image', x: 500, y: 500, width: 600, height: 600, rotation: 0, opacity: 1,
  shape: 'arch', imageId: '6F1C2B8E-9A0D-4E1F-8B2C-3D4E5F6A7B8C', stroke: '#FFFFFF', strokeWidth: 8, ...overrides,
});

const stickerLayer = (overrides = {}) => ({
  id: 'L4-0A1B2C3D', kind: 'sticker', x: 120, y: 120, width: 120, height: 120, rotation: 15, opacity: 1,
  emoji: '🪔', ...overrides,
});

const design = (id, overrides = {}) => ({
  id, name: 'Diwali offer', format: 'square',
  background: { kind: 'gradient', color: '#7C2D12', color2: '#F59E0B', angle: 160 },
  layers: [shapeLayer(), photoLayer(), textLayer(), stickerLayer()],
  templateId: 'festival.diwali.offer', language: 'mr', createdAt: now(), updatedAt: now(),
  ...overrides,
});

// The company page's links, as the console holds them.
const portal = () => ({
  enabled: true, allowExternalHost: false,
  urls: { default: 'https://rib-erta-web-dev.site/portal', IN: 'https://rib-erta-web-dev.site/in', US: 'https://rib-erta-web-dev.site/us', GB: 'https://rib-erta-web-dev.site/uk' },
});

const session = (overrides = {}) => ({
  signedInAt: now() - DAY, lastOpenedAt: now(), appVersion: '2.0.0 (1)', osVersion: 'iOS 18.5', device: 'iPhone',
  ...overrides,
});

let env;
let db;      // the signed-in owner of UID's business
let other;   // a different signed-in (anonymous) user
let anon;    // not signed in
const ws = (path = '', uid = UID, as = db) => as.ref(`users/${uid}${path}`);

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-riberta',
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
      portal: portal(),
      users: {
        [UID]: { profile: profile(), designs: { D1: design('D1') } },
        [OTHER_UID]: { profile: profile({ name: 'Other' }), designs: { D9: design('D9') } },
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
    await assertSucceeds(ws('/designs').get());
    await assertSucceeds(ws().get());
  });

  test('a new user with no business yet gets an empty result, not an error', async () => {
    const fresh = env.authenticatedContext('Nw9pQ2rS4tU6vW8xY1zA3bC5dE7f').database();
    const snapshot = await assertSucceeds(fresh.ref('users/Nw9pQ2rS4tU6vW8xY1zA3bC5dE7f/profile').get());
    assert.equal(snapshot.exists(), false);
  });

  test('another signed-in user can\'t read, change or delete it', async () => {
    await assertFails(ws('/profile', UID, other).get());
    await assertFails(ws('/designs', UID, other).get());
    await assertFails(ws('/designs/D1', UID, other).get());
    await assertFails(ws('', UID, other).get());
    await assertFails(ws('/profile', UID, other).set(profile({ name: 'Hijacked' })));
    await assertFails(ws('/designs/D1', UID, other).set(design('D1', { name: 'Hijacked' })));
    await assertFails(ws('/designs/D1', UID, other).remove());
    await assertFails(ws('/session', UID, other).set(session()));
    await assertFails(ws('', UID, other).remove());
  });

  test('signed-out clients can\'t read or write anything', async () => {
    await assertFails(ws('/profile', UID, anon).get());
    await assertFails(ws('/designs', UID, anon).get());
    await assertFails(ws('/profile', UID, anon).set(profile()));
    await assertFails(ws('/designs/D2', UID, anon).set(design('D2')));
    await assertFails(ws('', UID, anon).remove());
    await assertFails(anon.ref('users').get());
  });

  test('the list of businesses can\'t be read or queried', async () => {
    await assertFails(db.ref('users').get());
    await assertFails(db.ref('users').orderByChild('profile/name').equalTo('Shree Krishna Sweets').get());
    await assertFails(db.ref().get());
  });

  test('nothing outside users/{uid} can be read or written', async () => {
    for (const path of ['publicPages/anything', 'templates/x', 'anything/else']) {
      await assertFails(db.ref(path).get());
      await assertFails(db.ref(path).set({ uid: UID }));
    }
  });

  test('a business can\'t be overwritten wholesale, only deleted', async () => {
    await assertFails(ws().set({ profile: profile() }));
    await assertFails(ws('/hidden').set({ anything: true }));
    await assertFails(ws('/designs').set({ D5: design('D5') }));   // one design at a time
  });

  test('collections from the earlier campaign tracker can\'t be written any more', async () => {
    await assertFails(ws('/items/P1').set({ id: 'P1', name: 'Cold coffee', price: 220, createdAt: now() }));
    await assertFails(ws('/campaigns/C1').set({ id: 'C1', name: 'Diwali', channel: 'poster', investment: 1, startDate: now(), createdAt: now(), updatedAt: now() }));
    await assertFails(ws('/sales/S1').set({ id: 'S1', campaignId: 'C1', productName: 'Tea', unitPrice: 1, quantity: 1, date: now(), total: 1, createdAt: now() }));
  });
});

describe('company page links', () => {
  test('anyone can read them, signed in or not (the app reads them before setup)', async () => {
    for (const client of [anon, db, other]) {
      const snapshot = await assertSucceeds(client.ref('portal').get());
      assert.deepEqual(snapshot.val(), portal());
      await assertSucceeds(client.ref('portal/urls/IN').get());
    }
  });

  test('no app user can change, add to or delete them', async () => {
    for (const client of [anon, db, other]) {
      await assertFails(client.ref('portal').set({ enabled: true, urls: { default: 'https://evil.example' } }));
      await assertFails(client.ref('portal/urls/IN').set('https://evil.example'));
      await assertFails(client.ref('portal/urls/FR').set('https://evil.example'));
      await assertFails(client.ref('portal/enabled').set(false));
      await assertFails(client.ref('portal').remove());
    }
  });

  test('reading them opens nothing else', async () => {
    await assertFails(anon.ref().get());
    await assertFails(anon.ref('users').get());
    await assertFails(anon.ref(`users/${UID}`).get());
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

describe('business profile and brand kit', () => {
  test('a new business needs only a name (the app fills in colour, country and language)', async () => {
    const uid = 'Mn4bV6cX8zL1kJ3hG5fD7sA9pO2i';
    const fresh = env.authenticatedContext(uid).database();
    await assertSucceeds(fresh.ref(`users/${uid}/profile`).set({
      name: 'Sharma Tea Stall', brandColor: '#E11D48', country: 'IN', language: 'hi', createdAt: now(), updatedAt: now(),
    }));
  });

  test('every country, region and language the app offers is accepted', async () => {
    await assertSucceeds(ws('/profile').set(profile({ country: 'ZZ', region: null, language: 'en' })));
    await assertSucceeds(ws('/profile').set(profile({ country: 'NP', region: null, language: 'ne' })));
    await assertSucceeds(ws('/profile').set(profile({ country: 'AE', region: null, language: 'ar' })));
    await assertSucceeds(ws('/profile').set(profile({ country: 'IN', region: 'TN', language: 'ta' })));
  });

  test('brand kit details are optional and can be removed', async () => {
    await assertSucceeds(ws('/profile').set(profile({ phone: null, address: null, handle: null, region: null })));
    await assertSucceeds(ws('/profile').set(profile({ name: 'श्री कृष्ण स्वीट्स', address: 'फर्ग्युसन रोड, पुणे' })));
  });

  test('profiles must have the expected shape', async () => {
    const at = ws('/profile');
    await assertFails(at.set(profile({ name: '' })));
    await assertFails(at.set(profile({ name: 'x'.repeat(121) })));
    await assertFails(at.set(profile({ phone: '' })));
    await assertFails(at.set(profile({ phone: '9'.repeat(31) })));
    await assertFails(at.set(profile({ address: 'x'.repeat(201) })));
    await assertFails(at.set(profile({ handle: 'x'.repeat(61) })));
    await assertFails(at.set(profile({ brandColor: 'red' })));
    await assertFails(at.set(profile({ brandColor: '#C2410C80' })));   // the brand colour is opaque
    await assertFails(at.set(profile({ country: 'India' })));
    await assertFails(at.set(profile({ region: 'Maharashtra!' })));
    await assertFails(at.set(profile({ language: 'Marathi' })));
    await assertFails(at.set(profile({ createdAt: '2026-03-15' })));
    await assertFails(at.set(profile({ isAdmin: true })));
    await assertFails(at.set(profile({ currency: 'INR' })));            // from the campaign tracker
    await assertFails(at.set(profile({ logo: 'data:image/png;base64,AAAA' })));   // photos stay on the iPhone
    const { brandColor, ...noColor } = profile();
    await assertFails(at.set(noColor));
    const { language, ...noLanguage } = profile();
    await assertFails(at.set(noLanguage));
  });
});

describe('designs', () => {
  test('creating, editing, renaming and deleting a design', async () => {
    await assertSucceeds(ws('/designs/D2').set(design('D2', { format: 'story' })));
    await assertSucceeds(ws('/designs/D1').set(design('D1', { name: 'Diwali offer (final)', updatedAt: now() + 1000 })));
    assert.equal((await ws('/designs/D1/name').get()).val(), 'Diwali offer (final)');
    await assertSucceeds(ws('/designs/D1').remove());
    assert.equal((await ws('/designs/D1').get()).exists(), false);
  });

  test('every size is accepted', async () => {
    for (const format of ['square', 'portrait', 'story', 'poster', 'banner']) {
      await assertSucceeds(ws(`/designs/F-${format}`).set(design(`F-${format}`, { format })));
    }
  });

  test('a blank design: a plain background and no layers, template or language', async () => {
    await assertSucceeds(ws('/designs/D3').set(design('D3', {
      background: { kind: 'solid', color: '#FFFFFF' }, layers: null, templateId: null, language: null,
    })));
  });

  test('a photo background, darkened', async () => {
    await assertSucceeds(ws('/designs/D4').set(design('D4', {
      background: { kind: 'image', color: '#000000', imageId: 'bg-6F1C2B8E', dim: 0.35 },
    })));
  });

  test('every kind of layer, shape and alignment is accepted', async () => {
    const shapes = ['rectangle', 'ellipse', 'triangle', 'diamond', 'star', 'burst', 'ribbon', 'heart', 'arch', 'line'];
    const layers = shapes.map((shape, i) => shapeLayer({ id: `S${i}`, shape }));
    for (const align of ['leading', 'center', 'trailing']) layers.push(textLayer({ id: `T-${align}`, align }));
    layers.push(photoLayer({ imageId: null }));   // an empty photo frame
    layers.push(stickerLayer({ emoji: '👨‍👩‍👧‍👦' }));   // a long emoji sequence (11 UTF-16 units)
    layers.push(textLayer({ id: 'T-empty', text: '' }));   // a text box being typed into
    await assertSucceeds(ws('/designs/D5').set(design('D5', { layers })));
  });

  test('designs can hold 99 layers but no more than 100', async () => {
    const many = (count) => Array.from({ length: count }, (_, i) => stickerLayer({ id: `L${i}` }));
    await assertSucceeds(ws('/designs/D6').set(design('D6', { layers: many(99) })));
    await assertFails(ws('/designs/D6').set(design('D6', { layers: many(101) })));
  });

  test('long text in any script, up to 1000 characters', async () => {
    await assertSucceeds(ws('/designs/D7').set(design('D7', { layers: [textLayer({ text: 'அ'.repeat(1000) })] })));
    await assertFails(ws('/designs/D7').set(design('D7', { layers: [textLayer({ text: 'அ'.repeat(1001) })] })));
  });

  test('designs must have the expected shape', async () => {
    const at = ws('/designs/D8');
    await assertFails(at.set(design('WRONG')));
    await assertFails(ws('/designs/bad id!').set(design('bad id!')));
    await assertFails(at.set(design('D8', { name: '' })));
    await assertFails(at.set(design('D8', { name: 'x'.repeat(121) })));
    await assertFails(at.set(design('D8', { format: 'billboard' })));
    await assertFails(at.set(design('D8', { background: null })));
    await assertFails(at.set(design('D8', { templateId: 'has spaces' })));
    await assertFails(at.set(design('D8', { language: 'Marathi' })));
    await assertFails(at.set(design('D8', { createdAt: 'today' })));
    await assertFails(at.set(design('D8', { ownerEmail: 'someone@rib-erta-web-dev.site' })));
    await assertFails(at.set(design('D8', { thumbnail: 'data:image/png;base64,AAAA' })));   // photos stay on the iPhone
    const { format, ...noFormat } = design('D8');
    await assertFails(at.set(noFormat));
  });

  test('backgrounds must have the expected shape', async () => {
    const at = ws('/designs/D8');
    const bg = (overrides) => design('D8', { background: { kind: 'solid', color: '#FFFFFF', ...overrides } });
    await assertFails(at.set(bg({ kind: 'video' })));
    await assertFails(at.set(bg({ color: 'white' })));
    await assertFails(at.set(bg({ color: null })));
    await assertFails(at.set(bg({ color2: '#12345' })));
    await assertFails(at.set(bg({ angle: 720 })));
    await assertFails(at.set(bg({ dim: 0.95 })));
    await assertFails(at.set(bg({ imageId: '../../etc/passwd' })));
    await assertFails(at.set(bg({ url: 'https://rib-erta-web-dev.site/a.png' })));
  });

  test('layers must have the expected shape', async () => {
    const at = ws('/designs/D8');
    const withLayer = (layer) => design('D8', { layers: [layer] });
    await assertFails(at.set(withLayer(textLayer({ kind: 'video' }))));
    await assertFails(at.set(withLayer(textLayer({ id: 'bad id!' }))));
    await assertFails(at.set(withLayer(textLayer({ x: '500' }))));
    await assertFails(at.set(withLayer(textLayer({ x: 20000 }))));
    await assertFails(at.set(withLayer(textLayer({ width: 0 }))));
    await assertFails(at.set(withLayer(textLayer({ rotation: 270 }))));
    await assertFails(at.set(withLayer(textLayer({ opacity: 1.5 }))));
    await assertFails(at.set(withLayer(textLayer({ locked: 'yes' }))));
    await assertFails(at.set(withLayer(textLayer({ text: 42 }))));
    await assertFails(at.set(withLayer(textLayer({ font: 'x'.repeat(61) }))));
    await assertFails(at.set(withLayer(textLayer({ fontSize: 0 }))));
    await assertFails(at.set(withLayer(textLayer({ color: 'red' }))));
    await assertFails(at.set(withLayer(textLayer({ align: 'justify' }))));
    await assertFails(at.set(withLayer(textLayer({ letterSpacing: 500 }))));
    await assertFails(at.set(withLayer(textLayer({ shadow: 1 }))));
    await assertFails(at.set(withLayer(shapeLayer({ shape: 'hexagon' }))));
    await assertFails(at.set(withLayer(shapeLayer({ fill: '#GGGGGG' }))));
    await assertFails(at.set(withLayer(shapeLayer({ strokeWidth: -1 }))));
    await assertFails(at.set(withLayer(shapeLayer({ cornerRadius: -1 }))));
    await assertFails(at.set(withLayer(photoLayer({ imageId: 'https://rib-erta-web-dev.site/photo.jpg' }))));
    await assertFails(at.set(withLayer(photoLayer({ imageData: 'AAAA' }))));   // photos stay on the iPhone
    await assertFails(at.set(withLayer(stickerLayer({ emoji: '' }))));
    await assertFails(at.set(withLayer(stickerLayer({ emoji: 'x'.repeat(17) }))));
    const { kind, ...noKind } = textLayer();
    await assertFails(at.set(withLayer(noKind)));
    const { width, ...noWidth } = shapeLayer();
    await assertFails(at.set(withLayer(noWidth)));
    await assertFails(at.set(design('D8', { layers: { first: textLayer() } })));   // only list positions
  });
});

describe('deleting a business', () => {
  test('the app removes the whole business in one call', async () => {
    await assertSucceeds(ws().remove());
    assert.equal((await ws('/profile').get()).exists(), false);
    assert.equal((await ws('/designs').get()).exists(), false);
  });

  test('but can\'t delete someone else\'s, or everyone\'s', async () => {
    await assertFails(ws('', OTHER_UID).remove());
    await assertFails(db.ref('users').remove());
    assert.equal((await ws('/designs/D9', OTHER_UID, other).get()).exists(), true);
  });
});
