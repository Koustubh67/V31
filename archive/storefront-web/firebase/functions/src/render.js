// Server-rendered public pages. No JavaScript, no external fonts, images or trackers.
// Every piece of merchant text goes through escapeHtml, and each response carries a strict
// Content-Security-Policy that only allows the page's own inline <style> (pinned by hash).

import { createHash } from 'node:crypto';
import { DEFAULT_ACCENT } from './sanitize.js';

const INK = '#1C1917';
const MUTED = '#57534E';

export function escapeHtml(value) {
  return String(value ?? '').replace(/[&<>"']/g, (c) => (
    { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]
  ));
}

/** Escaped text with line breaks kept. */
function multiline(value) {
  return escapeHtml(value).replace(/\n/g, '<br>');
}

// ---------- colour ----------

function channel(hex, index) {
  const value = parseInt(hex.slice(1 + index * 2, 3 + index * 2), 16) / 255;
  return value <= 0.03928 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4;
}

export function luminance(hex) {
  return 0.2126 * channel(hex, 0) + 0.7152 * channel(hex, 1) + 0.0722 * channel(hex, 2);
}

function contrast(a, b) {
  const [light, dark] = [luminance(a), luminance(b)].sort((x, y) => y - x);
  return (light + 0.05) / (dark + 0.05);
}

/** Same threshold the app uses, so the web page matches the in-app preview. */
function onAccent(accent) {
  return luminance(accent) > 0.45 ? INK : '#FFFFFF';
}

function rgba(hex, alpha) {
  const n = (i) => parseInt(hex.slice(1 + i * 2, 3 + i * 2), 16);
  return `rgba(${n(0)},${n(1)},${n(2)},${alpha})`;
}

function palette(style, accentColor) {
  const accent = /^#[0-9A-F]{6}$/i.test(accentColor ?? '') ? accentColor.toUpperCase() : DEFAULT_ACCENT;
  const ink = onAccent(accent);
  // Accent-coloured text on a light page only when it's readable; otherwise ink.
  const accentText = contrast(accent, '#FFFFFF') >= 3 ? accent : INK;
  if (style === 'bold') {
    return {
      accent, onAccent: ink, accentText: ink, page: accent, card: rgba(ink, ink === INK ? 0.07 : 0.13),
      text: ink, muted: rgba(ink, ink === INK ? 0.75 : 0.82), line: rgba(ink, 0.16),
      button: ink, buttonText: accent, avatar: rgba(ink, 0.2), avatarText: ink, themeColor: accent,
    };
  }
  if (style === 'minimal') {
    return {
      accent, onAccent: ink, accentText, page: '#FFFFFF', card: '#F7F7F5', text: INK, muted: MUTED,
      line: rgba(INK, 0.1), button: accent, buttonText: ink, avatar: accent, avatarText: ink,
      themeColor: '#FFFFFF',
    };
  }
  return {
    accent, onAccent: ink, accentText, page: '#F7F7F5', card: '#FFFFFF', text: INK, muted: MUTED,
    line: rgba(INK, 0.1), button: accent, buttonText: ink, avatar: rgba(ink, 0.2), avatarText: ink,
    themeColor: accent,
  };
}

// ---------- formatting ----------

export function initials(name) {
  const letters = String(name ?? '')
    .split(' ')
    .map((word) => Array.from(word).find((ch) => /\p{L}/u.test(ch)))
    .filter(Boolean)
    .slice(0, 2);
  return letters.length ? letters.join('').toUpperCase() : '•';
}

export function money(value, currency) {
  const whole = Number.isInteger(value);
  try {
    return new Intl.NumberFormat(currency === 'INR' ? 'en-IN' : 'en', {
      style: 'currency', currency, minimumFractionDigits: whole ? 0 : 2, maximumFractionDigits: 2,
    }).format(value);
  } catch {
    return `${currency} ${value}`;
  }
}

