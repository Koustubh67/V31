# Firebase config

`GoogleService-Info.plist` here is the **production** Firebase project `riberta`, registered for
the bundle ID `com.phungthithuha.riberta`. It must contain `DATABASE_URL`. If you download it
again from Firebase console → Project settings → Your apps, replace it here and run
`xcodegen generate`.

- It's committed on purpose: every build, including one from a fresh checkout or Xcode Cloud,
  must include it. These values aren't secret; the database rules protect the data.
- Release builds need it. Without it the app can't sign in or save anything.
- Debug builds without it can still be explored with **Explore with sample data**
  (in-memory, nothing saved).
