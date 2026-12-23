# Riberta: video steps (max 1 minute)

Record with the **Debug** folder only. The **Riberta Showcase** scheme opens a sample bakery in San Francisco ("Golden Crust Bakery", English, five designs) in dark mode, the same look as the App Store screenshots. It skips the introduction and the company page, runs without the internet, and saves nothing, so there's nothing to set up in the app.

## Setup (about 5 minutes, once)

1. Open `Debug/Riberta.xcodeproj` in Xcode 26 or later. Wait for the Swift packages (Firebase) to finish downloading.
2. Top bar: pick the **Riberta Showcase** scheme and an **iPhone 17 Pro Max** simulator (6.9", the App Store size; an iPhone 16 Pro Max works too).
3. Press **Run** (⌘R). The splash shows for about 3 seconds, then **Create** opens on Golden Crust Bakery.
4. Optional, to match the screenshots: in Terminal, `xcrun simctl status_bar booted override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3`.
5. Keep dark mode for the whole video: the scheme sets it, so don't change **Brand → Appearance**.

To start again from the five sample designs, press **Run** again: nothing you do in the showcase is kept.

## Record

- Simulator: **File → Record Screen** (⌥⌘R) to start, the same again to stop. It saves an `.mov` to the Desktop.
- Record each shot as its own clip, then join them in any editor. Tap slowly and pause 1 second after each change.
- In the editor, drag to move, and hold ⌥ (Option) while dragging to pinch or rotate.

## Shot list (60 s)

| Time | Scheme | Shot | Caption |
|---|---|---|---|
| 0–6 s | Showcase | **Create**: hold on "Golden Crust Bakery", then scroll slowly down to **Templates** and back up | Posters and posts for your shop |
| 6–14 s | Showcase | Under **Templates**, tap **Sale & offers**. Tap the size chips **Post**, **Portrait**, **Story** and **Banner** in turn: every template lays itself out again. Tap **Portrait**, then **Mega sale** | Every template, in five sizes |
| 14–28 s | Showcase | In the editor, tap the headline **MEGA SALE**, tap **Font** and pick **Futura**, then **Colour** and pick a colour. Tap the headline again, type `CAKE SALE`, tap **Done**. Drag the **50%** badge a little | Change anything with a tap |
| 28–38 s | Showcase | Tap **Ask AI**, type `Weekend sale on cakes`, tap **Get ideas**, then **Add** on the first idea | Ask AI for headlines |
| 38–48 s | Showcase | Tap **Share**: hold on the options. Tap **Write a caption with AI**, **Get ideas**, hold, then **Close** and **Done** | Share it, save it or print it |
| 48–56 s | Showcase | Tap **Close** (˅) at the top left. On **Create**, tap **All festivals**, then **Valentine's Day**; tap **Story** | A design for every festival and holiday |
| 56–60 s | Showcase | Tap **My designs**: the cake sale is first | Riberta |

Optional onboarding shot: the **Riberta Fresh start** scheme opens on the three introduction screens (tap **Next**, **Next**, **Get started**), then **Set up your shop**. Type `Golden Crust Bakery` and tap **Start**: an empty shop opens, kept in memory only. Switch back to **Riberta Showcase** and press **Run** again afterwards.

## Export

- Promo video: 60 s max, 1080×1920 or the simulator's native size, H.264 `.mp4`.
- App Store app preview: use 0–28 s (it must be 15–30 s) at 886×1920 (6.9" portrait), with no device frame and no music rights issues.
- Show only real app screens; captions go above or below them.
