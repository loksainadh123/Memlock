# Memlock: Build Guide

A daily-photo memory app for iPhone. SwiftUI + SwiftData, iOS 18+, all data on-device.

The project in this folder builds and runs as-is. This guide explains what each piece does, in the order you'd build it, so you can learn it and change it.

---

## 1. What you need

| Item | Status | Notes |
|---|---|---|
| Mac with Xcode 26 | ✅ you have it | Xcode 26.6 confirmed |
| iPhone running iOS 18 or newer | ✅ you have it | The camera, Face ID and real notifications only work on a device |
| USB cable (or same Wi-Fi for wireless debugging) | — | The first run must be over the cable |
| Free Apple ID signed into Xcode | needed now | Xcode → Settings → Accounts → **+** → Apple ID. Enough to run on your own phone |
| Apple Developer Program ($99/yr) | later | Needed for TestFlight, the App Store and iCloud sync (v2). With a free account, apps on your phone expire after 7 days. Just run again from Xcode |
| Privacy policy web page | before release | Required by the App Store, even for apps that collect nothing |

**Frameworks used (all built into iOS, no third-party code):**
SwiftUI (UI) · SwiftData (database) · AVFoundation (custom camera, time-lapse video) · PhotosUI (library picker) · Photos (Save to Camera Roll) · WidgetKit + App Intents (widgets, Control Center, Siri) · UserNotifications (reminders) · LocalAuthentication (Face ID) · CoreLocation + MapKit (city name) · ImageIO (photo dates).

**Permissions the app asks for:**

| Permission | Info.plist key | When it's asked |
|---|---|---|
| Camera | `NSCameraUsageDescription` | First time you tap **Allow Camera** on the camera screen |
| Face ID | `NSFaceIDUsageDescription` | First time you turn on the app lock |
| Location | `NSLocationWhenInUseUsageDescription` | Once the camera works, if the photo stamp is on |
| Notifications | none (runtime prompt) | When you turn on daily reminders |
| Photo library (add only) | `NSPhotoLibraryAddUsageDescription` | First time you tap **Save to Camera Roll** or **Save Video**. Importing with `PhotosPicker` needs no permission |

The usage strings are already set in the target's build settings (Target → Info tab shows them).

---

## 2. Run it on your iPhone (first time)

1. Double-click **Memlock.xcodeproj**.
2. Select the **Memlock** target → **Signing & Capabilities** (then do the same for **MemlockWidgets**):
   - **Team**: pick your Apple ID ("Personal Team").
   - **Bundle Identifier**: change `com.memlock.app.dev22h6` to something unique, for example `com.<yourlastname>.memlock`. The widget's must be the app's plus `.widgets`.
   - **App Group**: change `group.com.memlock.app.dev22h6` to `group.<your bundle id>` in both `Config/*.entitlements` files and in `Shared/WidgetSnapshot.swift`.
3. Plug in your iPhone. On the phone, tap **Trust**.
4. Turn on **Developer Mode** on the phone: Settings → Privacy & Security → Developer Mode → On (the phone restarts).
5. In Xcode's toolbar, pick your iPhone as the run destination and press **⌘R**.
6. The first time, iOS blocks the app: on the phone go to Settings → General → VPN & Device Management → your Apple ID → **Trust**. Then run again.

To try it without the phone, pick any iPhone simulator. The iOS 26 Simulator shows a placeholder camera (gray preview). Use the **+** in Memories to add real-looking photos, or Profile → Debug → **Add 5 Months of Sample Photos**.

---

## 3. Architecture

Plain **SwiftUI + SwiftData**, with a few small service types. For an app this size, a full MVVM layer would add files without adding clarity. SwiftData's `@Query` already acts as the view model for lists.

