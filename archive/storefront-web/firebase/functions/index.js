// LocalPulse Cloud Functions (Realtime Database).
//
// - Database triggers copy what a merchant chooses to publish into sanitised public mirrors.
// - `publicSite` serves those mirrors on Firebase Hosting at /p/{slug} and /c/{code}, and
//   counts page views and QR scans back into the merchant's own data (users/{uid}).
//
// No function reads or exposes sales, customers, expenses or anything else private.

import { initializeApp } from 'firebase-admin/app';
import { getDatabase } from 'firebase-admin/database';
import { setGlobalOptions } from 'firebase-functions';
import { onValueWritten } from 'firebase-functions/database';
import { onRequest } from 'firebase-functions/https';
import { REGION } from './src/config.js';
import { publicProfileChanged } from './src/sanitize.js';
import { createSiteHandler } from './src/site.js';
import { refreshBusiness, removeBusiness, syncCampaign, syncSitePage } from './src/sync.js';

initializeApp();
const db = () => getDatabase();

// Small, capped footprint: these are simple pages, and the cap limits the cost of any abuse.
setGlobalOptions({ region: REGION, memory: '256MiB', maxInstances: 10 });

/** The merchant published, updated or unpublished their storefront page. */
export const onSitePageWritten = onValueWritten('/users/{uid}/site/page', async (event) => {
  await syncSitePage(db(), event.params.uid);
});

/** A poster, post or hoarding was created, edited or deleted. (Scan counts live elsewhere.) */
export const onCampaignWritten = onValueWritten('/users/{uid}/campaigns/{campaignId}', async (event) => {
  await syncCampaign(db(), event.params.uid, event.params.campaignId);
});

/** Business details changed (refresh public copies), or the business was deleted (remove them). */
export const onProfileWritten = onValueWritten('/users/{uid}/profile', async (event) => {
  const before = event.data.before.val();
  const after = event.data.after.val();
  if (!after) {
    await removeBusiness(db(), event.params.uid);
  } else if (before && publicProfileChanged(before, after)) {
    await refreshBusiness(db(), event.params.uid);
  }
});

/** Storefront pages and QR scan landing pages, served through Firebase Hosting rewrites. */
export const publicSite = onRequest({ invoker: 'public', concurrency: 80 }, createSiteHandler({ getDb: db }));
