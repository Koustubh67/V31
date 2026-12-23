# Firebase config

One `GoogleService-Info.plist` per build configuration, both from the Firebase project `riberta`.
A build script (in `project.yml`) copies the one for the configuration being built into the app.

| File | Firebase iOS app | Bundle ID | Used by |
|---|---|---|---|
| `Debug/GoogleService-Info.plist` | Riberta Dev | `com.phungthithuha.dev.riberta` | Debug builds: Simulator, tests, the promo video and screenshots |
| `Release/GoogleService-Info.plist` | (the App Store app) | `com.phungthithuha.riberta` | Release builds: every Archive, App Store and TestFlight |

- Each file's `BUNDLE_ID` must equal its configuration's bundle ID, and each must contain `DATABASE_URL`.
  Check with `/usr/libexec/PlistBuddy -c 'Print :BUNDLE_ID' Config/Release/GoogleService-Info.plist`.
- To download one again: Firebase console → Project settings → Your apps, or
  `firebase apps:sdkconfig IOS <app ID> --project riberta -o Config/<Debug|Release>/GoogleService-Info.plist`.
- They're committed on purpose: every build, including one from a fresh checkout or Xcode Cloud,
  must include them. These values aren't secret; the database rules protect the data.
- A build stops with "error: …/GoogleService-Info.plist is missing" if the file isn't there.
- Both apps share the project's Auth users and database. Debug builds started with `-RBOffline YES`
  (the video and screenshot schemes) don't use Firebase at all.
