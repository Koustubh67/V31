# Product Requirements Document (PRD)

**Product Name:** Riberta *(working title — a multi-tenant local business hub & instant storefront app)*  
**Platform:** iOS (iOS 17.0+)  
**Tech Stack:** Swift, SwiftUI, App Clips, WidgetKit, CoreNFC, ActivityKit (Live Activities), SwiftData, Firebase Realtime Database, Firebase Auth, Firebase Cloud Messaging (FCM)  
**Target Approval Strategy:** Single multi-tenant container app + Instant App Clips (100% compliant with Apple App Store Review Guidelines 4.2, 4.2.6, and 4.3).

---

## 1. Executive Summary & App Store Approval Strategy

Instead of publishing separate white-label apps for every business (which Apple rejects under **Guideline 4.2.6 - Commercialized Template Apps**), this product launches as **one unified consumer & merchant iOS app** powered by **iOS App Clips**.

When a customer taps an NFC sticker or scans a QR code at a participating cafe, salon, or clinic, an **App Clip** launches in under 2 seconds—dynamically branded for that specific business—allowing immediate ordering, appointment booking, or loyalty check-in without downloading the full app. Once the user installs the full app, that business is pinned as their active "Home Storefront" with native iOS Live Activities and Home Screen Widgets.

---

## 2. Differentiating Features (High App Store Approval Value)

Apple prioritizes apps that deeply integrate native iOS frameworks rather than acting as repackaged websites. These four features differentiate the product from standard template apps and directly satisfy **Guideline 4.2 (Minimum Functionality)**:

### 2.1 Instant NFC / QR "Storefront Morphing" via iOS App Clips
* **How it works:** Each local business receives a unique App Clip invocation URL (`https://yourapp.com/s/{business_id}`). Tapping an NFC counter tag or scanning a table QR code launches a lightweight (<15 MB) native SwiftUI experience skinned with that business's logo, accent color, and live menu/booking slots.
* **Why it wins:** Customers interact immediately without searching a directory or creating an account first; it feels like a dedicated app for that shop while remaining a single App Store listing.

### 2.2 Lock Screen "Queue & Order Pulse" (ActivityKit Live Activities + Dynamic Island)
* **How it works:** Real-time listeners on Firebase Realtime Database push live status updates directly to the customer's Lock Screen and Dynamic Island (e.g., *"Order #42: Being Prepared • Ready in 6 mins"* or *"Salon Chair #2: 1 person ahead of you"*).
* **Why it wins:** Replaces SMS alerts and paper tokens with a deeply native iOS system experience that Apple reviewers actively favor.

### 2.3 Interactive "Drop & Flash Deal" Home Screen Widgets (WidgetKit)
* **How it works:** Businesses can trigger a 2-hour "Flash Drop" (e.g., *"50% off unsold pastries after 7 PM"* or *"Last-minute 4:00 PM haircut slot open"*). Customers who favorited the business see the live countdown and claim button directly on their iOS Home Screen widget.
* **Why it wins:** Drives repeat foot traffic through passive visibility without spamming push notifications.

### 2.4 "Tap-to-Stamp" Peer-to-Peer NFC / Proximity Loyalty
* **How it works:** Instead of paper punch cards or typing phone numbers at checkout, the business owner's iPhone (in Merchant Mode) and the customer's iPhone exchange a cryptographic one-time token via CoreNFC / MultipeerConnectivity to stamp loyalty cards offline-first, syncing to Firebase once online.
* **Why it wins:** Works in basement cafes or clinics with poor cellular reception while providing a tactile, Apple-native checkout moment.

---

## 3. User Roles & Core Functional Requirements

### 3.1 Customer Experience (iOS App & App Clip)
* **Frictionless Onboarding:** Sign in with Apple or Anonymous Firebase Auth (`Auth.auth().signInAnonymously()`) so users can browse menus, claim offers, and book slots immediately, upgrading to a full account seamlessly later.
* **Dynamic Storefront Engine:**
  * Fetches business theme (`primaryColorHex`, `bannerURL`, `businessCategory`) and enabled modules (`hasMenu`, `hasBookings`, `hasLoyalty`) from Firebase Realtime Database.
  * Automatically adapts navigation tabs based on enabled modules (e.g., a salon hides "Digital Menu" and highlights "Book Appointment"; a cafe highlights "Menu & Order").
* **Digital Menu & Live Availability:**
  * Real-time stock toggles (`isAvailable: Bool`)—when a kitchen marks an item sold out, it greys out instantaneously on all open customer screens via Firebase `.value` observers.
  * Dietary filters, custom modifiers (size, add-ons), and instant table/pickup order placement.
* **Smart Appointment & Queue Booking:**
  * Real-time slot locking using Firebase Transactions (`runTransactionBlock`) so two customers cannot double-book the same barber or doctor slot simultaneously.
  * One-tap "Add to Apple Calendar" (`EventKit`) and Live Activity countdown 30 minutes prior to the appointment.
* **Wallet & Offers:**
  * Native digital loyalty cards with animated stamp progress and redeemable QR vouchers.

