# Memlock

**One photo a day. A lifetime of memories.**

Memlock is a native iOS app that helps parents take one photo of their baby every day. It shows the photos as a timeline you can pinch through, and turns each month into a time-lapse. Everything stays on the iPhone: no accounts, no servers, no tracking.

`iOS 18+` · `Swift` · `SwiftUI` · `SwiftData` · `WidgetKit` · `No third-party dependencies`

<p>
  <img src="docs/screenshots/camera.jpg" width="200" alt="Camera-first home screen">
  <img src="docs/screenshots/memories-recap.jpg" width="200" alt="Memories timeline with the monthly recap card">
  <img src="docs/screenshots/months.jpg" width="200" alt="Months view: a calendar of daily photos">
  <img src="docs/screenshots/photo-viewer.jpg" width="200" alt="Photo viewer with the baby's age and Save to Camera Roll">
</p>

---

## Features

**Capture**
- A **camera-first home screen** built on AVFoundation: lens switching (.5× / 1× / 2×), pinch zoom, tap to focus, flash and a self-timer.
- A **ghost overlay** that faintly shows yesterday's photo over the camera, so you can line up the same shot every day.
- An optional **date, time and city stamp** burned into each photo (city name only, never coordinates).
- A **random daily reminder** inside a time window you choose, so it doesn't feel like an alarm.

**Relive**
- A **Photos-style timeline**: pinch to move between Days, Weeks, Months and Years.
- A **zoom transition** into a full-screen viewer, with pinch and double-tap zoom and swipe down to close.
- A **baby profile**: the age shows everywhere ("Day 24 · 3 weeks old").
- A **monthly recap card** with days captured, best streak and a collage.
- A **time-lapse video** made on the device from a month of photos, with crossfades and date and age labels.
- **Save to Camera Roll** from the viewer or a long-press menu.

**Everywhere on iOS**
- **Home Screen widget** (small and medium) with the latest photo, streak and age. **Lock Screen widgets** show the streak.
- A **Control Center button** that opens straight to the camera.
- **Siri and Shortcuts**: "Take today's memory in Memlock".
- **Dark and tinted app icons** and a branded launch screen.

<p>
  <img src="docs/screenshots/widget.jpg" width="420" alt="Home Screen widget showing the latest photo, age and streak">
</p>
<p>
  <img src="docs/screenshots/timelapse.jpg" width="420" alt="Frames from a generated time-lapse: title card, crossfade, labeled photo">
</p>

**Onboarding:** a three-step welcome flow. Each permission explains why it's needed and is asked only when you tap it.

<p>
  <img src="docs/screenshots/welcome.jpg" width="200" alt="Welcome screen">
  <img src="docs/screenshots/baby-profile.jpg" width="200" alt="Baby profile step">
  <img src="docs/screenshots/permissions.jpg" width="200" alt="Permissions step, each with a reason">
</p>

---

## Privacy by design

The app holds photos of children, so privacy shaped the design from the start.

- **Nothing leaves the device.** There's no backend and no analytics, so the App Store privacy label is *Data Not Collected*.
- **No GPS in saved photos.** Re-encoding a photo drops its metadata. Only a city name is kept, and only if the user allows location.
- **Optional Face ID lock.** It also hides photos in the app switcher and removes the photo from the Home Screen widget.
- **Minimal permissions, asked in context.** Photo-library access is *add-only*: Memlock can save to Photos but can never read the library.
- **Reminder text is generic**, so no names or photos appear on the Lock Screen.

---

## Engineering highlights

- **Random daily reminders.** iOS can't repeat a notification at a *random* time. The app schedules one notification per day for 30 days, each at a random minute in the user's window. It tops them up on every launch and removes today's reminder once a photo is saved.
- **Data shared with widgets.** Widgets run in a separate process and can't read the SwiftData store. After each change, the app writes a small JSON snapshot and an 800 px JPEG to an **App Group** container, and the widget timeline refreshes just after midnight.
- **Time-lapse video.** `AVAssetWriter` builds H.264 1080×1440 video at 30 fps from CoreGraphics-drawn frames in pixel buffers. Only two photos are kept in memory at a time, so a full month stays light. Closing the sheet cancels the work.
- **Smooth timeline.** Images are downsampled with ImageIO at the size they're shown, off the main thread, and cached in an `NSCache`. Grouping by day, week, month or year happens in one pass, and the view keeps your place when you pinch to another level.
- **Swift concurrency.** The app target uses main-actor default isolation. Work that must leave the main thread (image processing, video writing, Photos changes) is marked `nonisolated`. A main-actor closure passed to `PHPhotoLibrary.performChanges` would crash at runtime.
- **Ready for CloudKit.** Every model property has a default value and nothing is marked unique, so turning on iCloud sync later is a configuration change, not a migration.

## Tech stack

| Area | Frameworks |
|---|---|
| UI | SwiftUI (iOS 18 zoom navigation transitions, `UIViewRepresentable` for the zoomable photo) |
| Data | SwiftData, with `.externalStorage` for full-size photos |
| Camera | AVFoundation (`AVCaptureSession`, `RotationCoordinator`) |
| Video | AVFoundation (`AVAssetWriter`), AVKit |
| System | WidgetKit, App Intents, Control widgets, UserNotifications, LocalAuthentication, CoreLocation, MapKit reverse geocoding, Photos |

## Project structure

```
Memlock/          App target: App, Camera, Memories, Recap, Services, Views
MemlockWidgets/   Widget extension: Home Screen, Lock Screen, Control Center
Shared/           Code used by both: theme, age formatting, widget snapshot, App Intent
Config/           Info.plists and App Group entitlements
GUIDE.md          Step-by-step build guide explaining every part of the app
```

[GUIDE.md](GUIDE.md) walks through how each feature is built, the decisions behind it, a device test checklist, and App Store release notes.

---

## Running it

**Requirements:** Xcode 26 or newer, and iOS 18 or newer (Simulator or device).

1. Open `Memlock.xcodeproj`.
2. To run on a device, select your own Team under **Signing & Capabilities** for both the **Memlock** and **MemlockWidgets** targets. Then change the bundle identifier and App Group to your own prefix:
   - `com.memlock.app.dev22h6` → your app ID, with `.widgets` for the extension
   - `group.com.memlock.app.dev22h6` in both `Config/*.entitlements` files and in `Shared/WidgetSnapshot.swift`
3. Press **⌘R**.

In the Simulator the camera shows a placeholder, and the shutter produces a sample photo. To fill the timeline, use **Profile → Debug → Add 5 Months of Sample Photos** (Simulator only). The screenshots above use those sample photos.

## Roadmap

- iCloud sync to the user's private iCloud (needs a paid developer account)
- Export all photos
- Yearly time-lapse
- Milestones ("first smile")
