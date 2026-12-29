# Riberta: App Store metadata

Paste into App Store Connect → App Information and version 1.1.0, or push it with the asc tool from `asc/`. The character count is in brackets.

| Field | Value |
|---|---|
| Name (30) | Riberta [7] |
| Subtitle (30) | Posters & posts for your shop [29] (en-GB only; other locales empty) |
| Category | Graphics & Design (secondary: Business) |
| Price | Free (no ads, no in-app purchases) |
| Age rating | 4+ (answer "None" throughout; the app has no user-to-user content, no unrestricted web access and no gambling) |
| Privacy Policy URL | https://rib-erta-web-dev.site/privacy-policy/ |
| Support URL | https://rib-erta-web-dev.site/contact/ |
| Marketing URL | https://rib-erta-web-dev.site/ |
| Copyright | 2026 Riberta |

**Keywords (100)** [99] (en-US; every locale has its own set in `asc/keywords.json`)

```
poster maker,flyer,post maker,banner,template,small business,shop,sale,offer,festival,greeting,menu
```

**Promotional text (170)** [165]

```
Ready-made posters, posts, stories, flyers and banners for your shop, already filled in with your name and colors. Change anything, ask AI for headlines, then share.
```

**Description** [2059 of 4000] (en-US; every other locale falls back to it)

```
Riberta makes posters and social posts for your shop in minutes. Pick a ready-made template: it's already filled in with your shop's name, phone, address and brand color. Change anything you like, then share it.

FIVE SIZES
• Square post (1080 × 1080) and portrait post (1080 × 1350)
• Story or status (1080 × 1920)
• A4 poster or flyer, at print quality
• Banner or shop sign (3600 × 1200)
Every template lays itself out for each size.

TEMPLATES FOR EVERY DAY
Sale, clearance, buy 1 get 1, new arrivals, launch, grand opening, now open, today's special, menu, best seller, free delivery, hiring, holiday notice, coming soon and thank you.

HOLIDAYS AND FESTIVALS
Four looks for each of 50 holidays and festivals, from Christmas, New Year, Valentine's Day, Mother's Day, Halloween and Thanksgiving to Chinese New Year, Ramadan, Eid, Diwali and Holi. "Coming up" shows the ones celebrated where your shop is.

14 LANGUAGES
Template text comes in English, Arabic, Hindi, Urdu, Bengali, Nepali, Marathi, Gujarati, Punjabi, Odia, Tamil, Telugu, Kannada and Malayalam, each with fonts made for its script.

EDIT ANYTHING
• Drag, pinch, rotate and resize, with snapping to the center and to 45°
• Text: font, color, size, alignment, shadow, highlight, letter and line spacing
• Shapes, stickers and photos, cropped to a circle, an arch, a heart and more
• Background colors, gradients or a photo
• Remove a photo's background
• Layers, lock, duplicate, undo and redo
• Designs save automatically

ASK AI
Ask AI suggests headlines, offer lines and greetings for your design, in your template language. Add one to the design, or use it to replace the selected text. When you share, Write a caption with AI suggests captions with hashtags to copy and paste into your post.

SHARE
Share the image, save it to Photos, make a print PDF with sharp text, or a smaller JPG that's quicker to send.

NO SIGN-UP
Type your shop's name and start: no account to create, no password. Your photos and logo stay on your iPhone unless you share a design. Light and dark mode. No ads.
```

**What's New (1.1.0)** [382 of 4000] (`asc/release_notes.json`, en-US; every other locale falls back to it)

```
New in this update: QR codes.

• Add a QR code to any poster, post, story or banner: tap QR code in the editor
• Link it to your website, menu or social page, let customers call your shop, or show a short message
• Your shop's phone number from the brand kit is filled in for you
• Codes stay sharp when you print, and they're made right on your iPhone

Thank you for using Riberta.
```

## App Review notes

Same text as `asc/app_review_information_notes.txt`:

