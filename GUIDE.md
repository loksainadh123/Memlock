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
SwiftUI (UI) · SwiftData (database) · PhotosUI (library picker) · UIKit `UIImagePickerController` (camera) · AVFoundation (camera permission) · UserNotifications (reminders) · LocalAuthentication (Face ID) · ImageIO (photo dates).

**Permissions the app asks for:**

| Permission | Info.plist key | When it's asked |
|---|---|---|
| Camera | `NSCameraUsageDescription` | First time you tap **Take a Photo** |
| Face ID | `NSFaceIDUsageDescription` | First time you turn on the app lock |
| Notifications | none (runtime prompt) | When you turn on daily reminders |
| Photo library | **not needed** | `PhotosPicker` runs outside the app, so no prompt |

The two usage strings are already set in the target's build settings (Target → Info tab shows them).

---

## 2. Run it on your iPhone (first time)

1. Double-click **Memlock.xcodeproj**.
2. Select the **Memlock** target → **Signing & Capabilities**:
   - **Team**: pick your Apple ID ("Personal Team").
   - **Bundle Identifier**: change `com.yourname.memlock` to something unique, for example `com.<yourlastname>.memlock`.
3. Plug in your iPhone. On the phone, tap **Trust**.
4. Turn on **Developer Mode** on the phone: Settings → Privacy & Security → Developer Mode → On (the phone restarts).
5. In Xcode's toolbar, pick your iPhone as the run destination and press **⌘R**.
6. The first time, iOS blocks the app: on the phone go to Settings → General → VPN & Device Management → your Apple ID → **Trust**. Then run again.

To try it without the phone, pick any iPhone simulator. The iOS 26 Simulator shows a placeholder camera (gray preview). Use **Add from Library** (top-right) to add real-looking photos.

---

## 3. Architecture

Plain **SwiftUI + SwiftData**, with a few small service types. For an app this size, a full MVVM layer would add files without adding clarity. SwiftData's `@Query` already acts as the view model for lists.

```
Memlock/
├── App/
│   ├── MemlockApp.swift      App entry point, creates the database
│   ├── AppDelegate.swift     Receives notification taps
│   └── AppRouter.swift       Tells the UI "open the camera now"
├── Models/
│   └── Memory.swift          The one data type: photo + caption + date
├── Services/
│   ├── ImageProcessor.swift  Resize, compress, strip location, read photo dates
│   ├── ReminderScheduler.swift  Random daily notifications
│   ├── AppLock.swift         Face ID lock
│   └── Prefs.swift           Setting keys (UserDefaults)
├── Views/
│   ├── RootView.swift        Lock screen vs. app; foreground/background handling
│   ├── MemoriesView.swift    Timeline (main screen)
│   ├── CameraPicker.swift    Camera + camera permission
│   ├── CaptionView.swift     Preview + caption + Save
│   ├── MemoryDetailView.swift  Full photo, edit caption, share, delete
│   └── SettingsView.swift    Reminders, lock, privacy note, debug tools
├── PrivacyInfo.xcprivacy     Apple privacy manifest (required for the App Store)
└── Assets.xcassets           App icon + accent color
```

**How data flows:** Camera/Library → `PhotoDraft` → `CaptionView` → `ImageProcessor` → `Memory` saved in SwiftData → `@Query` in `MemoriesView` updates the timeline automatically.

**Restyling later:** all visual choices live in `Views/`. Services and the model don't touch UI, so you can rebuild every screen from your designs without touching storage, reminders or the lock.

---

## 4. Build plan, step by step

Each step is something you can run and see. If you want to learn by rebuilding it yourself, create a fresh project and add the files in this order.

### Step 1: Project setup
New Project → iOS → App → Interface: SwiftUI, Storage: **None** (we add SwiftData by hand so you see how it works). Set the deployment target to iOS 18.0 and add the two privacy strings from section 1.

### Step 2: Data model (`Models/Memory.swift`)
One `@Model` class with `createdAt`, `caption`, `imageData`, `thumbnailData`.
- `@Attribute(.externalStorage)` keeps big photos as separate files, so the database stays fast.
- Every property has a default value and nothing is `unique`. Those are CloudKit's rules, so iCloud sync in v2 is a configuration change, not a rewrite.
- `MemlockApp.swift` → `.modelContainer(for: Memory.self)` creates the database on first launch.

### Step 3: Camera (`Views/CameraPicker.swift`)
Wraps Apple's built-in camera (`UIImagePickerController`) for SwiftUI. You get front/back switching, flash, focus and correct rotation for free. `CameraPermission.request()` asks for access and returns `false` if denied. The timeline then shows an alert with an **Open Settings** button.