function longDate(date, timeZone) {
  return new Intl.DateTimeFormat('en-GB', { day: 'numeric', month: 'long', timeZone }).format(date);
}

// ---------- links ----------

export function telLink(phone) {
  const digits = String(phone ?? '').replace(/[^\d+]/g, '').replace(/(?!^)\+/g, '');
  return digits.replace(/\D/g, '').length >= 5 ? `tel:${digits}` : null;
}

export function mapsLink(address, city) {
  const query = [address, city].map((part) => String(part ?? '').replace(/\n/g, ', ').trim()).filter(Boolean).join(', ');
  return query ? `https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(query)}` : null;
}

// ---------- icons (inline SVG, so nothing is fetched) ----------

const ICONS = {
  phone: '<svg viewBox="0 0 24 24" aria-hidden="true" fill="currentColor"><path d="M6.6 10.8a15.1 15.1 0 0 0 6.6 6.6l2.2-2.2a1 1 0 0 1 1-.25c1.1.37 2.3.57 3.6.57a1 1 0 0 1 1 1V20a1 1 0 0 1-1 1C10.6 21 3 13.4 3 4a1 1 0 0 1 1-1h3.5a1 1 0 0 1 1 1c0 1.25.2 2.45.57 3.57a1 1 0 0 1-.25 1z"/></svg>',
  pin: '<svg viewBox="0 0 24 24" aria-hidden="true" fill="currentColor"><path d="M12 2a7 7 0 0 0-7 7c0 5.3 7 13 7 13s7-7.7 7-13a7 7 0 0 0-7-7zm0 9.5A2.5 2.5 0 1 1 12 6.5a2.5 2.5 0 0 1 0 5z"/></svg>',
  clock: '<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/></svg>',
  arrow: '<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12h14M13 6l6 6-6 6"/></svg>',
};

function button(href, icon, label, { wide = false } = {}) {
  if (!href) return '';
  const external = href.startsWith('https://') ? ' rel="noopener noreferrer"' : '';
  return `<a class="button${wide ? ' wide' : ''}" href="${escapeHtml(href)}"${external}>${ICONS[icon]}<span>${escapeHtml(label)}</span></a>`;
}

/** Up to two equal-width buttons in one row (icon over label), like the app's own buttons. */
function contactButtons({ phone, address, city }) {
  const buttons = [
    button(telLink(phone), 'phone', 'Call'),
    button(address ? mapsLink(address, city) : null, 'pin', 'Directions'),
  ].filter(Boolean);
  return buttons.length
    ? `<nav class="actions n${buttons.length}" aria-label="Contact">${buttons.join('')}</nav>`
    : '';
}

// ---------- document ----------

