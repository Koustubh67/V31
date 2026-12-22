# LocalPulse: what did my campaign really earn?

An iPhone app (SwiftUI, iOS 17+) for local business owners who pay for a poster, hoarding, flyers, a newspaper insert or an Instagram boost and want to know whether it paid off. It is a **campaign tracker**, not a business manager:

**Campaign investment → run the campaign → record actual sales → revenue, average selling price and ROI are worked out automatically.**

- **Campaigns.** Name, where it runs (poster, hoarding, flyers, newspaper, social media, online ads, radio, event, other), how much you invested, start and optional end date, and which of your products or services it promotes.
- **Your own products and services.** Nothing is predefined. Add them from the campaign form or straight from Record sale: a name, a selling price, and optionally what each one costs you.
- **Record sale.** Pick the campaign, tap what you sold, set the quantity. The price fills in from the product and can be changed for that sale, and the total is shown on the Save button. Every sale stores the product or service name, price each, quantity, date and total.
- **Performance, calculated only from recorded sales.** There are no estimates and no "average sales" inputs anywhere.

| Figure | How it's calculated |
|---|---|
| Revenue | sum of every sale's total (price each × quantity) |
| Units sold | sum of quantities |
| Average selling price | revenue ÷ units sold |
| Revenue vs investment | revenue ÷ investment (e.g. 5.2×) |
| Profit / loss | (revenue − product costs) − investment. Only shown when **every** sale has a cost, otherwise the app says which products are missing one |
| ROI | (earned − investment) ÷ investment, where *earned* is the profit after product costs when all costs are known, otherwise revenue. The hero label says which one it is |
| Payback | how much of the investment has been earned back, and the day it was paid back |

- **Screens.** *Overview* (all campaigns: ROI, payback meter, invested/revenue/units, performance cards, last 30 days of revenue, a campaign leaderboard, recent sales). *Campaigns* (filter Live/Upcoming/Ended; each card shows its return and payback). *Campaign detail* (ROI hero, performance cards, running total against the investment line or revenue per day, what sold, and the full sales history grouped by day; tap a sale to change or delete it). *Settings* (business name and currency, products & services, CSV export of sales and campaign results, account, delete).

**Getting started takes one screen:** type the business name and tap Start. There's no sign-up: the app signs in anonymously and stays signed in.

Backend: **Firebase Anonymous Authentication and the Realtime Database, nothing else.** No Cloud Functions, no Hosting, no public web pages, so the free Spark plan is enough.

Earlier versions are kept for reference, not built:
- [archive/business-manager/](archive/business-manager/): the previous all-in-one version (customers, expenses, insights, poster and hoarding designer, business templates).
- [archive/storefront-web/](archive/storefront-web/): the storefront page and QR scan counting.
- [archive/customer-app/](archive/customer-app/): the customer-facing app from the first round.

## Privacy and security model

| Requirement | How it's met |
|---|---|
| No sign-up or password | Firebase **anonymous** sign-in, done automatically when the business is created. Firebase keeps the session in the Keychain, so the app opens straight into the business on every launch. |
| Session details | `users/{uid}/session` records when the account was created, when the app was last opened, and the app version, iOS version and device type. It's updated on launch and when the app returns to the foreground (at most every 10 minutes). |
| No data leakage between businesses | Everything lives under `users/{uid}`, and the rules only let the signed-in user with that uid read or write it. Nothing above it is readable, so businesses can't be listed, searched or read by anyone else. |
| Only the genuine app (optional) | Firebase App Check: App Attest on devices, a debug provider in Debug builds. It only blocks anything once you turn on enforcement in the console. |
| No listeners | Every read is a one-shot `getData()`. Writes apply locally at once and are queued on disk while offline, then sync. |
| What becomes public | Nothing. CSV exports leave the phone only when the owner shares them. |

### Data layout

```
users/{uid}/profile          business name and currency
users/{uid}/items/{id}       products and services: name, price, optional cost, kind
users/{uid}/campaigns/{id}   name, channel, investment, startDate, optional endDate, productIds
users/{uid}/sales/{id}       campaignId, productId (optional), productName, unitPrice, quantity,
                             unitCost (optional), date, total   (indexed on campaignId and date)
users/{uid}/session          this iPhone's session details
```

Dates are stored as milliseconds since 1970. A sale keeps its own copy of the product name, price and cost, so editing or deleting a product never changes past results. Deleting a campaign deletes its sales in the same atomic update.

Data written by the previous version (`products`, `expenses`, `customers`, old-shape campaigns and sales) is ignored by this version. To start clean, use Settings → Delete business.

## Project layout