> **Why not a custom camera yet?** A custom AVFoundation camera is about 250 lines of careful code (sessions, rotation, interruptions). When your designs are ready, replace this one file. It only has to return a `UIImage`.

### Step 4: Caption + Save (`Views/CaptionView.swift`, `Services/ImageProcessor.swift`)
After the camera closes, a sheet shows the photo, an optional caption (max 280 characters) and Save.
On Save, `ImageProcessor`:
1. shrinks the photo to 2048 px (full) and 400 px (thumbnail), off the main thread
2. re-encodes as JPEG, which **drops all metadata, including GPS location**

Then the `Memory` is inserted and saved. Saving today also cancels today's reminder.

Library imports use the same sheet, plus a date picker pre-filled from the photo's EXIF date, so older photos land on the right day.

### Step 5: Timeline (`Views/MemoriesView.swift`)
`@Query(sort: \Memory.createdAt, order: .reverse)` fetches everything, newest first. The view groups it into day sections ("Today", "Yesterday", then full dates). Swipe a row to delete, or tap it for `MemoryDetailView` (full photo, editable caption, share, delete with confirmation).

### Step 6: Random daily reminder (`Services/ReminderScheduler.swift`)
iOS can't do "random time, every day" in one request, so:
- It schedules **one notification per day for the next 30 days**, each at a random minute inside your window (default 9 AM–8 PM). iOS allows 64 pending.
- Each time the app opens, it **tops up** missing days, keeping existing times.
- Changing the window **reschedules everything**.
- Saving a photo today **removes today's reminder**.
- Notification text is generic on purpose (no names or photos on the lock screen).

Tapping a reminder → `AppDelegate` sets `AppRouter.openCameraRequested` → the timeline opens the camera.

> **Gotcha we hit:** the notification delegate methods must run on the **main actor**. Marking them `nonisolated` compiles fine but crashes when a notification is tapped, because UIKit insists its completion handler is called on the main thread. That's why `AppDelegate.swift` uses `@MainActor` plus a `@preconcurrency` conformance.

Permission is asked **only when the user turns reminders on** (empty-state button or Settings). Apple prefers that to asking at launch.

> If the user doesn't open the app for 30 days, reminders stop. That's acceptable for v1. Opening the app once restarts them.

### Step 7: App lock (`Services/AppLock.swift`, `Views/RootView.swift`)
Optional, off by default. Turning it on requires a Face ID check first. While it's on:
- The app locks whenever it goes to the background, and the timeline is removed from the screen (which also closes any open sheet).
- A cover hides photos in the app switcher.
- Face ID is prompted automatically when you return, with the device passcode as a fallback. If you cancel, it does **not** prompt again until you tap Unlock (avoids an endless loop).

### Step 8: Settings (`Views/SettingsView.swift`)
Reminder toggle and window, lock toggle, and a plain-language privacy note. In **Debug builds only** there's a **Debug** section: "Send Test Reminder in 10 Seconds", plus how many reminders are scheduled and when the next one fires.

---

## 5. Test checklist (on your iPhone)

- [ ] **Take a Photo** → allow camera → flip to the front camera → shoot → **Use Photo** → caption → **Save** → it appears under **Today**
- [ ] Take a second photo the same day. Both show under Today.
- [ ] Deny camera access (Settings → Memlock → Camera off) → tap **Take a Photo** → you get the "Camera access is off" alert
- [ ] **Add from Library** with an old photo → the date picker shows its original date → it lands on that day in the timeline
- [ ] Open a memory → edit the caption → go back → the change is kept
- [ ] Delete from the detail screen and by swiping a row
- [ ] Settings → Daily reminder on → Debug shows ~29–30 scheduled reminders
- [ ] Debug → **Send Test Reminder** → lock the phone → tap the notification → Memlock opens **straight to the camera** (verified in the Simulator; confirm it on the phone too)
- [ ] Turn on **Lock with Face ID** → swipe home → reopen → Face ID prompt → cancel → tap **Unlock** works
- [ ] With the lock on, swipe up to the app switcher. The photos are hidden.
- [ ] Force-quit and reopen. Everything is still there.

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

**Other ideas:** custom AVFoundation camera for your design · "Day 47" counter since birth · home-screen widget showing today's photo · export all photos as a zip · monthly "flipbook" video.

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
- **Purpose strings** must explain exactly why. The current ones do. Vague text like "needs camera" gets rejected.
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