function stylesheet(colors) {
  return `:root{--accent:${colors.accent};--on-accent:${colors.onAccent};--accent-text:${colors.accentText};`
    + `--page:${colors.page};--card:${colors.card};--text:${colors.text};--muted:${colors.muted};--line:${colors.line};`
    + `--button:${colors.button};--button-text:${colors.buttonText};--avatar:${colors.avatar};--avatar-text:${colors.avatarText}}`
    + '*{box-sizing:border-box}html{-webkit-text-size-adjust:100%}'
    + 'body{margin:0;background:var(--page);color:var(--text);font:16px/1.45 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,"Noto Sans","Helvetica Neue",Arial,sans-serif;overflow-wrap:anywhere}'
    + '.wrap{max-width:560px;margin:0 auto;padding:16px 16px calc(28px + env(safe-area-inset-bottom));display:flex;flex-direction:column;gap:20px}'
    + '.hero{display:flex;flex-direction:column;gap:8px}'
    + '.hero.filled{background:var(--accent);background:linear-gradient(170deg,color-mix(in srgb,var(--accent) 84%,#fff),var(--accent));color:var(--on-accent);border-radius:18px;padding:18px}'
    + '.brand{display:flex;align-items:center;gap:12px}'
    + '.avatar{width:56px;height:56px;border-radius:50%;display:grid;place-items:center;flex:none;font-weight:700;font-size:20px;background:var(--avatar);color:var(--avatar-text)}'
    + 'h1{font-size:24px;line-height:1.2;margin:0;font-weight:700}'
    + '.brand p{margin:0}.brand .sub{margin-top:2px}'
    + '.sub{font-size:15px;opacity:.85}'
    + '.headline{margin:4px 0 0;font-size:20px;line-height:1.3;font-weight:600}'
    + '.bold .headline{font-size:28px;font-weight:800;line-height:1.15}'
    + '.tagline{margin:0;font-size:15px;opacity:.85}'
    + '.about{margin:0;color:var(--muted)}'
    + '.actions{display:grid;gap:10px}.n1{grid-template-columns:1fr}.n2{grid-template-columns:repeat(2,1fr)}.n3{grid-template-columns:repeat(3,1fr)}'
    + '.button{display:flex;flex-direction:column;align-items:center;justify-content:center;gap:4px;min-width:0;min-height:60px;padding:10px 6px;border-radius:14px;background:var(--button);color:var(--button-text);font-weight:600;font-size:14px;line-height:1.2;text-align:center;text-decoration:none}'
    + '.button svg{width:20px;height:20px;flex:none}'
    + '.button.wide{flex-direction:row;gap:8px;min-height:52px;border-radius:999px;font-size:16px}'
    + '.button.wide svg{width:18px;height:18px}'
    + '.button:focus-visible{outline:3px solid var(--text);outline-offset:2px}'
    + 'h2{font-size:17px;line-height:1.3;margin:0 0 10px;font-weight:700}'
    + '.cards{display:flex;flex-direction:column;gap:10px}'
    + '.card{background:var(--card);border-radius:12px;padding:12px 14px}'
    + '.row{display:flex;justify-content:space-between;align-items:baseline;gap:12px}'
    + '.strong{font-weight:600}'
    + '.badge-text{font-weight:800;color:var(--accent-text);white-space:nowrap}'
    + '.small{font-size:13px;color:var(--muted);margin:4px 0 0}'
    + '.list{list-style:none;margin:0;padding:0 14px;background:var(--card);border-radius:12px}'
    + '.list li{display:flex;justify-content:space-between;align-items:baseline;gap:12px;padding:11px 0;border-bottom:1px solid var(--line)}'
    + '.list li:last-child{border-bottom:0}'
    + '.list .small{margin:1px 0 0}'
    + '.price{font-weight:600;font-variant-numeric:tabular-nums;white-space:nowrap}'
    + '.visit p{display:flex;gap:8px;align-items:flex-start;margin:6px 0 0;font-size:15px}'
    + '.visit svg{width:18px;height:18px;flex:none;margin-top:2px;color:var(--muted)}'
    + '.promo{background:var(--accent);background:linear-gradient(170deg,color-mix(in srgb,var(--accent) 84%,#fff),var(--accent));color:var(--on-accent);border-radius:20px;padding:24px 20px;display:flex;flex-direction:column;gap:10px}'
    + '.promo h1{font-size:30px;line-height:1.15;font-weight:800}'
    + '.promo p{margin:0}'
    + '.badge{align-self:flex-start;background:var(--on-accent);color:var(--accent);font-weight:800;font-size:22px;line-height:1.2;padding:6px 14px;border-radius:10px}'
    + '.over .badge{text-decoration:line-through;opacity:.7}'
    + '.validity{font-size:14px;font-weight:600;opacity:.9}'
    + '.notice{text-align:center;padding:48px 8px}'
    + '.notice p{color:var(--muted)}'
    + 'footer{text-align:center;font-size:12px;color:var(--muted);padding-top:4px}';
}

