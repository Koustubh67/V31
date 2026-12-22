# Firebase config

Put the `GoogleService-Info.plist` from your Firebase project here, then run
`xcodegen generate` again so it's added to the app target. It must contain `DATABASE_URL`
(download it after creating the Realtime Database). Anonymous sign-in must be turned on in
Firebase console → Authentication → Sign-in method.

- Debug builds without this file can still be explored with **Explore with sample data**
  (in-memory, nothing saved).
- Release builds need it.
- It's in `.gitignore`. The values aren't secret, but keeping them out of the repo is tidier.