```
Memlock/
├── App/
│   ├── MemlockApp.swift      App entry point, creates the database
│   ├── AppDelegate.swift     Receives notification taps
│   ├── AppRouter.swift       Tells the UI "open the camera now"
│   └── MemlockShortcuts.swift  Siri / Shortcuts phrases
├── Models/
│   └── Memory.swift          The one data type: photo + caption + date
├── Services/
│   ├── ImageProcessor.swift  Resize, draw the date stamp, compress, strip GPS, read photo dates
│   ├── LocationService.swift Which city you're in, for the stamp (city name only)
│   ├── ReminderScheduler.swift  Random daily notifications
│   ├── AppLock.swift         Face ID lock
│   ├── BabyProfile.swift     Baby's name, birthday and photo
│   ├── WidgetSync.swift      Writes the streak + latest photo for the widgets
│   ├── TimelapseMaker.swift  Builds the time-lapse MP4 (AVAssetWriter)
│   ├── Prefs.swift           Setting keys (UserDefaults)
│   └── SampleData.swift      Simulator-only: 5 months of fake photos for testing
├── Camera/
│   ├── CaptureService.swift  AVFoundation session: lenses, zoom, focus, flash, capture
│   ├── CameraModel.swift     Camera state for the UI: permission, timer, flash, zoom
│   ├── CameraPreview.swift   Live preview + tap-to-focus, pinch, double-tap to flip
│   └── CameraScreen.swift    The camera tab (the app opens here)
├── Memories/
│   ├── MemoriesScreen.swift  Timeline with pinch between Days / Weeks / Months / Years
│   ├── MemoryGrouping.swift  Groups memories by day, week, month or year
│   ├── MemoryGroupViews.swift  How each zoom level is drawn
│   ├── MemoryImage.swift     Fast thumbnails (downsampling + cache)
│   ├── ZoomablePhoto.swift   Pinch / double-tap zoom inside the photo viewer
│   └── MemoryPagerView.swift Swipe through photos, edit caption, share, delete
├── Recap/
│   ├── MonthRecap.swift      Last month's numbers: days captured, best streak
│   ├── MonthlyRecapCard.swift  The recap card at the top of Memories
│   └── TimelapseView.swift   Makes, plays and shares the time-lapse
├── Views/
│   ├── RootView.swift        Lock screen vs. welcome vs. app; memlock:// links
│   ├── OnboardingView.swift  Welcome flow: intro, baby, permissions
│   ├── BabyProfileViews.swift  Baby card + editor
│   ├── MainView.swift        The three tabs + custom tab bar
│   ├── ReviewView.swift      After a shot: preview + caption + Save
│   └── ProfileScreen.swift   Streak stats, reminders, lock, privacy, debug tools
├── PrivacyInfo.xcprivacy     Apple privacy manifest (required for the App Store)
└── Assets.xcassets           App icon (light, dark, tinted), launch screen, accent color

Shared/                       Used by both the app and the widgets
├── Theme.swift               Pastel green colors (light + dark), fonts, buttons, cards
├── BabyAge.swift             "Day 24 · 3 weeks old"
├── WidgetSnapshot.swift      The small file the app writes and the widgets read
└── OpenCameraIntent.swift    "Take Today's Memory" action (Siri, Control Center)

MemlockWidgets/               The widget extension
├── MemlockWidgetsBundle.swift  Lists the widgets
├── MemlockProvider.swift     Reads the snapshot, refreshes at midnight
├── TodayWidget.swift         Home Screen: photo + streak (small, medium)
├── StreakWidget.swift        Lock Screen: streak (circle, rectangle, inline)
└── OpenCameraControl.swift   Control Center button

Config/                       Info.plists (launch screen, URL scheme) and App Group entitlements
```

**How data flows:** Camera/Library → `PhotoDraft` → `ReviewView` → `ImageProcessor` → `Memory` saved in SwiftData → `@Query` in `MemoriesScreen` updates the timeline automatically.

**Restyling later:** every color, font and button style lives in `Shared/Theme.swift`. Change a value there and the whole app follows. Services and the model don't touch UI, so screens can be redesigned without touching storage, reminders or the lock.

---

## 4. Build plan, step by step

Each step is something you can run and see. If you want to learn by rebuilding it yourself, create a fresh project and add the files in this order.

