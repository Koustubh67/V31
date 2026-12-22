// Turns merchant-written data into the exact, minimal public documents served on the web.
// Pure functions: no Firestore access, so they're easy to test.
//
// Only fields listed here are ever made public. Sales, customers, expenses, costs, the
// owner's account ID and everything else under users/{uid} never leave it.

import { DEFAULT_TIME_ZONE } from './config.js';

export const SITE_STYLES = ['classic', 'bold', 'minimal'];
export const DEFAULT_ACCENT = '#4F46E5';

// C0/C1 control characters (except tab and newlines), zero-width characters and bidi
// overrides, which can be used to disguise text.
const INVISIBLE = /[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F-\u009F​-‏‪-‮⁠-⁤⁦-⁩﻿]/g;

/** A Firebase Auth user ID (anonymous ones are 28 letters and digits). */
export function isUserId(value) {
  return typeof value === 'string' && /^[A-Za-z0-9_-]{1,128}$/.test(value);
}

export function isPublicCode(value) {
  return typeof value === 'string' && /^[a-z2-7]{10}$/.test(value);
}

/** Trims, strips invisible characters and caps the length (in characters, not UTF-16 units). */
export function cleanText(value, max, { multiline = false } = {}) {
  if (typeof value !== 'string') return '';
  let text = value.replace(INVISIBLE, '').replace(/\r\n?/g, '\n');
  text = multiline
    ? text.split('\n').map((line) => line.replace(/[\t ]+/g, ' ').trim()).join('\n').replace(/\n{3,}/g, '\n\n')
    : text.replace(/\s+/g, ' ');
  text = text.trim();
  const characters = Array.from(text);
  return characters.length > max ? characters.slice(0, max).join('').trimEnd() : text;
}

/** Keeps digits, spaces, + ( ) and -. Returns '' unless there are at least 5 digits. */
export function cleanPhone(value) {
  const phone = cleanText(value, 30).replace(/[^0-9+ ()-]/g, '').trim();
  return phone.replace(/\D/g, '').length >= 5 ? phone : '';
}

export function cleanColor(value, fallback = DEFAULT_ACCENT) {
  return typeof value === 'string' && /^#[0-9a-fA-F]{6}$/.test(value) ? value.toUpperCase() : fallback;
}

export function cleanCurrency(value) {
  return typeof value === 'string' && /^[A-Z]{3}$/.test(value) ? value : 'INR';
}

export function cleanTimeZone(value) {
  if (typeof value !== 'string' || value.length === 0 || value.length > 64) return DEFAULT_TIME_ZONE;
  try {
    new Intl.DateTimeFormat('en', { timeZone: value });
    return value;
  } catch {
    return DEFAULT_TIME_ZONE;
  }
}

/** Accepts a Firestore Timestamp, a Date or epoch milliseconds. */
export function toDate(value) {
  if (value instanceof Date) return Number.isNaN(value.getTime()) ? null : value;
  if (value && typeof value.toDate === 'function') return value.toDate();
  if (typeof value === 'number' && Number.isFinite(value)) return new Date(value);
  return null;
}

function cleanAmount(value) {
  if (typeof value !== 'number' || !Number.isFinite(value) || value < 0 || value > 1e9) return null;
  return Math.round(value * 100) / 100;
}

/** Lists come back from the Realtime Database as arrays, or as objects if they have gaps. */
export function asList(value) {
  if (Array.isArray(value)) return value.filter((item) => item !== null && item !== undefined);
  if (isObject(value)) return Object.keys(value).sort((a, b) => Number(a) - Number(b)).map((k) => value[k]);
  return [];
}

function list(value, max) {
  return asList(value).slice(0, max);
}

