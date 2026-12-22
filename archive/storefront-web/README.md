# Archived: storefront web page and QR-code scan tracking

Removed from the app on 2026-12-15. The owner wants the app to run on the Firebase
**Realtime Database only**, with no Cloud Functions and no Blaze plan. The public storefront
page (`/p/{slug}`) and QR scans (`/c/{code}`) needed a server (Cloud Functions + Hosting),
so they were taken out. This copy is kept in case that changes.

- `app/` – SiteEditorView.swift and SitePage.swift (storefront editor, preview, page model)
- `firebase/functions` – the Cloud Functions that published sanitised pages and counted scans
- `firebase/hosting` – static Hosting files
- `firebase/tests/e2e.test.mjs` – end-to-end tests for the above

None of this is built or deployed. Bringing it back also needs the matching database rules
(`site`, `stats`, `campaignStats`, `publicSlug`, `publicCode`) and the app code that used them.