function documentHtml({ title, description, colors, bodyClass, body, indexable }) {
  const css = stylesheet(colors);
  const hash = createHash('sha256').update(css, 'utf8').digest('base64');
  const csp = [
    "default-src 'none'",
    `style-src 'sha256-${hash}'`,
    "img-src 'none'",
    "base-uri 'none'",
    "form-action 'none'",
    "frame-ancestors 'none'",
  ].join('; ');
  const meta = [
    '<meta charset="utf-8">',
    '<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">',
    '<meta name="color-scheme" content="light">',
    `<meta name="theme-color" content="${escapeHtml(colors.themeColor)}">`,
    `<title>${escapeHtml(title)}</title>`,
    description ? `<meta name="description" content="${escapeHtml(description)}">` : '',
    `<meta property="og:title" content="${escapeHtml(title)}">`,
    description ? `<meta property="og:description" content="${escapeHtml(description)}">` : '',
    '<meta property="og:type" content="website">',
    '<meta name="referrer" content="no-referrer">',
    indexable ? '' : '<meta name="robots" content="noindex, nofollow">',
  ].filter(Boolean).join('');
  const html = `<!doctype html><html lang="en"><head>${meta}<style>${css}</style></head>`
    + `<body class="${escapeHtml(bodyClass)}"><main class="wrap">${body}`
    + '<footer>Made with LocalPulse</footer></main></body></html>';
  return { html, csp };
}

// ---------- storefront page: /p/{slug} ----------

export function renderPage(page, { now = new Date() } = {}) {
  const colors = palette(page.style, page.accentColor);
  const filledHero = page.style === 'classic';
  const subtitle = [page.category, page.city].filter(Boolean).join(' · ');
  const offers = (page.offers ?? []).filter((offer) => offer.validUntil instanceof Date && offer.validUntil > now);

  const hero = `<header class="hero${filledHero ? ' filled' : ''}">`
    + `<div class="brand"><div class="avatar" aria-hidden="true">${escapeHtml(initials(page.businessName))}</div>`
    + `<div><h1>${escapeHtml(page.businessName)}</h1>${subtitle ? `<p class="sub">${escapeHtml(subtitle)}</p>` : ''}</div></div>`
    + (page.headline ? `<p class="headline">${escapeHtml(page.headline)}</p>` : '')
    + (page.tagline && page.tagline !== page.headline ? `<p class="tagline">${escapeHtml(page.tagline)}</p>` : '')
    + '</header>';

  const about = page.about ? `<p class="about">${multiline(page.about)}</p>` : '';

  const offersHtml = offers.length
    ? '<section aria-labelledby="offers"><h2 id="offers">Offers</h2><div class="cards">'
      + offers.map((offer) => '<div class="card">'
        + `<div class="row"><span class="strong">${escapeHtml(offer.headline || offer.offerText)}</span>`
        + (offer.headline && offer.offerText ? `<span class="badge-text">${escapeHtml(offer.offerText)}</span>` : '')
        + '</div>'
        + (offer.details ? `<p class="small">${multiline(offer.details)}</p>` : '')
        + `<p class="small">Valid till ${escapeHtml(longDate(offer.validUntil, page.timeZone))}</p>`
        + '</div>').join('')
      + '</div></section>'
    : '';

  const items = page.items ?? [];
  const itemsHtml = items.length
    ? '<section aria-labelledby="menu"><h2 id="menu">Menu &amp; prices</h2><ul class="list">'
      + items.map((item) => '<li><div>'
        + `<div>${escapeHtml(item.name)}</div>`
        + (item.detail ? `<p class="small">${escapeHtml(item.detail)}</p>` : '')
        + '</div>'
        + (typeof item.price === 'number' ? `<span class="price">${escapeHtml(money(item.price, page.currency))}</span>` : '')
        + '</li>').join('')
      + '</ul></section>'
    : '';

  const visitHtml = page.openingHours || page.address
    ? '<section class="visit" aria-labelledby="visit"><h2 id="visit">Visit us</h2>'
      + (page.openingHours ? `<p>${ICONS.clock}<span>${multiline(page.openingHours)}</span></p>` : '')
      + (page.address ? `<p>${ICONS.pin}<span>${multiline(page.address)}</span></p>` : '')
      + '</section>'
    : '';

  return documentHtml({
    title: page.businessName || 'LocalPulse',
    description: page.headline || page.tagline || subtitle,
    colors,
    bodyClass: page.style,
    body: hero + about + contactButtons(page) + offersHtml + itemsHtml + visitHtml,
    indexable: true,
  });
}