function isObject(value) {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

/**
 * The public storefront page, from the snapshot the app wrote to `users/{uid}/site/page`.
 * Offers that have already ended are dropped here and again when the page is rendered.
 */
export function publicPageFrom(snapshot, { timeZone, now = new Date() } = {}) {
  const s = isObject(snapshot) ? snapshot : {};
  const items = list(s.items, 40)
    .filter(isObject)
    .map((item) => ({
      name: cleanText(item.name, 120),
      price: cleanAmount(item.price),
      detail: cleanText(item.detail, 40),
    }))
    .filter((item) => item.name);
  const offers = list(s.offers, 5)
    .filter(isObject)
    .map((offer) => ({
      headline: cleanText(offer.headline, 300),
      offerText: cleanText(offer.offerText, 100),
      details: cleanText(offer.details, 1000, { multiline: true }),
      validUntil: toDate(offer.validUntil),
    }))
    .filter((offer) => (offer.headline || offer.offerText) && offer.validUntil && offer.validUntil > now);

  return {
    style: SITE_STYLES.includes(s.style) ? s.style : 'classic',
    businessName: cleanText(s.businessName, 120),
    tagline: cleanText(s.tagline, 300),
    category: cleanText(s.category, 40),
    accentColor: cleanColor(s.accentColor),
    headline: cleanText(s.headline, 300),
    about: cleanText(s.about, 4000, { multiline: true }),
    phone: cleanPhone(s.phone),
    address: cleanText(s.address, 500, { multiline: true }),
    city: cleanText(s.city, 100),
    openingHours: cleanText(s.openingHours, 500, { multiline: true }),
    currency: cleanCurrency(s.currency),
    timeZone: cleanTimeZone(timeZone),
    items,
    offers,
  };
}

/**
 * What a QR scan of a poster, post or hoarding shows: the campaign's own public words and,
 * only if the merchant chose to show contact details on the design, how to reach them.
 */
export function publicCampaignFrom(campaign, profile) {
  const c = isObject(campaign) ? campaign : {};
  const p = isObject(profile) ? profile : {};
  const showContact = c.showContact !== false;
  return {
    businessName: cleanText(p.name, 120),
    category: cleanText(p.category, 30),
    accentColor: cleanColor(p.accentColor),
    headline: cleanText(c.headline, 300),
    subheadline: cleanText(c.subheadline, 300),
    offerText: cleanText(c.offerText, 100),
    details: cleanText(c.details, 1000, { multiline: true }),
    callToAction: cleanText(c.callToAction, 100),
    startDate: toDate(c.startDate),
    endDate: toDate(c.endDate),
    phone: showContact ? cleanPhone(p.phone) : '',
    address: showContact ? cleanText(p.address, 500, { multiline: true }) : '',
    city: showContact ? cleanText(p.city, 100) : '',
    currency: cleanCurrency(p.currency),
    timeZone: cleanTimeZone(p.timeZone),
    // Link to the storefront page (shown only while that page is published).
    pageSlug: isPublicCode(p.publicSlug) ? p.publicSlug : null,
  };
}

/** Profile fields that appear on public campaign pages. */
export const PUBLIC_PROFILE_FIELDS = ['name', 'category', 'accentColor', 'phone', 'address',
  'city', 'currency', 'timeZone', 'publicSlug'];

export function publicProfileChanged(before, after) {
  if (!isObject(before) || !isObject(after)) return true;
  return PUBLIC_PROFILE_FIELDS.some((field) => !sameValue(before[field], after[field]));
}

function sameValue(a, b) {
  if (a === b) return true;
  if (a && b && typeof a.isEqual === 'function') return a.isEqual(b);
  if (a instanceof Date && b instanceof Date) return a.getTime() === b.getTime();
  if (Array.isArray(a) && Array.isArray(b)) {
    return a.length === b.length && a.every((value, index) => sameValue(value, b[index]));
  }
  if (isObject(a) && isObject(b)) {
    const keys = new Set([...Object.keys(a), ...Object.keys(b)]);
    for (const key of keys) if (!sameValue(a[key], b[key])) return false;
    return true;
  }
  return false;
}