### Step 1: Project setup
New Project → iOS → App → Interface: SwiftUI, Storage: **None** (we add SwiftData by hand so you see how it works). Set the deployment target to iOS 18.0 and add the privacy strings from section 1.

### Step 2: Data model (`Models/Memory.swift`)
One `@Model` class with `createdAt`, `caption`, `imageData`, `thumbnailData`.
- `@Attribute(.externalStorage)` keeps big photos as separate files, so the database stays fast.
- Every property has a default value and nothing is `unique`. Those are CloudKit's rules, so iCloud sync in v2 is a configuration change, not a rewrite.
- `MemlockApp.swift` → `.modelContainer(for: Memory.self)` creates the database on first launch.

### Step 3: Camera (`Camera/`, `Views/MainView.swift`)
The app opens straight to the camera tab, like Snapchat. It's a custom AVFoundation camera split into layers:
- `CaptureService` owns the `AVCaptureSession` and runs it on its own background queue, so the UI never stutters. It picks the best lens (triple/dual-wide on the back, TrueDepth on the front), keeps photos upright with `RotationCoordinator`, and mirrors selfies so they match the preview.
- `CameraModel` is what the screen reads: permission state, flash, self-timer (off/3s/10s), zoom. It remembers the last-used camera.
- `CameraPreview` wraps the preview layer and adds tap-to-focus, pinch to zoom and double-tap to flip.
- `CameraScreen` draws the pastel UI: timer and flash on top, `.5 / 1 / 2` zoom stops, and a sage bottom panel with the latest photo, the shutter and the flip button.

Before the system permission prompt, a friendly card explains why the camera is needed. If access is denied, it offers **Open Settings**. The camera turns off when you leave the tab or the app, and while you review a shot.

> In the Simulator there is no camera, so the screen shows a placeholder and the shutter produces a sample photo.

### Step 4: Review + Save (`Views/ReviewView.swift`, `Services/ImageProcessor.swift`)
After a shot, a full-screen review shows the photo, an optional caption (max 280 characters) and **Save memory**. **Retake** goes back to the camera.
On Save, `ImageProcessor`:
1. shrinks the photo to 2048 px (full) and 400 px (thumbnail), off the main thread
2. draws the **date stamp** onto the full photo, bottom-right: `MM-DD-YYYY  HH:mm` (24-hour), with the city underneath. The thumbnail stays clean.
3. re-encodes as JPEG, which **drops all metadata, including GPS coordinates**

The review screen shows the stamp exactly as it will be saved. The stamp can be turned off in **Profile → Photo Stamp**. Photos already saved never change.

**Where the city comes from:** `LocationService` asks for "While Using" location once the camera works (only if the stamp is on). While the camera is open it follows a rough (~1 km) position and turns it into "City, State" with Apple's reverse geocoding. Only that city name is saved (`Memory.placeName`), never coordinates. If location is off, the stamp shows just the date and time. Imported photos use the city from their own GPS data, under the same rule.

Then the `Memory` is inserted and saved. Saving today also cancels today's reminder.

Library imports (the **+** in Memories) use the same screen, plus a date picker pre-filled from the photo's EXIF date, so older photos land on the right day.

### Step 5: Memories (`Memories/`)
`@Query(sort: \Memory.createdAt, order: .reverse)` fetches everything, newest first. Like the Photos app, **pinch** to switch how it's grouped (or tap the picker at the top):
- **Days:** large cards with caption and time
- **Weeks:** a 7-day strip per week
- **Months:** a calendar grid, with empty pastel slots for days you missed
- **Years:** one tile per month

Pinching out zooms into whatever period is on screen, and tapping a month or day jumps straight to it. `MemoryGrouping` does the grouping in one pass. `MemoryImage` keeps scrolling smooth by shrinking photos off the main thread and caching them.

Tap a photo to open `MemoryPagerView`: swipe between memories, edit the caption, share or delete. Long-press a card to delete from the timeline.

