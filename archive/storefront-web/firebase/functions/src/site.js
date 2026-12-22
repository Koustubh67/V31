// The public website: GET /p/{slug} (storefront page) and GET /c/{code} (QR scan).
//
// It reads only the sanitised public mirrors to render, and touches a business only to add
// one to a counter. Visitors' IP addresses and user agents are never stored.

import { ServerValue } from 'firebase-admin/database';
import * as logger from 'firebase-functions/logger';
import { renderCampaign, renderNotFound, renderNotice, renderPage } from './render.js';
import { dayKey, isCountable, parsePath } from './requests.js';
import { asList, isUserId, toDate } from './sanitize.js';

const SECURITY_HEADERS = {
  'X-Content-Type-Options': 'nosniff',
  'X-Frame-Options': 'DENY',
  'Referrer-Policy': 'no-referrer',
  'Cross-Origin-Opener-Policy': 'same-origin',
  'Cross-Origin-Resource-Policy': 'same-origin',
  'Permissions-Policy': 'camera=(), microphone=(), geolocation=(), interest-cohort=()',
};

function send(res, status, { html, csp }) {
  res.status(status)
    .set('Content-Type', 'text/html; charset=utf-8')
    .set('Content-Security-Policy', csp)
    // Not cached anywhere, so every real visit is counted and unpublishing takes effect at once.
    .set('Cache-Control', 'no-store')
    .send(html);
}

function pageFromStored(data) {
  return {
    ...data,
    items: asList(data.items),
    offers: asList(data.offers).map((offer) => ({ ...offer, validUntil: toDate(offer.validUntil) })),
  };
}

function campaignFromStored(data) {
  return { ...data, startDate: toDate(data.startDate), endDate: toDate(data.endDate) };
}

async function countPageView(db, owner, timeZone, now) {
  const uid = owner?.uid;
  if (!isUserId(uid)) return;
  // Never recreate part of a business that has just been deleted.
  if (!(await db.ref(`users/${uid}/profile/publicSlug`).get()).exists()) return;
  await db.ref(`users/${uid}/stats/site`).update({
    views: ServerValue.increment(1),
    [`viewsByDay/${dayKey(now, timeZone)}`]: ServerValue.increment(1),
  });
}

async function countScan(db, owner, timeZone, now) {
  const uid = owner?.uid;
  const campaignId = owner?.campaignId;
  if (!isUserId(uid) || typeof campaignId !== 'string' || !/^[A-Za-z0-9_-]{1,64}$/.test(campaignId)) return;
  // Never recreate stats for a campaign the merchant has just deleted.
  if (!(await db.ref(`users/${uid}/campaigns/${campaignId}/publicCode`).get()).exists()) return;
  await db.ref(`users/${uid}/campaignStats/${campaignId}`).update({
    scanCount: ServerValue.increment(1),
    [`scansByDay/${dayKey(now, timeZone)}`]: ServerValue.increment(1),
  });
}

/** A counting failure must never stop the page from showing. */
async function safely(label, work) {
  try {
    await work();
  } catch (error) {
    logger.warn(`Couldn't count ${label}`, { code: error?.code, message: error?.message });
  }
}

export function createSiteHandler({ getDb, clock = () => new Date() }) {
  return async (req, res) => {
    res.set(SECURITY_HEADERS);
    if (req.method !== 'GET' && req.method !== 'HEAD') {
      res.set('Allow', 'GET, HEAD').status(405).type('text/plain').send('Method not allowed');
      return;
    }
    const route = parsePath(req.path);
    if (!route) {
      send(res, 404, renderNotFound());
      return;
    }

    const db = getDb();
    const now = clock();
    const countable = isCountable(req.method, req.headers);

    try {
      if (route.kind === 'page') {
        const [pageSnap, ownerSnap] = await Promise.all([
          db.ref(`publicPages/${route.id}`).get(),
          countable ? db.ref(`slugOwners/${route.id}`).get() : null,
        ]);
        if (!pageSnap.exists()) {
          send(res, 404, renderNotFound());
          return;
        }
        const page = pageFromStored(pageSnap.val());
        if (countable) await safely('page view', () => countPageView(db, ownerSnap?.val(), page.timeZone, now));
        send(res, 200, renderPage(page, { now }));
        return;
      }

      const [campaignSnap, ownerSnap] = await Promise.all([
        db.ref(`publicCampaigns/${route.id}`).get(),
        countable ? db.ref(`campaignOwners/${route.id}`).get() : null,
      ]);
      if (!campaignSnap.exists()) {
        send(res, 404, renderNotFound());
        return;
      }
      const campaign = campaignFromStored(campaignSnap.val());
      const [pageSnap] = await Promise.all([
        campaign.pageSlug ? db.ref(`publicPages/${campaign.pageSlug}/style`).get() : null,
        countable ? safely('QR scan', () => countScan(db, ownerSnap?.val(), campaign.timeZone, now)) : null,
      ]);
      send(res, 200, renderCampaign(campaign, { now, pageAvailable: Boolean(pageSnap?.exists()) }));
    } catch (error) {
      logger.error('Public site request failed', { kind: route.kind, code: error?.code, message: error?.message });
      send(res, 503, renderNotice('Please try again', 'This page couldn’t load just now.'));
    }
  };
}
