# LocalPulse (iOS)

A customer app for local businesses: browse storefronts, order ahead, book appointments,
claim flash-drop vouchers and collect loyalty stamps. Built from
[localpulse_app_prd.md](localpulse_app_prd.md) (Phase 1), with these changes to the PRD:

| PRD | This build |
| --- | --- |
| Firebase Realtime Database with live listeners | **Cloud Firestore**, one-shot reads + pull-to-refresh |
| Sign in with Apple / anonymous Firebase Auth | **No login of any kind** |
| In-app Merchant Mode | **Customer-only app.** Merchants manage data in the Firebase console / Admin SDK |

**Stack:** Swift 5 · SwiftUI · iOS 17+ · `@Observable` · SwiftData (on-device only) ·
Firebase 12 (`FirebaseCore`, `FirebaseFirestore`, `FirebaseAppCheck`; no Auth, Analytics,
Crashlytics or Messaging).

## Run it

```bash
brew install xcodegen          # once
xcodegen generate              # creates LocalPulse.xcodeproj from project.yml
open LocalPulse.xcodeproj      # run the "LocalPulse" scheme on an iPhone simulator
```

Without a Firebase config, **Debug builds run on built-in demo data** (a yellow banner says
so). Orders move from placed to completed over about 2 minutes, so you can try status
refresh and loyalty stamps.

## Connect Firebase

1. Create a Firebase project and add an iOS app with bundle ID `com.localpulse.app`.
2. Download `GoogleService-Info.plist` into `LocalPulse/Config/`, then run `xcodegen generate` again.
3. **Cloud Firestore**: create the database (production mode).
4. **App Check**: register the app with **App Attest**, then **enforce** App Check for Cloud
   Firestore. Debug and simulator builds print a debug token in the Xcode console; add it
   under *App Check › Manage debug tokens*. Set your Team ID in `project.yml`
   (`DEVELOPMENT_TEAM`) and enable the App Attest capability on the App ID.
5. **API key**: in Google Cloud console › Credentials, restrict the iOS API key to the
   bundle ID `com.localpulse.app`.
6. Deploy the rules, indexes and TTL policies:
   ```bash
   cd firebase
   npm install
   firebase use --add            # pick your project
   npm run deploy:rules          # firestore.rules + firestore.indexes.json (incl. TTL on expireAt)
   ```
7. Seed sample storefronts (replace them with real businesses before submitting):
   ```bash
   GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json node seed/seed.mjs --project <project-id>
   ```

## How data is protected without any login

| Data | Where | Who can read it |
| --- | --- | --- |
| Businesses, menus, offers | Firestore | Anyone using the app (read-only) |
| Slot locks (`slots`) | Firestore | Anyone. Holds only business, date and time, no personal data |
| Orders (name, items, note) | Firestore `orders/{UUID}` | **Nobody can list them.** Only a device holding the exact random UUID can fetch one. Clients can't edit or delete |
| Bookings (name, phone) | Firestore `bookings/{UUID}` | Same as orders |
| Voucher claims | Firestore `offerClaims/{UUID}` | **No client, ever.** Merchants check codes in the console |
| Favourites, history, loyalty cards, vouchers, checkout name/phone | On the iPhone (SwiftData / UserDefaults, no iCloud sync) | Only that device. *Privacy › Erase data on this iPhone* wipes it |

On top of that:

- **App Check** (App Attest) makes Firestore reject anything that isn't the genuine app.
- **Schema checks**: every write is validated in [firebase/firestore.rules](firebase/firestore.rules)
  (allowed fields, sizes, UUID IDs, server timestamps).
- **Write-only status**: clients can't change order or booking status, so loyalty stamps
  (earned when a merchant marks a visit `completed`) can't be self-awarded.
- **Retention**: orders and bookings carry `expireAt`, and Firestore TTL deletes them after
  30 days (`DataRetention.personalDataDays`).
- **No offline queue**: customer writes use transactions, which need the server, so an
  order can't silently sit in an offline queue and reach the cafe hours later.
- **No double-booking**: a booking must create its `slots/{business}_{date}_{time}` lock in
  the same transaction, and a lock can only be created once.
- **Atomic offer claims**: the counter drops by exactly one, and only alongside a new claim record.

Rules tests (31 cases, run against the Firestore emulator; needs Java 21):

```bash
cd firebase && npm install && npm run test:rules
```

## Merchant workflow (no in-app merchant mode)

In the Firebase console, or with your own Admin SDK tool:

- **Orders**: `orders` collection. Set `status` to `accepted` / `preparing` / `ready` /
  `completed` / `cancelled`, and optionally `etaMinutes`. Customers see the change when they refresh.
- **Bookings**: `bookings` collection. Set `status` to `confirmed` / `completed` / `cancelled` / `no-show`.
- **Stock and menu**: `businesses/{id}/menuItems/{item}`. Toggle `inStock`.
  The app re-checks stock at checkout.
- **Flash drops**: `businesses/{id}/flashOffers/{offer}` with `title`, `details`,
  `expiresAt` (timestamp), `remainingCount` (integer).
- **Vouchers**: look up `offerClaims/{claimId}` (from the voucher QR) and compare the `code`.

## Project layout

```
project.yml                 XcodeGen spec (app + unit tests, Firebase via SPM)
LocalPulse/
  App/                      entry point, Firebase + App Check bootstrap, routing, tabs
  Models/                   Firestore models (Business, MenuItem, FlashOffer, …) + SwiftData models
  Services/                 LocalPulseService protocol, FirestoreService, DemoService (Debug only),
                            loyalty ledger + activity status sync
  Features/                 Discover, Storefront (menu/book/offers/rewards/info), Activity, Wallet, Privacy
  Support/                  slot calendar, deep links, styling, input rules
  Resources/                assets, PrivacyInfo.xcprivacy
LocalPulseTests/            cart, slot calendar, deep link and input validation tests
firebase/                   firestore.rules, indexes + TTL, seed data/script, rules tests
```

**Deep links** (for QR codes and NFC tags): `localpulse://s/{businessId}`, with an optional
`?tab=menu|book|offers|rewards|info` (for example, a table QR that opens straight to the menu).
Debug builds also accept a launch argument for automation:
`xcrun simctl launch booted com.localpulse.app -LPOpenURL "localpulse://s/fade-factory?tab=book"`.

## Known limitations / next phases

- **Totals**: rules can't check prices against the menu, so merchants should confirm
  totals at the counter. A Cloud Function could reprice orders server-side later.
- **Loyalty** lives on the device (no accounts), so deleting the app loses stamps.
- **Booking changes**: customers can't cancel in-app (there's no identity to authorise
  it). The app asks them to contact the business.
- **Abuse limits**: without accounts, the server can't rate-limit a single person.
  App Check blocks scripts and modified clients; the app allows one claim per offer per device.
- **Phase 2** (not built yet): App Clip, Associated Domains / universal links, widgets,
  Live Activities (without real-time listeners these would update on refresh, or via APNs
  from a Cloud Function).