### Step 6: Random daily reminder (`Services/ReminderScheduler.swift`)
iOS can't do "random time, every day" in one request, so:
- It schedules **one notification per day for the next 30 days**, each at a random minute inside your window (default 9 AM–8 PM). iOS allows 64 pending.
- Each time the app opens, it **tops up** missing days, keeping existing times.
- Changing the window **reschedules everything**.
- Saving a photo today **removes today's reminder**.
- Notification text is generic on purpose (no names or photos on the lock screen).

Tapping a reminder → `AppDelegate` sets `AppRouter.openCameraRequested` → the app switches to the camera tab.

> **Gotcha we hit:** the notification delegate methods must run on the **main actor**. Marking them `nonisolated` compiles fine but crashes when a notification is tapped, because UIKit insists its completion handler is called on the main thread. That's why `AppDelegate.swift` uses `@MainActor` plus a `@preconcurrency` conformance.

Permission is asked **only when the user turns reminders on** (Memories empty state or Profile). Apple prefers that to asking at launch.

> If the user doesn't open the app for 30 days, reminders stop. That's acceptable for v1. Opening the app once restarts them.

### Step 7: App lock (`Services/AppLock.swift`, `Views/RootView.swift`)
Optional, off by default. Turning it on requires a Face ID check first. While it's on:
- The app locks whenever it goes to the background, and its content is removed from the screen (which also closes any open sheet).
- A cover hides photos in the app switcher.
- Face ID is prompted automatically when you return, with the device passcode as a fallback. If you cancel, it does **not** prompt again until you tap Unlock (avoids an endless loop).

### Step 8: Profile (`Views/ProfileScreen.swift`)
Your day streak, total memories and days captured, then the reminder toggle and window, the lock toggle, and a plain-language privacy note. In **Debug builds only** there's a **Debug** section: "Send Test Reminder in 10 Seconds", plus how many reminders are scheduled and when the next one fires. In the Simulator it also has **Add 5 Months of Sample Photos**, for trying the pinch levels.

### Step 9: Welcome flow and baby profile (`Views/OnboardingView.swift`, `Services/BabyProfile.swift`)
The first launch shows three short screens: what Memlock does, the baby's name, birthday and photo (or **Skip for now**), and the permissions. Each permission has its own row saying *why* it's needed, and nothing is asked until you tap that row. Apple likes that, and people say yes more often. Finishing sets `Prefs.hasCompletedOnboarding`.

The baby's name and birthday live in UserDefaults, and the photo is a file in Application Support with complete file protection. With a birthday set, the age shows everywhere: "Day 24 · 3 weeks old" on day headers, "4 months old" on weeks and months, a leaf label in the photo viewer, and in the widgets. Edit it from the card at the top of **Profile**.

### Step 10: Polish (`Memories/ZoomablePhoto.swift`, `Camera/CameraScreen.swift`)
- Tapping a photo **zooms it open** from its card (iOS 18 `.navigationTransition(.zoom)`). Swipe down to close and it shrinks back into place.
- In the viewer, **pinch or double-tap** to zoom up to 4×. A `UIScrollView` does the zooming, so it feels like Photos.
- After **Save memory**, the photo **flies into the thumbnail** next to the shutter.
- **Ghost overlay:** the dashed-squares button under the timer shows the last photo at 30% over the camera, so you can line up the same pose and angle every day. That makes the time-lapse look much better.
- **Icons and launch screen:** the app icon has dark and tinted versions, and a cream launch screen with the wordmark replaces the white flash.

### Step 11: Widgets, Control Center and Siri (`MemlockWidgets/`, `Shared/`)
Widgets run in a separate process and can't read the app's database. So, whenever photos change, `WidgetSync` writes a tiny `widget.json` (streak, baby name, birthday) plus an 800 px copy of the latest photo into a shared **App Group** folder (`group.com.memlock.app.dev22h6`). The widgets read only that and refresh just after midnight.
- **Home Screen** (small, medium): latest photo, "Today ✓" or "Today's memory", the streak, and the baby's age. Tapping it opens `memlock://camera`.
- **Lock Screen** (circle, rectangle, inline): the streak and whether today is done. No photos.
- **Control Center button** "Memlock Camera" (also works on the Lock Screen and the Action button).
- **Siri / Shortcuts:** "Take today's memory in Memlock", "Open Memlock camera".

