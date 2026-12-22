#!/usr/bin/env node
// Seeds Firestore with the storefronts in seed-data.json using the Admin SDK
// (admin writes bypass security rules; clients can never write catalogue data).
//
// Emulator:   FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 node seed/seed.mjs --project demo-localpulse
// Production: GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json node seed/seed.mjs --project <project-id>
//
// Never commit service-account keys.

import { readFile } from 'node:fs/promises';
import { initializeApp } from 'firebase-admin/app';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';

const projectFlag = process.argv.indexOf('--project');
const projectId = projectFlag > -1 ? process.argv[projectFlag + 1] : process.env.GCLOUD_PROJECT;
if (!projectId) {
  console.error('Usage: node seed/seed.mjs --project <project-id>');
  process.exit(1);
}

const seed = JSON.parse(await readFile(new URL('./seed-data.json', import.meta.url), 'utf8'));
initializeApp({ projectId });
const db = getFirestore();
const now = Date.now();

for (const [businessId, business] of Object.entries(seed.businesses)) {
  const { menuItems = {}, flashOffers = {}, ...profile } = business;
  const batch = db.batch();
  const businessRef = db.collection('businesses').doc(businessId);
  batch.set(businessRef, profile);

  for (const [itemId, item] of Object.entries(menuItems)) {
    batch.set(businessRef.collection('menuItems').doc(itemId), item);
  }

  for (const [offerId, offer] of Object.entries(flashOffers)) {
    const { expiresInMinutes, ...rest } = offer;
    batch.set(businessRef.collection('flashOffers').doc(offerId), {
      ...rest,
      expiresAt: Timestamp.fromMillis(now + expiresInMinutes * 60_000),
    });
  }

  await batch.commit();
  console.log(`✓ ${businessId} (${Object.keys(menuItems).length} menu items, ${Object.keys(flashOffers).length} offers)`);
}

console.log(`Seeded ${Object.keys(seed.businesses).length} businesses into ${projectId}.`);
