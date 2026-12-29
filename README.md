# Riberta: posters and posts for your shop

An iPhone app (SwiftUI, iOS 17+) that lets a local business owner make shop posters, Instagram posts, WhatsApp statuses and hoardings in minutes. It works like Canva: pick a template and change anything on it freely.

- **Five sizes.** Instagram post (1:1, 1080 × 1080), portrait post (4:5, 1080 × 1350), story / WhatsApp status (9:16, 1080 × 1920), A4 poster or flyer (2480 × 3508, print quality), banner / hoarding (3:1, 3600 × 1200). Every template lays itself out for each size.
- **Templates in the shop's language, with the shop's festivals.** 16 everyday templates (sale, clearance, buy 1 get 1, new arrivals, launch, grand opening, now open, today's special, menu, best seller, free delivery, hiring, holiday notice, coming soon, thank you), plus 4 looks for each of 50 festivals (greeting, festive offer, photo frame, minimal wish).
  - Template text comes in 14 languages: English, Hindi, Marathi, Gujarati, Punjabi, Bengali, Odia, Tamil, Telugu, Kannada, Malayalam, Urdu, Nepali and Arabic. Each language uses fonts made for its script.
  - The business's country and state pick the default language and which festivals show under **Coming up**. For example, Pongal shows in Tamil Nadu, Gudi Padwa in Maharashtra, Durga Puja in West Bengal, Dashain in Nepal and Eid in the Gulf.
  - Supported places: all 36 Indian states and union territories, Nepal, Bangladesh, Pakistan, Sri Lanka, the Gulf, Singapore, Malaysia, the US, UK, Canada, Australia, New Zealand, South Africa and Kenya.
- **Brand kit.** The business name, phone, address, handle, brand colour and logo are filled into every template.
- **Free-form editor.**
  - Drag, pinch, rotate and resize anything, with snapping to the centre lines and to 45° angles.
  - Text: edit, font, colour, size, alignment, shadow, highlight box, letter and line spacing.
  - Add shapes, stickers, photos (cropped to a circle, arch, heart…), background colours, gradients or a photo.
  - Remove a photo's background.
  - Add a QR code that opens a link, calls the shop or shows a text. It's made on the iPhone (`QRCode`) and stored like a photo, so it never leaves the phone except on a shared design.
  - Layers, lock, duplicate, undo and redo. Designs save automatically.
- **Share.** Share the image (WhatsApp, Instagram…), save it to Photos, get a print PDF with sharp text, or a smaller JPG.
- **Ask AI.** In the editor, **Ask AI** suggests text for the design (headlines, offer lines, greetings) in the shop's language; *Add* puts an idea on the design, or *Use* replaces the selected text. In Share, **Write a caption with AI** suggests captions with hashtags to copy and paste when posting. Ideas come from Google Gemini through a small Cloudflare Worker that keeps the API key (see [Ask AI server](#ask-ai-server-cloudflare-worker)).

**Getting started.** A splash screen shows while the app signs in and loads the shop's designs (at least 3 seconds). If the [company page](#company-page-after-the-splash) is switched on, it shows next, with **Continue** to go on. On the first launch after installing, three short intro screens show what the app does (Skip is always there). Shops that already exist see them once too: the guest login is kept in the iPhone's keychain, which survives deleting the app, so a reinstall goes straight back into the shop after the intro. Then one setup screen: type the business name, check the place (country, state, language) and tap Start. New shops start in the United States, in English; Change opens the place picker. There's no sign-up: the app signs in anonymously and stays signed in.

**My designs only keeps real work.** Opening a template to look at it saves nothing. A design joins My designs once it's changed, or when it's shared as it is.

Backend: **Firebase Anonymous Authentication and the Realtime Database** for the shop's data, plus one **Remote Config** switch for the company page, and **Crashlytics** for crash reports. There are no Cloud Functions, no Storage and no Hosting, so the free Spark plan is enough. Photos and the logo never leave the iPhone unless the owner shares a design. The only other server is the **Ask AI** Cloudflare Worker, which stores nothing.

Earlier versions are kept for reference, not built:
- [archive/campaign-tracker/](archive/campaign-tracker/): the campaign ROI tracker (investment → sales → ROI), replaced on 2026-12-16.
- [archive/business-manager/](archive/business-manager/), [archive/storefront-web/](archive/storefront-web/), [archive/customer-app/](archive/customer-app/): earlier rounds.

## Privacy and security model

| Requirement | How it's met |
|---|---|
| No sign-up or password | Firebase **anonymous** sign-in, done automatically when the business is created. Firebase keeps the session in the Keychain, so the app opens straight into the business on every launch. |
| No data leakage between businesses | Everything lives under `users/{uid}`, and the rules only let the signed-in user with that uid read or write it. Nothing above it is readable, so businesses can't be listed, searched or read by anyone else. |
| Photos stay on the phone | Photos and the logo are kept in the app's own storage on the iPhone (not backed up to iCloud). The database stores only layouts, which refer to photos by ID. A photo is deleted once no design uses it. |
| Session details | `users/{uid}/session` records when the account was created, when the app was last opened, and the app version, iOS version and device type. It's updated on launch and when the app returns to the foreground (at most every 10 minutes). |
| Only the genuine app (optional) | Firebase App Check is **off** for now. The project's App Check API isn't enabled, so every token request failed ("Permission denied on the service"), and Debug builds printed a debug token to the console. The SDK isn't linked until it's set up (Firebase setup step 4). |
| No listeners | Every read is a one-shot `getData()`. Writes apply locally at once and are queued on disk while offline, then sync. |
| Crash reports | Release builds send crash reports to Firebase **Crashlytics**: the stack trace, device model and iOS version, under a random install ID. No user ID is set, so a report can't be tied to a shop. Debug builds don't send them. There's no Analytics. |
| What becomes public | Nothing about a shop. Images and PDFs leave the phone only when the owner shares them. |
| Company page links | `portal` is the only node anyone can read, because the app needs it before sign-in. It holds only public website links, and only the Firebase console can change it. The page opens with no saved cookies or site data. |
| The AI key | Lives only in the Cloudflare Worker as an encrypted secret (`GEMINI_API_KEY`). The app and this repo never contain it. |
| Who can use Ask AI | Only requests carrying a valid Firebase ID token for this project (checked against Google's public keys), rate-limited per user (8/min) and per IP (30/min). The Worker only writes shop text and captions with fixed prompts, so it can't be used as a general AI service. |
| What Ask AI sends | The request typed, the shop's name and place, the design's name and size, and the words on it. Never photos, the logo, the phone number or the address. The Worker doesn't log or store requests. |

### Data layout

```
users/{uid}/profile          name, phone, address, handle, brandColor, country, region, language
users/{uid}/designs/{id}     name, format, background, layers (up to 99), templateId, language
users/{uid}/session          this iPhone's session details
portal                       the company page's links (read-only, edited in the console)
```

Each layer is a flat record. It always has `id, kind, x, y, width, height, rotation, opacity`, plus the fields for its kind:
- **text:** text, font, fontSize, colour, alignment, spacing, highlight, shadow
- **shape:** shape, fill, stroke, strokeWidth, cornerRadius
- **image:** imageId, plus `shape` as its crop
- **sticker:** emoji

Positions are in units of a canvas 1000 wide, so a design looks the same at any size. Dates are milliseconds since 1970.

Data written by the campaign tracker (`items`, `campaigns`, `sales`) is ignored, and the rules no longer let it be written. To start clean, use Brand → Delete business.

## Project layout

```
Riberta/          iOS app
  App/                       entry point, AppModel (launch/onboarding), Account (anonymous sign-in, session),
                             MerchantSession (profile, designs, logo), RootView (tabs), Firebase bootstrap
  Core/                      Styling (theme, colours, contrast), LocalMediaStore (photos on the iPhone)
  Models/                    Business (profile + brand kit), Design (formats, layers), Region (countries,
                             states, languages)
  Design/                    DesignCanvasView (one renderer for editor, thumbnails and export), shapes,
                             FontCatalog (fonts per script), DesignExporter (PNG/JPG/PDF), BackgroundRemover
  Templates/                 TemplateKit (layout helpers), TemplateLibrary (everyday templates),
                             FestivalTemplates, Festivals (calendar), Phrasebook (+ Resources/Phrasebook.json)
  Features/                  Home (Create), Templates (gallery), Editor, Designs (My designs),
                             Settings (Brand), Onboarding, Ideas (Ask AI sheet), Portal (company page), Shared
  Services/                  RealtimeMerchantStore, DatabaseCoding, IdeasService (Ask AI), PortalService
                             (company page switch and links), Debug sample data
RibertaTests/     unit tests, rules checks, emulator integration test, template contact sheets
RibertaUITests/   end-to-end test, a screenshot tour, App Store captures, and an opt-in live Ask AI test
Config/                      GoogleService-Info.plist for Debug and for Release (project `riberta`, committed)
firebase/                    Realtime Database rules and their tests
cloudflare/                  Ask AI server: a Cloudflare Worker (src/), its tests and wrangler.toml
asc/                         App Store listing for the asc tool (screenshots and config.json are generated, not committed)
docs/                        release kit sources: listing, video steps, screenshot captions and raw captures
scripts/                     make-store-screenshots.swift (frames the raw captures)
release-kit.json             what goes into Riberta-Release-Kit/ (see "Release kit")
project.yml                  XcodeGen spec (the .xcodeproj is generated)
```

## Run the app

```sh
brew install xcodegen        # once
xcodegen generate            # again after adding or removing files
open Riberta.xcodeproj
```

- **Two bundle IDs.** Debug builds are `com.phungthithuha.dev.riberta` (the *Riberta Dev* app in Firebase); Release builds are `com.phungthithuha.riberta`, the App Store app. Each has its own `Config/<configuration>/GoogleService-Info.plist` (see [Config/README.md](Config/README.md)). Signing is manual.
- **The sample shop** is for tests, screenshots and the video only: Debug builds open it with `-RBDemoSeed YES` (an in-memory sweet shop in Pune with a few designs, no backend). There's no button for it, and App Store builds don't contain it.
- **Debug launch arguments** (Scheme → Run → Arguments):
  - `-RBDemoSeed YES` opens the sample shop.
  - `-RBShowcase YES` makes the sample shop a bakery in San Francisco, in English, and hides the "sample" banner. The App Store screenshots and the promo video use it.
  - `-RBOffline YES` runs without Firebase, as if there were no `GoogleService-Info.plist`: a shop set up with Start stays in memory.
  - `-RBAppearance dark|light|system` sets Brand → Appearance.
  - `-RBTab designs|brand` opens on that tab.
  - `-RBLanguage hi` sets the sample shop's template language; `-RBCountry US` moves it out of India.
  - `-RBShowWelcome YES` shows setup even when signed in.
  - `-RBShowIntro YES` shows the three intro screens again; `-RBIntroSeen YES` skips them.
  - `-RBHoldSplash YES` keeps the splash on screen (for screenshots).
  - `-RBPortalURL https://…` shows that company page after the splash, without asking Firebase; `-RBPortalURL none` never shows one. The sample shop and the emulators never show the live one.
  - `-RBScreen editor|editor-text|editor-elements|editor-background` opens the first design in the editor.
  - `-RBCrashReports YES` sends this run's crash reports (Debug builds don't otherwise); `-RBTestCrash YES` with it crashes the app 3 seconds after launch. See [Crash reports](#crash-reports-crashlytics).
- **Debug environment variables** `RB_DATABASE_EMULATOR=127.0.0.1:9000` and `RB_AUTH_EMULATOR=127.0.0.1:9099` point the app at the local emulators instead of your project.
- Set your Apple **Team ID** in `project.yml` (`DEVELOPMENT_TEAM`), or in Xcode under Signing & Capabilities, to run on a device.

## Firebase setup (production project `riberta`)

`firebase/.firebaserc` points at the production project **`riberta`**. Its Realtime Database is `riberta-default-rtdb`, in the US.

1. **Anonymous sign-in** is on (Firebase console → Authentication → Sign-in method → **Anonymous**). If it's ever turned off, Start shows "We couldn't set up your account".
2. **Deploy the database rules** whenever `firebase/database.rules.json` changes. The live database only accepts what its rules allow, so an app with a new data shape is refused ("Couldn't save") until they're deployed. This deploys the rules only (needs `firebase login`):
   ```sh
   cd firebase && npm install
   npm run deploy             # firebase deploy --only database
   ```
3. **The iOS apps.** Two are registered in the project: **`com.phungthithuha.riberta`** (the App Store app, built by Release) and **`com.phungthithuha.dev.riberta`** (*Riberta Dev*, built by Debug). Their plists are `Config/Release/` and `Config/Debug/GoogleService-Info.plist`; see [Config/README.md](Config/README.md).
4. **App Check (optional, off for now).** To turn it on:
   1. Check that `Config/Release/GoogleService-Info.plist` is the one for `com.phungthithuha.riberta` (step 3). App Attest needs the real bundle ID. Register the dev app (`com.phungthithuha.dev.riberta`) too, or Debug builds on a device fail App Check.
   2. In the Firebase console, open **App Check → Get started**. This enables the App Check API, which is currently disabled. Then register the iOS app with **App Attest** (it needs your Apple Team ID).
   3. In `project.yml`, add the `FirebaseAppCheck` dependency back and set `SWIFT_ACTIVE_COMPILATION_CONDITIONS: "$(inherited) RB_APP_CHECK"` for the app target. Then run `xcodegen generate`.
   4. Run a Debug build once. Add the debug token it prints to the Xcode console under *App Check → Apps → Manage debug tokens*. Keep that token private: anyone with it passes App Check.
   5. Only then turn on **enforcement** for Realtime Database and Authentication.

## Company page after the splash

After the splash, the app can show a page from the company's website, with a **Continue** button that's always there. Remote Config turns the page on and off. The Realtime Database holds the links, so they can change at any time without an app update (for example, to point at another site while the main one is down).

1. **The switch.** Firebase console → Remote Config → parameter **`portal`**, type **Boolean** → Save → **Publish changes**. `true` shows the page. Conditions on it (e.g. by country) work as usual. iPhones pick up a change within about 15 minutes (immediately in Debug builds). If the parameter is missing, the app treats it as off.
2. **The links.** In the Realtime Database, the `portal` node (the shape is in [firebase/portal.json](firebase/portal.json)):
   ```json
   { "enabled": true, "allowExternalHost": false,
     "urls": { "default": "https://…", "IN": "https://…", "US": "https://…", "GB": "https://…" } }
   ```
   - `urls`: one link per country (two-letter code), plus `default` for everyone else. The shop's country picks the link; before setup, the iPhone's region does. Only `https` links are used. Use the final address, after any redirects.
   - `enabled: false` hides the page at once, without waiting for Remote Config.
   - `allowExternalHost: false`: tapped links to other sites open in Safari. `true` opens them in the page too. Either way, redirects are followed in the page, even to another site. Phone numbers and email always open outside the app.
   - To set or replace it from this folder: `cd firebase && firebase database:set /portal portal.json` (edit the links first). Don't use *Import JSON* at the top of the database: that replaces everything, including every shop.
3. **The rules** must include `portal` (they do) and be deployed (`npm run deploy`), or the app can't read the links.

**What the page does.** It fills the screen. The site's own background goes behind the status bar, and light or dark mode follows the site so the status bar stays readable. Back, Home, Refresh and **Continue** are at the bottom. Whatever the site answers is shown:
- its pages (2xx);
- redirects (3xx), followed wherever they lead;
- its own error pages (4xx such as 404 or 403, and 5xx), so Back, Home or Refresh can get out of them.

The app opens as usual, with no page, if:
- the switch is off;
- the links are missing or invalid;
- the lookup takes more than 4 seconds;
- the site doesn't answer at all (no connection, or the site can't be reached).

**App Review.** Apple's guideline 2.3.1 doesn't allow hidden or dormant features. So **leave `portal` on while a build is in review** (App Review runs from the US, so that includes the United States condition), and say in the App Review notes that the app shows the company's page at launch with a Continue button, and that its address is managed remotely. Changing the links later is fine while they point to the company's own site with the same kind of content. Turning on a page Apple never saw, or pointing the links at a different kind of site, risks removal.

## Crash reports (Crashlytics)

Crashes from App Store and TestFlight builds show in Firebase console → **Crashlytics** (project `riberta`), with the file and line, iOS version and device. A crash is sent the next time the app is opened.

- **On in Release, off in Debug.** `FirebaseBootstrap.configureCrashReports()` sets this on every launch, so development and test runs don't fill the dashboard.
- **Symbols.** The *Upload symbols to Crashlytics* build phase (in `project.yml`) sends the dSYM from every Release build, including each Archive, so stack traces have names and line numbers. It runs in the background, so an offline build still succeeds. If a crash shows "missing dSYM", upload it by hand: Xcode → Organizer → the archive → Show in Finder → `dSYMs/`, then
  ```sh
  "<DerivedData>/SourcePackages/checkouts/firebase-ios-sdk/Crashlytics/upload-symbols" \
    -gsp Config/Release/GoogleService-Info.plist -p ios path/to/Riberta.app.dSYM
  ```
- **Check the setup** in the Simulator (a debugger catches crashes first, so launch without it):
  ```sh
  xcrun simctl launch booted com.phungthithuha.dev.riberta -RBCrashReports YES -RBTestCrash YES   # crashes after 3 s
  xcrun simctl launch booted com.phungthithuha.dev.riberta -RBCrashReports YES                    # sends the report
  ```
  It shows within a few minutes under the *Riberta Dev* app, tagged `build = debug`. Close it in the console afterwards.
- **Privacy.** Declared in `PrivacyInfo.xcprivacy` as Crash Data, not linked to the user. In App Store Connect → App Privacy, add **Crash Data** (not linked, not tracking, App Functionality).

## Ask AI server (Cloudflare Worker)

`cloudflare/` is a Cloudflare Worker with one endpoint, `POST /v1/suggest`. It's deployed as **`riberta-ai`** at `https://riberta-ai.apexprep-tutor-worker.workers.dev`, and the app's `RBIdeasEndpoint` (in `project.yml`) points at it.

- **What it does.** It checks the Firebase ID token (RS256, Google's public keys, this project's audience and issuer), applies rate limits, builds a fixed prompt (text for the design, or a caption) in the shop's language, and asks Gemini for JSON. Replies are cleaned and limited: up to 6 short lines, or 3 captions.
- **Models.** `MODEL` (`gemini-2.5-flash`, thinking off, about 2 seconds) and `FALLBACK_MODEL` (`gemini-3.5-flash-lite`) if the first is busy or down. Change them in `wrangler.toml`.
- **The key** is the Worker secret `GEMINI_API_KEY`, never a file. To change it (for example after creating a new key in Google AI Studio):
  ```sh
  cd cloudflare && npm install
  npx wrangler secret put GEMINI_API_KEY      # paste the key when asked
  ```
- **Deploy** after changing `src/` or `wrangler.toml`: `cd cloudflare && npm test && npx wrangler deploy`.
- **Limits.** 8 requests a minute per user and 30 per IP. Cloudflare's counts are approximate, so a burst can get a few more through. Anonymous accounts are free to create, so also set a **spend limit** on the Gemini key's Google project; turning on App Check enforcement (Firebase setup step 4) and checking App Check tokens in the Worker would tighten this further.
- **Privacy.** On Gemini's free tier, Google may use requests to improve its products; on a paid (billing-enabled) project it doesn't. The Worker logs only error codes, never request text.

## Tests

```sh
SIM='platform=iOS Simulator,name=iPhone 16 Pro'

# Unit tests. They check templates in every size and language, fonts, phrases, festival dates,
# the editor (undo, snapping, resizing), export sizes and the PDF. They also check that
# everything the app writes would pass firebase/database.rules.json.
xcodebuild -project Riberta.xcodeproj -scheme Riberta -destination "$SIM" \
  test -only-testing:RibertaTests

# Against the Auth and Database emulators, with the real rules. These run anonymous sign-in, save
# and read back every template, check that another user is refused, and run the end-to-end UI test:
# intro → name → Start → look at a template (not kept) → edit text → My designs → relaunch → delete.
# They're skipped without the emulator variables. Needs Java 21: brew install openjdk@21.
cd firebase && firebase emulators:exec --only auth,database --project demo-riberta \
  "cd .. && TEST_RUNNER_RB_DATABASE_EMULATOR=127.0.0.1:9000 TEST_RUNNER_RB_AUTH_EMULATOR=127.0.0.1:9099 \
   xcodebuild -project Riberta.xcodeproj -scheme Riberta -destination '$SIM' test"

# The Ask AI Worker: token checks, prompts, reply cleaning, fallback model and the HTTP handler.
cd cloudflare && npm test

# Ask AI in the real app against the live Worker and Gemini: sets up a throwaway shop (a real
# anonymous account), asks for ideas and captions, then deletes the shop and its account.
TEST_RUNNER_RB_LIVE_IDEAS=1 xcodebuild … test -only-testing:RibertaUITests/LiveIdeasUITests

# Pictures for a visual check (skipped unless set). These are contact sheets of every template
# in every size and language, plus a screenshot tour of every screen.
TEST_RUNNER_RB_SHOTS_DIR=/tmp/rb-shots xcodebuild … test

# Database rules on their own
cd firebase && npm test
```

## Release kit

`Riberta-Release-Kit/` is what we hand over, built from this repo by [release-kit-tools](release-kit-tools/README.md) (follow its guide; never edit the kit by hand, it's rebuilt each time):

| Part | For | What it is |
|---|---|---|
| `Debug/` | the video and screenshot person, testers | The dev build (`com.phungthithuha.dev.riberta`, the dev Firebase app) with the **Riberta Showcase** and **Riberta Fresh start** schemes. Simulator only, never uploaded. |
| `Production/` | the publisher | The App Store build (`com.phungthithuha.riberta`, the production plist), Release only, no test targets. They archive and upload it. Never build it locally. |
| `asc/` | the publisher | The listing for the asc tool: name, subtitle, description, 39 keyword sets, review notes and 39 × 6 screenshots. |
| `Metadata.md`, `Video-Steps.md` | both | From `docs/release-kit/`. |

Sources: `release-kit.json`, `docs/release-kit/` (listing and video steps), `docs/app-store/captions.json` (captions in 39 locales), `docs/app-store/raw/` (the raw captures) and `asc/`.

**Screenshots** are the showcase bakery in dark mode. To make them again:

```sh
# 1. An iPhone 16 Pro (or iPhone 17) simulator, dark, 12-hour clock, clean status bar
SIM="iPhone 16 Pro"
xcrun simctl boot "$SIM"; xcrun simctl ui "$SIM" appearance dark
xcrun simctl spawn "$SIM" defaults write -g AppleICUForce24HourTime -bool false   # then reboot the simulator
xcrun simctl status_bar "$SIM" override --time 9:41 --dataNetwork wifi --wifiBars 3 --cellularBars 4 --batteryState charged --batteryLevel 100

# 2. Raw captures (1206 × 2622): home, templates, festival, editor, ask-ai, share
TEST_RUNNER_SCREENSHOT_DIR="$PWD/docs/app-store/raw" xcodebuild test -project Riberta.xcodeproj -scheme Riberta \
  -configuration Debug -destination "platform=iOS Simulator,name=$SIM" -only-testing:RibertaUITests/StoreShotsUITests

# 3. Frame them with the translated captions (plum-to-indigo background, white captions)
swift scripts/make-store-screenshots.swift docs/app-store/raw docs/app-store/captions.json asc/screenshots 1206x2622
```

**Build the kit** (needs `xcodegen` and `oxipng`), then check it:

```sh
python3 release-kit-tools/release_kit.py .        # prints OK and "forbidden-word scan clean" for both sides
bash ~/.asctool/scripts/validate.sh                # the listing: no [FAIL]
asc screenshots validate --path asc/screenshots/en-US --device-type IPHONE_61
```

## Every year: festival dates

Hindu, Sikh and Nepali festivals follow the lunisolar calendar, so their dates are typed into `Festivals.lunarDates` (`Riberta/Templates/Festivals.swift`). They are filled in for **2026 and 2027**. Before the table runs out, add the next year's dates from drikpanchang.com and the Government of India holiday list; for Nepal use Hamro Patro.
- A festival without a date still has its templates. It just stops appearing under *Coming up*.
- `FestivalTests.testLunarDatesAreKnownForTheComingYear` fails once a festival has no upcoming date.

Still to confirm for 2027:
- **Dashain and Tihar.** Nepal's 2084 BS calendar is published in spring 2027.
- **Holi.** The GoI list says 23 March; most panchangs say 22 March.

Fixed-date, weekday-based, Islamic (Umm al-Qura) and Chinese New Year dates are calculated, so they need no upkeep. Local moon sighting can move Eid by a day.

## Translations to review

Template phrases are in `Riberta/Resources/Phrasebook.json`, one entry per language. Edit it directly; `TemplateTests` checks that every phrase exists in every language and keeps its `{n}` and `{name}` placeholders. These were machine-drafted and are worth a native speaker's look:

- **Wording**
  - Gender agreement in *Now open* (hi, pa, ur).
  - *New arrivals*: Malayalam is the least certain, and clothing shops may prefer the English loanword.
  - *Festive sale* (or, ur); *on selected items* (or); *new offer* (pa); *big sale* (mr: "बिग सेल" is an alternative); *just launched* (hi: "अभी-अभी लॉन्च" is an alternative); *grand opening* (kn, ml).
- **Festival names in other scripts**
  - Hindu and Sikh festivals written in Arabic.
  - Eid and Ramadan in ta, te, kn and ml.
  - Eid al-Adha in Odia.
  - Makar Sankranti in ta and pa (Punjab often says "ਮਾਘੀ").
  - Dashain in bn and or.
  - Bhai Dooj in or.
  - Holi in Nepali (officially "फागु पूर्णिमा").
- **Deliberate choices in Arabic**
  - *Flat off* drops "flat".
  - Black Friday is called "White Friday".
  - The national days use an idiomatic greeting.
- **Sensitive**: the Urdu wording for Bangladesh Victory Day is literal, and the Hindi and Punjabi wording for Pakistan Independence Day mirrors the Urdu.

## Good to know

- **The rules whitelist fields.** `database.rules.json` rejects any field it doesn't list (`"$other": false`). After changing a model, update the rules, run the tests (`DatabaseShapeTests` reads the rules file and fails first), then **deploy the rules** before shipping.
- **Text limits count UTF-16 units**, as the rules do. Indic letters and emoji often take several, so the app clips with `clipped(utf16:)`, never `prefix`.
- **Empty lists disappear.** The Realtime Database drops empty lists, and returns a list as a map when it has gaps. Designs decode both, and skip a layer they can't read instead of failing.
- **Fonts.** `FontCatalog` lists fonts by PostScript name. `TemplateTests.testEveryCatalogFontIsOnThisIPhone` fails if iOS doesn't have one.