**Privacy:** with **Lock with Face ID** on, the Home Screen widget hides the photo and shows only the streak.

### Step 12: Monthly recap and time-lapse (`Recap/`, `Services/TimelapseMaker.swift`)
For the first 14 days of a month, Memories shows a **recap card** for last month: four photos spread across it, days captured, best streak and the baby's age. **×** hides it for that month. Every month in the Months view also has a **▶** button.

`TimelapseMaker` builds the video on the phone with `AVAssetWriter`: a cream title card (month + "Leo · 2 weeks old"), then one photo per day with a 0.2 s crossfade, each labeled with its date and age. The format is 1080×1440 H.264 at 30 fps, about 17 seconds for a full month. It plays on a loop, and **Share or Save Video** opens the share sheet. Saving to Photos asks for "add only" access the first time. The file stays in the app's temporary folder until you share it.

---

## 5. Test checklist (on your iPhone)

- [ ] Open the app → it starts **on the camera** → allow camera → the live preview fills the screen
- [ ] Shoot with the back camera → **Save memory** → "Saved to Memories" toast, and the pill changes to "Today's memory saved"
- [ ] Flip to the front camera (button or double-tap) → the saved selfie is mirrored like the preview
- [ ] Tap **.5** and **2**, then pinch → the lens and zoom change smoothly. Tap the screen → it focuses there
- [ ] Flash **On** in a dark room → the flash fires. Self-timer **3s** → countdown, then the shot
- [ ] Take a photo with the phone sideways → it's upright in Memories
- [ ] Allow location → take a photo → the stamp shows `MM-DD-YYYY  HH:mm` and your city, and the photo screen shows the city next to the time
- [ ] Settings → Memlock → Location → Never → take a photo → the stamp shows only the date and time
- [ ] Profile → turn off **Date & time stamp** → the next photo has no stamp, and older photos keep theirs
- [ ] Deny camera access (Settings → Memlock → Camera off) → the camera tab shows the card with **Open Settings**
- [ ] Memories → **+** with an old photo → the date picker shows its original date → it lands on that day
- [ ] Pinch in Memories → Days → Weeks → Months → Years, and back. Tap a month or day → it jumps there
- [ ] Open a memory → swipe between photos → edit the caption → go back → the change is kept
- [ ] Delete from the photo screen and by long-pressing a card
- [ ] Profile → Daily reminder on → Debug shows ~29–30 scheduled reminders
- [ ] Debug → **Send Test Reminder** → lock the phone → tap the notification → Memlock opens **straight to the camera**
- [ ] Turn on **Lock with Face ID** → swipe home → reopen → Face ID prompt → cancel → tap **Unlock** works
- [ ] With the lock on, swipe up to the app switcher. The photos are hidden.
- [ ] Force-quit and reopen. Everything is still there.
- [ ] Delete and reinstall → the welcome flow appears → add a name and birthday → each permission row asks only when tapped
- [ ] Memories day headers show "Day N · X weeks old". Edit the baby from Profile and the ages update
- [ ] Tap a photo → it zooms open → double-tap zooms in → swipe down closes it back into the card
- [ ] Save a photo → it flies into the thumbnail
- [ ] Camera → dashed-squares button → yesterday's photo appears faintly over the camera
- [ ] Long-press the Home Screen → **+** → Memlock → add the medium widget → it shows the latest photo and streak → tap it opens the camera
- [ ] Add the Lock Screen streak widget and the **Memlock Camera** Control Center button
- [ ] Turn on Face ID lock → the Home Screen widget hides the photo
- [ ] Say "Take today's memory in Memlock" → the camera opens
- [ ] Memories → recap card (first two weeks of a month) → **Play Time-lapse** → video plays → **Share or Save Video** → Save Video
- [ ] Dark mode → the icon turns dark; long-press Home Screen → Customize → Tinted → the icon tints

---

## 6. Roadmap after the MVP

