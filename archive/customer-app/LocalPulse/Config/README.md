# Firebase config

Put the `GoogleService-Info.plist` downloaded from your Firebase project here, then run
`xcodegen generate` again so it's added to the app target.

- Debug builds without this file run on built-in demo data.
- Release builds require it.
- It's listed in `.gitignore`. The values aren't secret, but keeping them out of the repo is tidier.
