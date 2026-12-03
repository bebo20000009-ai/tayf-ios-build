# TAYF for iPhone

A native SwiftUI iOS app for TAYF, built to match the Android app's screens. No web wrapper, no Capacitor: every screen is SwiftUI, and the app talks to the same Supabase project as Android with the same RPCs and tables.

Everything here is free. The build runs on GitHub Actions' macOS runners, which cost nothing for public repositories. No Apple Developer Program membership is involved, and there is nothing to buy.

## What is verified, and what is not

Verified in CI, on every push, from the build log and the screenshots:

- The app compiles for the iOS Simulator and runs there.
- It archives into an unsigned `TAYF-unsigned.ipa`.
- 28 screens are captured as screenshots on each build: login, home, profile, settings, chat, feed, group info, support, owner dashboard, invites, the profile gate and the update sheet, in English and Arabic.

Not verified yet, so do not assume it works:

- **Nothing has run against the live backend.** Sign-in, sending a message, sending a location, leaving a group, creating an invite and uploading an avatar are all wired to the real Supabase endpoints, but the runner has no account and cannot complete Google sign-in, so those paths have only been exercised with local fixtures.
- **Nothing has been installed on a real iPhone.** The ipa is unsigned, so it needs the steps below and a computer.
- **Push notifications and the iOS ad unit are not built.** The notification switches in Settings save their state, but nothing reads them yet.

## Screenshots

Every build publishes its screenshots to the `shots` branch:

```
https://github.com/bebo20000009-ai/tayf-ios-build/blob/shots/03-home-en.png
```

Replace the file name to see another screen. The names are numbered `01-login-en` through `28-leave-ar`.

## How the build works

`.github/workflows/ios.yml` runs on a macOS runner and does this, in order:

1. Decodes `icon.b64` into the app icon and the asset catalog.
2. Downloads the Cairo font files the app uses and puts them in `TAYF/Fonts`, so the fonts ship inside the app and nothing is fetched at runtime.
3. Runs `xcodegen` to generate `TAYF.xcodeproj` from `project.yml`.
4. Builds for the Simulator.
5. Boots a Simulator, launches the app once per screen with preview flags, and screenshots each one.
6. Archives an unsigned ipa with code signing turned off.
7. Pushes the screenshots to the `shots` branch.

The two artifacts (`screenshots` and `TAYF-unsigned-ipa`) are on the run page. Downloading artifacts needs a signed-in GitHub account.

## Build it yourself

You need a Mac with Xcode 16 or newer.

```bash
brew install xcodegen
xcodegen generate
open TAYF.xcodeproj
```

Then pick an iPhone Simulator and press Run. Or from the terminal:

```bash
xcodebuild -project TAYF.xcodeproj -scheme TAYF -configuration Debug \
  -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 16' build
```

To produce the unsigned ipa without Xcode's UI:

```bash
xcodebuild -project TAYF.xcodeproj -scheme TAYF -configuration Release \
  -sdk iphoneos -archivePath build/TAYF.xcarchive \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" archive
cd build && mkdir Payload && cp -R TAYF.xcarchive/Products/Applications/TAYF.app Payload/
zip -qry TAYF-unsigned.ipa Payload
```

The font step is a normal `curl` of three files; if you build locally without it, the app falls back to the system font and everything still works.

## Put it on a real iPhone, for free

An unsigned ipa cannot be installed by itself. iOS will only run an app that is signed, and the free way to sign is a free Apple ID through a sideloading tool. This works, and it has limits.

You need:

- A Windows PC or a Mac. On Windows, install iTunes from Apple's site first, so the phone can be recognised.
- The iPhone and its cable.
- A throwaway Apple ID. Using your main one is possible but the tool will ask for the password, and a free Apple ID is limited anyway.
- [Sideloadly](https://sideloadly.io/) or [AltStore](https://altstore.io/).

Steps with Sideloadly:

1. Download `TAYF-unsigned.ipa` from the newest run's artifacts, or build it yourself.
2. Open Sideloadly, connect the iPhone, and drag the ipa into it.
3. Enter the throwaway Apple ID when asked. Sideloadly signs the app with a free development certificate.
4. On the iPhone, open Settings, then General, then VPN & Device Management, and trust the developer certificate.
5. Open TAYF.

What the free Apple ID costs you in convenience, not money:

- The signature expires after **7 days**. After that the app will not open until you sign it again, which means repeating the steps. AltStore can refresh it over Wi-Fi while it is on the same network, if you install AltStore's helper on the computer.
- A free account can have **3 apps** signed at a time and can register **10 App IDs per week**.
- Nothing here expires permanently, and no purchase is ever needed.

If you would rather not deal with signing at all, the app is also usable as a web app in Safari from the TAYF site, with no installation.

## Configuration

`TAYF/Config.swift` holds the Supabase project URL and the publishable (anon) key. That key is public by design and is the same one shipped inside the Android APK, so it is safe in this public repository. No other secrets belong in this repo: any login or key that is not meant to be public goes into the user's secret vault, never into a file here.

The app reads an optional update block from `https://tayf-app.pages.dev/app-config.json`. On iOS the sheet stays hidden until that block carries an iOS link, because the current block points at an Android `.apk` that an iPhone cannot install.

## Screens

Login (English and Arabic), profile gate for a missing gender or photo, Discover, For You feed, My Outings, Chats, Chat with replies, location and members, Group info with members, invite link, QR and leave, Search, Profile, Settings, Support, Owner dashboard, Invites, and the update sheet.

The app is English by default with Arabic RTL available, dark only, and Discover is the default tab. Only Discover shows the app header, and the tab order flips in Arabic.