```
NEW IN VERSION 1.1.0: QR CODES

A design can now carry a QR code that opens the shop's website or menu,
calls the shop, or shows a short message. On "Create", tap a size, then
any template; tap "QR code" in the bottom toolbar, type a link (e.g.
"example.com/menu") and tap "Add". Codes are made on the device with
Core Image: no new permission or data collection.

1. HOW TO SEE THE APP'S CORE FEATURE IN 2 MINUTES

No account, sign-in or demo credentials are needed. The app signs in
anonymously by itself the first time "Start" is tapped.

1. Launch. A splash screen shows for about 3 seconds while the app
   starts.
2. Tap "Next" on the three introduction screens, then "Get started"
   ("Skip" is always there).
3. Type any business name (e.g. "Test Shop") and tap "Start". New
   shops start in the United States, in English; "Change" picks
   another country, state and template language.
4. On "Create", tap a size under "Start a design" (e.g. "Portrait
   post"), then any template. It is already filled in with the
   business name.
5. In the editor, tap the large headline, then "Font", "Colour" or
   "Size"; tap the headline again (or "Edit") to type. Drag, pinch
   or rotate anything. "Elements", "Background" and "Layers" add and
   arrange shapes, stickers, photos and backgrounds.
6. Tap "Ask AI", then "Get ideas": suggested text appears; "Add" puts
   one on the design.
7. Tap "Share": "Share image", "Save to Photos", "PDF for printing" or
   "Smaller JPG". "Write a caption with AI" suggests post captions to
   copy.
8. "My designs" lists the designs that were changed or shared. "Brand"
   holds the brand kit (name, phone, address, colour, logo), location
   and language, Appearance, and "Delete business", which erases the
   business, every design and the anonymous account.

2. FUNCTION AND TARGET AUDIENCE

For owners of small shops and local businesses (bakeries, cafes,
salons, clothing shops, restaurants) who need posters, flyers, banners
and social media posts without a designer. They pick a template, edit
it freely and share it or print it.

3. EXTERNAL SERVICES

- Firebase Anonymous Authentication (Google): a random account with no
  personal details, so the business's data can be saved.
- Firebase Realtime Database (Google): the business profile (name,
  phone, address, brand colour, country, language) and the design
  layouts. Only the account that wrote them can read them. Photos and
  the logo stay on the device.
- Firebase Remote Config (Google): one switch for the company page
  shown at launch (section 4).
- Firebase Crashlytics (Google): crash reports, not linked to the
  user.
- Ask AI: the request typed, the business name and place, and the
  words on the design are sent to our server (a Cloudflare Worker),
  which asks Google Gemini for suggestions with fixed prompts. Requests
  need the app's sign-in token and are rate-limited. Nothing is
  stored. Photos, the logo, the phone number and the address are never
  sent.
No ads, no analytics SDK, no tracking, no location access. The only
permission is adding images to Photos, asked when "Save to Photos" is
first tapped.

4. COMPANY PAGE (REMOTE SWITCH)

The app contains an optional page from the company's own website that
can be shown after the splash. A Firebase Remote Config switch turns
it on and off, and the database holds its link (one per country). It
is switched off, so it does not appear in this version. When on, it
shows the company's site full screen with Back, Forward, Home and
Refresh buttons; links to other websites open in Safari.

5. REGIONAL DIFFERENCES

The business's country and state set the default template language
and which holidays and festivals appear under "Coming up" (for
example Christmas and Valentine's Day in the US, Eid in the Gulf,
Diwali in India). The features are the same everywhere.

6. IN-APP PURCHASE

None. The app is free, with no ads.
```

Contact for App Review: the publisher's name, phone and email (App Store Connect → App Review Information). Sign-in required: **No**.

## App Privacy

Matches the app's privacy manifest (`PrivacyInfo.xcprivacy`). Tracking: **No** for every type.

| Data type | Linked to the user | Purpose | What it is |
|---|---|---|---|
| User ID | Yes | App Functionality | The anonymous Firebase account ID |
| Phone Number | Yes | App Functionality | The shop's phone, if the owner adds it to the brand kit |
| Physical Address | Yes | App Functionality | The shop's address, if added |
| Other User Content | Yes | App Functionality | The shop name, design layouts and text; what's typed into Ask AI |
| Other Diagnostic Data | Yes | App Functionality | App version, iOS version and device type, saved when the app opens |
| Crash Data | No | App Functionality | Firebase Crashlytics crash reports |

- Photos and the logo never leave the iPhone unless the owner shares a design. No location, contacts, analytics, advertising data or tracking.
- Ask AI text goes to Google Gemini through the company's server. On Gemini's free tier Google may use requests to improve its products; on a paid (billing-enabled) Google project it doesn't.

Match this against the archive's aggregated privacy report before submitting.

## Export compliance

`ITSAppUsesNonExemptEncryption` is `NO` in the app's Info.plist (only standard HTTPS), so App Store Connect asks nothing.

## asc upload

`asc/` is the asc-tool folder for this listing (run `asctool all` from the folder that holds it):

- Name: `Riberta` in every locale, never translated.
- Subtitle: en-GB only; every other locale is left empty.
- Description: en-US only; every other locale falls back to it.
- Keywords: one set per locale in `keywords.json`, each 100 characters or fewer. `hi` and the English locales use the English set.
- Screenshots: `asc/screenshots/<locale>/`, six 1206×2622 RGB PNGs per locale, oxipng-optimised, for 39 locales. The app is shown in dark mode with a sample bakery; the captions are translated and the app UI inside is English. `hi` and the English locales use English captions.
- Category: `GRAPHICS_AND_DESIGN` (primary). The tool sets only the primary one; set **Business** as the secondary category by hand.
- `asctool all` also sets every age-rating answer to None and content rights to "no third-party content". Both are right for Riberta (the company page is the company's own site, and it's switched off).
- Not pushed by the tool, paste by hand: the promotional text, the App Review notes (`asc/app_review_information_notes.txt`) and App Privacy (above).
- Before running: put the API key ID, issuer ID and the App Store app ID in `asc/config.json`, the client's Apple account email in `metadata.email`, and `AuthKey_<id>.p8` next to it.
- Check first with `bash ~/.asctool/scripts/validate.sh` in a UTF-8 terminal (macOS Terminal is). In a shell without a UTF-8 locale it counts bytes, so Japanese, Chinese, Korean, Thai, Cyrillic, Greek, Arabic and Hebrew keywords wrongly show as too long.
