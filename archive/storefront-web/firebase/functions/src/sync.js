// Keeps the public mirrors in step with each merchant's private data (Realtime Database).
//
//   publicPages/{slug}       sanitised storefront page        (from users/{uid}/site/page)
//   publicCampaigns/{code}   sanitised QR landing content     (from users/{uid}/campaigns/{id})
//   slugOwners/{slug}        { uid }                          who owns a page slug
//   campaignOwners/{code}    { uid, campaignId }              who owns a QR code
//
// All four are server-only (clients are denied by the rules). Each sync re-reads the current
// state instead of trusting the triggering event, so retried, duplicated or out-of-order
// events all converge on the same result.

import { ServerValue } from 'firebase-admin/database';
import * as logger from 'firebase-functions/logger';
import { isPublicCode, isUserId, publicCampaignFrom, publicPageFrom } from './sanitize.js';

/** The Realtime Database stores JSON: dates become milliseconds, undefined is dropped. */
export function forDatabase(value) {
  if (value instanceof Date) return value.getTime();
  if (Array.isArray(value)) return value.map(forDatabase);
  if (value && typeof value === 'object') {
    return Object.fromEntries(Object.entries(value)
      .filter(([, v]) => v !== undefined)
      .map(([k, v]) => [k, forDatabase(v)]));
  }
  return value;
}

/** Owner records of one business, keyed by slug or code. */
async function ownedBy(db, collection, uid) {
  const snapshot = await db.ref(collection).orderByChild('uid').equalTo(uid).get();
  return Object.entries(snapshot.val() ?? {});
}

/**
 * Claims a public slug or code for a business. First come, first served: a code owned by
 * another business is never taken over, so nobody can hijack a printed QR code or page link.
 */
async function claim(ref, owner, { replaceable = false } = {}) {
  const matches = (value) => Boolean(value) && Object.entries(owner).every(([field, v]) => value[field] === v);
  const result = await ref.transaction((current) => {
    if (current === null) return { ...owner, claimedAt: Date.now() };
    if (current.uid !== owner.uid || matches(current) || !replaceable) return undefined; // leave as is
    return { ...owner, claimedAt: Date.now() };
  });
  return matches(result.snapshot.val());
}

async function removePaths(db, paths) {
  if (paths.length === 0) return;
  await db.ref().update(Object.fromEntries(paths.map((path) => [path, null])));
}

// ---------- storefront page ----------

export async function syncSitePage(db, uid) {
  if (!isUserId(uid)) return 'ignored';
  const [profileSnap, pageSnap] = await Promise.all([
    db.ref(`users/${uid}/profile`).get(),
    db.ref(`users/${uid}/site/page`).get(),
  ]);
  const profile = profileSnap.val();
  const page = pageSnap.val();
  const slug = profile?.publicSlug;

  if (!profile || !page || page.isPublished !== true || !page.snapshot || !isPublicCode(slug)) {
    const owned = await ownedBy(db, 'slugOwners', uid);
    await removePaths(db, owned.map(([ownedSlug]) => `publicPages/${ownedSlug}`));
    return 'unpublished';
  }

  if (!(await claim(db.ref(`slugOwners/${slug}`), { uid }))) {
    logger.warn('Page slug is owned by another business; not publishing', { slug });
    return 'conflict';
  }
  await db.ref(`publicPages/${slug}`).set(forDatabase({
    ...publicPageFrom(page.snapshot, { timeZone: profile.timeZone }),
    updatedAt: ServerValue.TIMESTAMP,
  }));
  return 'published';
}

// ---------- campaigns (QR codes on posters, posts and hoardings) ----------

export async function syncCampaign(db, uid, campaignId) {
  if (!isUserId(uid) || typeof campaignId !== 'string') return 'ignored';
  const [profileSnap, campaignSnap, owned] = await Promise.all([
    db.ref(`users/${uid}/profile`).get(),
    db.ref(`users/${uid}/campaigns/${campaignId}`).get(),
    ownedBy(db, 'campaignOwners', uid),
  ]);
  const profile = profileSnap.val();
  const campaign = campaignSnap.val();
  const code = campaign?.publicCode;
  const live = Boolean(profile && campaign && isPublicCode(code));

  // Codes this campaign held before (deleted, or recreated with a new code) stop working.
  const stale = owned.filter(([ownedCode, owner]) => owner.campaignId === campaignId && (!live || ownedCode !== code));
  await removePaths(db, stale.flatMap(([staleCode]) => [`campaignOwners/${staleCode}`, `publicCampaigns/${staleCode}`]));
  if (!live) return 'removed';

  // The same business may reuse a code only if the campaign that held it is gone.
  const holder = owned.find(([ownedCode]) => ownedCode === code)?.[1];
  const replaceable = Boolean(holder && holder.campaignId !== campaignId
    && !(await db.ref(`users/${uid}/campaigns/${holder.campaignId}`).get()).exists());
  if (!(await claim(db.ref(`campaignOwners/${code}`), { uid, campaignId }, { replaceable }))) {
    logger.warn('QR code is owned by another campaign; not publishing', { code });
    return 'conflict';
  }
  await db.ref(`publicCampaigns/${code}`).set(forDatabase({
    ...publicCampaignFrom(campaign, profile),
    updatedAt: ServerValue.TIMESTAMP,
  }));
  return 'published';
}

// ---------- the business itself ----------

/** Business name, colour or contact details changed: refresh everything public. */
export async function refreshBusiness(db, uid) {
  if (!isUserId(uid)) return;
  const owned = await ownedBy(db, 'campaignOwners', uid);
  const campaignIds = [...new Set(owned.map(([, owner]) => owner.campaignId))];
  await Promise.all([syncSitePage(db, uid), ...campaignIds.map((id) => syncCampaign(db, uid, id))]);
}

/** The business was deleted: remove every public trace of it, including the ownership records. */
export async function removeBusiness(db, uid) {
  if (!isUserId(uid)) return;
  const [slugs, codes] = await Promise.all([ownedBy(db, 'slugOwners', uid), ownedBy(db, 'campaignOwners', uid)]);
  await removePaths(db, [
    ...slugs.flatMap(([slug]) => [`slugOwners/${slug}`, `publicPages/${slug}`]),
    ...codes.flatMap(([code]) => [`campaignOwners/${code}`, `publicCampaigns/${code}`]),
  ]);
}