### 3.2 Business Owner Experience (Built-in "Merchant Mode" + Web Portal)
* **Dual-Mode Switch:** Business owners log into the same iOS app with their verified merchant account to access a dedicated **Merchant Dashboard** (keeping SaaS billing strictly on a separate web portal to comply with **Guideline 3.1.1**).
* **Live Menu & Flash Offer Control:** Toggle item availability, update estimated wait times, or broadcast a 2-hour Flash Drop in two taps.
* **Live Queue & Order Board:** Kanban-style SwiftUI view (`New` → `In Progress` → `Ready`) that updates Firebase RTDB and triggers customer Live Activities via APNs.
* **Staff & Analytics:** Track daily redemptions, peak booking hours, and repeat customer retention.

---

## 4. Technical Architecture & Firebase Realtime Database Schema

### 4.1 iOS Architecture (Swift / SwiftUI)
* **Pattern:** MVVM with `@Observable` (iOS 17+) and Swift Concurrency (`async/await`).
* **Local Persistence:** `SwiftData` for caching favorite storefronts, offline menus, and pending loyalty stamps.
* **Xcode Project Targets:**
  1. `MainApp` — Full consumer & merchant iOS application.
  2. `StorefrontAppClip` — Lightweight (<15 MB) instant storefront triggered by NFC/QR/Safari Smart App Banner.
  3. `StorefrontWidgets` — `WidgetKit` Home Screen widgets + `ActivityKit` Live Activities.

### 4.2 Firebase Realtime Database JSON Structure
Using Firebase RTDB provides sub-100ms sync for live queue positions, slot locking, and sold-out menu toggles:

```json
{
  "businesses": {
    "biz_101": {
      "ownerUid": "merchant_uid_001",
      "profile": {
        "name": "Roast & Crumb Cafe",
        "category": "cafe",
        "accentColor": "#D97706",
        "logoUrl": "https://cdn.yourapp.com/biz_101/logo.png",
        "modules": {
          "menu": true,
          "bookings": false,
          "loyalty": true
        }
      },
      "menuItems": {
        "item_01": {
          "name": "Iced Hazelnut Latte",
          "price": 220,
          "currency": "INR",
          "inStock": true,
          "category": "Beverages"
        }
      },
      "flashOffers": {
        "offer_01": {
          "title": "Buy 1 Get 1 Croissant",
          "expiresAt": 1797000000,
          "remainingCount": 12
        }
      }
    }
  },
  "bookings": {
    "biz_101": {
      "2026-12-12": {
        "slot_10_00": {
          "status": "booked",
          "userId": "uid_abc",
          "service": "Consultation"
        }
      }
    }
  },
  "liveOrders": {
    "order_991": {
      "businessId": "biz_101",
      "userId": "uid_abc",
      "status": "preparing",
      "etaMinutes": 8,
      "activityPushToken": "apns_live_token_xyz"
    }
  },
  "loyaltyCards": {
    "uid_abc": {
      "biz_101": {
        "stamps": 4,
        "requiredStamps": 6,
        "lastStampedAt": 1796995000
      }
    }
  }
}
```

### 4.3 Security Rules & Concurrency
* **Atomic Transactions:** Use `DatabaseReference.runTransactionBlock` when decrementing `remainingCount` on a Flash Offer or claiming an open booking slot to prevent race conditions.
* **Firebase Security Rules:** Restrict write access under `/businesses/$bizId` strictly to `auth.uid == data.child('ownerUid').val()`, while allowing authenticated/anonymous customers write access only to their own `/liveOrders` and available `/bookings` slots.

---

## 5. App Store Review Compliance Checklist

To maximize first-submission approval odds:

1. **Pre-populate Real Launch Businesses (Guideline 2.1):** Launch with at least 3–5 real local businesses (with valid menus, hours, and photos) rather than dummy "Test Store" or "Lorem ipsum" data.
2. **Sign in with Apple (Guideline 4.8):** Include Sign in with Apple alongside any email/phone authentication option.
3. **In-App Account Deletion (Guideline 5.1.1(v)):** Provide a working "Delete Account & Data" button in Profile Settings that purges the user's Firebase Auth record and personal RTDB nodes.
4. **No In-App SaaS Checkout (Guideline 3.1.1):** Do not include links, buttons, or pricing tables inside the iOS app asking business owners to pay for subscriptions; handle merchant onboarding and billing strictly via your external web dashboard.
5. **Demo Credentials & App Clip URLs in Review Notes:** Provide a pre-configured Merchant test login and a sample App Clip invocation URL in App Store Connect's Review Notes so reviewers can test both customer and merchant flows immediately.

---

## 6. Phased Development Roadmap

| Phase | Scope & Deliverables | Target Timeline |
| :--- | :--- | :--- |
| **Phase 1: Core MVP** | SwiftUI multi-tenant storefront engine, Firebase Auth (Anonymous + Apple), RTDB real-time menu & booking transactions, basic Merchant order/slot board. | Weeks 1–3 |
| **Phase 2: Native Differentiation** | App Clip target (`StorefrontAppClip`) with Associated Domains (`apple-app-site-association`), Live Activities (`ActivityKit`) for order/queue tracking, and FCM push notifications. | Weeks 4–5 |
| **Phase 3: Retention & Polish** | WidgetKit Flash Offer countdown widgets, CoreNFC peer-to-peer loyalty stamping, offline SwiftData caching, and TestFlight beta testing. | Weeks 6–7 |
| **Phase 4: App Store Launch** | Onboard 5 launch businesses, configure App Store Connect metadata/screenshots, submit for review with merchant demo credentials. | Week 8 |