```
LocalPulseBusiness/          iOS app
  App/                       entry point, AppModel (launch/onboarding), Account (anonymous sign-in, session),
                             MerchantSession (state + performance lookups), RootView (tabs), Firebase bootstrap
  Core/                      Styling: theme colours, chart palette, number formatting
  Models/                    Business (profile, products), Campaign (campaign, sale)
  Services/                  Performance (all the maths), RealtimeMerchantStore, DatabaseCoding, CSV export,
                             Debug sample data
  Features/                  Overview, Campaigns (list, detail, editor), Sales (record sale), Products,
                             Settings, Onboarding, Shared (hero, charts, components, sheets)
  Config/                    GoogleService-Info.plist (git-ignored)
LocalPulseBusinessTests/     unit tests (sales, performance, campaigns, CSV), database shape checks,
                             emulator integration test
LocalPulseBusinessUITests/   end-to-end workflow test and a screenshot tour
firebase/                    Realtime Database rules and their tests
project.yml                  XcodeGen spec (the .xcodeproj is generated)
```

## Run the app

```sh
brew install xcodegen        # once
xcodegen generate            # again after adding or removing files
open LocalPulseBusiness.xcodeproj
```

- **Debug builds** offer *Explore with sample data* on the welcome screen. It loads an in-memory café (six products, five campaigns including one that lost money and one that hasn't started) and touches no backend.
- **Debug launch arguments** (Scheme → Run → Arguments):
  - `-LPDemoSeed YES` opens the sample café.
  - `-LPShowWelcome YES` shows the welcome screen even when signed in.
  - `-LPTab overview|campaigns|settings` picks the starting tab.
  - `-LPScreen record|new|campaign` opens Record sale, New campaign or the top campaign from Overview.
- **Debug environment variables** `LP_DATABASE_EMULATOR=127.0.0.1:9000` and `LP_AUTH_EMULATOR=127.0.0.1:9099` point the app at the local emulators instead of your project.
- Set your Apple **Team ID** in `project.yml` (`DEVELOPMENT_TEAM`), or in Xcode under Signing & Capabilities, to run on a device.

## Firebase setup (project `local-business-hub-7542f`)

`firebase/.firebaserc` already points at this project, and the Realtime Database is already created: `local-business-hub-7542f-default-rtdb`, in the US.

1. **Turn on anonymous sign-in.** Firebase console → Authentication → Sign-in method → **Anonymous** → Enable. Without it, Start shows "We couldn't set up your account".
2. **Deploy the database rules** whenever `firebase/database.rules.json` changes. The live database only accepts what its rules allow, so an app with a new data shape is refused until they're deployed. This deploys the rules only (needs `firebase login`):
   ```sh
   cd firebase && npm install
   npm run deploy             # firebase deploy --only database
   ```
3. **Register the iOS app.** In Firebase console → Project settings → Add app → iOS, use bundle ID **`com.localpulse.business`**. Download its `GoogleService-Info.plist` into `LocalPulseBusiness/Config/`, then run `xcodegen generate`.
   - The plist currently in the repo was registered for `com.test.build`. It works for the database while you develop, but App Attest (App Check) needs the real bundle ID.
4. **App Check (optional).** Register the app with **App Attest**, then turn on **enforcement** for Realtime Database and Authentication. For simulator and Debug builds, first add the debug token the app prints to the Xcode console under *Manage debug tokens*, or every request will be refused.

## Tests

```sh
# iOS unit tests and database shape checks
xcodebuild -project LocalPulseBusiness.xcodeproj -scheme LocalPulseBusiness \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro' test

# iOS against the Auth + Database emulators, with the real rules: anonymous sign-in, the full
# lifecycle (profile, product, campaign, sales, cascade delete), another user being refused, and the
# end-to-end UI test (name → Start → new campaign → record sale → "Investment paid back").
# These are skipped without the emulator variables.
(cd firebase && firebase emulators:start --only auth,database --project demo-localpulse) &
TEST_RUNNER_LP_DATABASE_EMULATOR=127.0.0.1:9000 TEST_RUNNER_LP_AUTH_EMULATOR=127.0.0.1:9099 xcodebuild … test

# Screenshot tour of every screen with the sample café (skipped unless set)
TEST_RUNNER_LP_SHOTS_DIR=/tmp/lp-shots xcodebuild … test

# Database rules (needs Java 21 for the emulator: brew install openjdk@21)
cd firebase
npm test                  # owner, another signed-in user, signed out, field and shape checks
```

## Good to know

- **Rules whitelist fields.** `database.rules.json` rejects any field it doesn't list (`"$other": false`). After adding a field to a model, update the rules as well. `DatabaseShapeTests` fails until you do.
- **Empty lists disappear.** The Realtime Database drops empty lists and maps, so the models decode missing collections as empty.
- **Profit needs costs.** Give products a cost (optional) to see profit and a profit-based ROI. Until every sold product has one, ROI is based on revenue and labelled that way.
- **Sale dates.** A sale dated before its campaign's start date still counts towards that campaign, in case it started early. Sales can't be dated in the future.
