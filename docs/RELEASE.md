# Shipping Honeycomb to the App Store

What the project already carries, and what still has to be typed into
App Store Connect by hand.

## In the project

| Item | Value |
|---|---|
| Bundle identifier | `com.tonyzhang.honeycomb` (tests: `.tests`) |
| Team | `MTHJ32NRZU` — CHENG ZHANG, automatic signing |
| Version / build | `1.0.0` / `5` (build 4 was rejected; every upload needs a higher build) |
| Deployment target | iOS 17.0 |
| Devices | iPhone and iPad (`TARGETED_DEVICE_FAMILY = 1,2`) |
| Orientation | iPhone portrait only; iPad all four |
| App icon | `Honeycomb/Assets.xcassets/AppIcon.appiconset`, 1024×1024 in light, dark and tinted; drawn by `swift tools/icon.swift <folder>` |
| Privacy manifest | `Honeycomb/PrivacyInfo.xcprivacy` |
| Export compliance | `ITSAppUsesNonExemptEncryption = NO`, set in build settings |
| Localizations | en, zh-Hans, zh-Hant, ja, ko — app name localized too |

### The privacy manifest

The game collects nothing, tracks nothing and never opens a socket. Two
required-reason APIs are declared:

- `NSPrivacyAccessedAPICategoryUserDefaults` → `CA92.1`. `ProgressStore`,
  `AudioManager`, `HapticsManager` and `LanguageSettings` keep scores,
  mute flags and the chosen language in `UserDefaults`, read back only by
  this app.
- `NSPrivacyAccessedAPICategorySystemBootTime` → `35F9.1`.
  `AudioManager.startMusic()` calls `mach_absolute_time()` to schedule
  loops on the audio engine's clock.

Add a declaration here whenever a new required-reason API appears, or the
upload comes back with an ITMS-91053 warning.

## Archiving

1. Target **Honeycomb**, Signing & Capabilities: Team is CHENG ZHANG,
   automatic signing on.
2. Destination **Any iOS Device (arm64)** → **Product ▸ Archive**. The
   first archive registers the App ID on the developer portal.
3. App Store Connect ▸ My Apps ▸ **+** ▸ New App, pick
   `com.tonyzhang.honeycomb`.
4. Organizer ▸ Distribute App ▸ App Store Connect ▸ Upload.

## What App Store Connect still needs

Store copy for all five languages, the field-by-field walkthrough and
the review notes are written out in [`APPSTORE.md`](APPSTORE.md).
What follows is the short version.

- Screenshots: iPhone at 1206x2622 (required) and iPad 13" at 2064x2752
  (required while the app ships for iPad). Both sets are shot and
  committed under [`../screenshots/`](../screenshots). App Store Connect
  now groups iPhone slots by display class rather than by inches, and
  the old 6.9" 1320x2868 set it no longer accepts is kept there only as
  a spare.
- Description, keywords, promotional text, in all five languages —
  written out in [`APPSTORE.md`](APPSTORE.md), ready to paste.
- Privacy policy URL:
  `https://tonyzhang-code.github.io/Honeycomb/docs/privacy.html`
- Support URL:
  `https://tonyzhang-code.github.io/Honeycomb/docs/support.html`
- Age rating questionnaire: no violence, no web access, no purchases,
  no user content → 4+.
- App privacy ("Data Collection"): **Data Not Collected**.
- Export compliance: already answered by the Info.plist key; the upload
  will not ask again.