**iCloud sync (v2, needs the paid account)**
1. Target → Signing & Capabilities → **+ iCloud** → check CloudKit → add a container `iCloud.<your bundle id>`.
2. **+ Background Modes** → check Remote notifications.
3. In `MemlockApp.swift` replace `.modelContainer(for: Memory.self)` with a container built from `ModelConfiguration(cloudKitDatabase: .private("iCloud.<your bundle id>"))`.
4. Test with two devices on the same Apple ID. Data goes to the **user's own private iCloud**, which you can't see. Privacy-wise, that's the right choice for photos of children.

Until then, photos are still included in the phone's normal iCloud/Finder **device backup**, so a lost phone restored from backup keeps them.

**Profiles (when you want them)**
Add `@Model final class Person { var name = ""; var memories: [Memory]? = [] }` and an optional `var person: Person?` on `Memory`. Because the new property is optional, SwiftData migrates existing data automatically. Existing photos just have no person until you assign one.

**Other ideas:** export all photos as a zip · yearly time-lapse · milestones ("first smile") with their own badges · background music in the time-lapse.

**Free account limits:** the free Apple ID signing lasts 7 days, so reinstall from Xcode each week. App Groups, widgets, Control Center and Siri all work with it.

---

## 7. Before publishing to the App Store

**Accounts and setup**
- Enroll in the Apple Developer Program. Create the app in **App Store Connect** with your final bundle ID.
- Add a real **app icon** (1024×1024 PNG in `Assets.xcassets/AppIcon`).
- Remove nothing for Debug: the Debug section is compiled out of Release builds automatically.
- Consider Target → Signing & Capabilities → **+ Data Protection** → *Complete*. Files are then encrypted whenever the phone is locked.

**Privacy (the important part for a children's-photo app)**
- **App Privacy labels:** as built, Memlock sends nothing to you or anyone, so the answer is **"Data Not Collected."** (Apple only counts data that leaves the device to you or third parties.) If you later add analytics, crash reporting, or your own server, this changes. iCloud sync to the *user's own* private iCloud does not count as collection.
- **Privacy manifest:** `PrivacyInfo.xcprivacy` is included and declares the one "required reason" API we use (UserDefaults, reason CA92.1). If you add third-party SDKs, each needs its own manifest.
- **Privacy policy URL:** required. Say plainly that photos and captions stay on the device (or the user's iCloud), nothing is collected, and there are no ads or tracking.
- **Purpose strings** must explain exactly why. The current ones do (camera, Face ID, location, and "add only" photo library for saving a time-lapse). Vague text like "needs camera" gets rejected.
- **Widgets** show the latest photo on the Home Screen. It's hidden while Face ID lock is on. Mention that in the privacy policy.
- **Encryption export:** `ITSAppUsesNonExemptEncryption = NO` is already set, since the app only uses Apple's built-in encryption. That skips a compliance question on every upload.

**Children-specific guidelines**
- **Don't put Memlock in the Kids Category.** The app is used *by parents*, not children. The Kids Category (guideline 1.3) adds strict rules: no third-party analytics or ads, parental gates on links, and more. List it under **Lifestyle** or **Photo & Video**.
- **Age rating:** answer the questionnaire honestly. With no user-generated sharing, chat or web access, it will likely be **4+**.
- **Guideline 5.1.1 (data collection):** ask for permissions only when needed (done), and the app must still work if the user denies them (it does: library import works without the camera, and reminders are optional).
- **No sign-in required.** If you ever add accounts, Apple requires an in-app "delete account" option (5.1.1(v)).
- **Marketing screenshots:** don't use photos of real children without the parents' written consent. Stock or illustrated images are safer.
- **Review notes:** tell the reviewer the app needs a camera, works without an account, and how to see the reminder (the Debug button isn't in Release, so say "reminders arrive at a random time between 9 AM and 8 PM").

**Shipping steps**
1. Product → Archive → Distribute App → App Store Connect → Upload.
2. Test via **TestFlight** on your phone (and with a few parents) for at least a week of real reminders.
3. Fill in the App Store listing, privacy labels, age rating and screenshots, then Submit for Review.