// ---------- QR scan landing: /c/{code} ----------

export function campaignState(campaign, now = new Date()) {
  if (campaign.startDate instanceof Date && now < campaign.startDate) return 'upcoming';
  if (campaign.endDate instanceof Date && now > campaign.endDate) return 'over';
  return 'live';
}

export function renderCampaign(campaign, { now = new Date(), pageAvailable = false } = {}) {
  const colors = palette('classic', campaign.accentColor);
  const state = campaignState(campaign, now);
  const subtitle = [campaign.category, campaign.city].filter(Boolean).join(' · ');
  const title = campaign.headline || campaign.offerText || campaign.businessName;

  let validity = '';
  if (state === 'upcoming') validity = `Starts ${longDate(campaign.startDate, campaign.timeZone)}`;
  else if (state === 'over') validity = `This offer ended on ${longDate(campaign.endDate, campaign.timeZone)}`;
  else if (campaign.endDate instanceof Date) validity = `Valid till ${longDate(campaign.endDate, campaign.timeZone)}`;

  const hero = '<header class="hero"><div class="brand">'
    + `<div class="avatar" aria-hidden="true">${escapeHtml(initials(campaign.businessName))}</div>`
    + `<div><p class="strong">${escapeHtml(campaign.businessName)}</p>${subtitle ? `<p class="sub">${escapeHtml(subtitle)}</p>` : ''}</div>`
    + '</div></header>';

  const promo = `<section class="promo${state === 'over' ? ' over' : ''}">`
    + (campaign.offerText ? `<p class="badge">${escapeHtml(campaign.offerText)}</p>` : '')
    + `<h1>${escapeHtml(title)}</h1>`
    + (campaign.subheadline ? `<p>${escapeHtml(campaign.subheadline)}</p>` : '')
    + (campaign.details ? `<p>${multiline(campaign.details)}</p>` : '')
    + (state === 'live' && campaign.callToAction ? `<p class="strong">${escapeHtml(campaign.callToAction)}</p>` : '')
    + (validity ? `<p class="validity">${escapeHtml(validity)}</p>` : '')
    + '</section>';

  const pageLink = pageAvailable && campaign.pageSlug
    ? `<nav class="actions n1">${button(`/p/${campaign.pageSlug}`, 'arrow', 'See our menu & offers', { wide: true })}</nav>`
    : '';

  // The brand row uses the page's own avatar colours on a light background.
  const lightColors = { ...colors, avatar: colors.accent, avatarText: colors.onAccent };
  return documentHtml({
    title: campaign.businessName ? `${title} · ${campaign.businessName}` : title,
    description: campaign.subheadline || campaign.details,
    colors: lightColors,
    bodyClass: 'campaign',
    body: hero + promo + pageLink + contactButtons(campaign),
    indexable: false,
  });
}

// ---------- not found ----------

export function renderNotice(title, message) {
  return documentHtml({
    title,
    description: '',
    colors: palette('minimal', DEFAULT_ACCENT),
    bodyClass: 'minimal',
    body: `<section class="notice"><h1>${escapeHtml(title)}</h1><p>${escapeHtml(message)}</p></section>`,
    indexable: false,
  });
}

/** One page for "never existed", "unpublished" and "deleted", so nothing can be probed. */
export function renderNotFound() {
  return renderNotice('This page isn’t available',
    'The link may be mistyped, or the business has taken this page down.');
}
