# Spy Cam Background (iPhone)

A SwiftUI iPhone app for recording video with the screen dark, so the phone looks switched off.

## Web version (no Mac needed)

`docs/` holds a web version that runs in Safari on iPhone. It has the same splash screen, recording, black screen, timer, auto-stop, countdown, video library, sharing and passcode lock. With GitHub Pages turned on (Settings › Pages › Deploy from a branch › `main` / `/docs`), open the Pages address in Safari, then tap Share › **Add to Home Screen**.

Web-only limits: the volume buttons, Face ID and the screen brightness can't be controlled from a web page. Videos are stored inside the web app, so use Share › Save Video to keep copies in Photos.

## Features (iPhone app)

- **Animated splash screen**: glowing logo, title, tagline, spinner, status text and version number.
- **Recorder**: full-screen camera preview, big record button, REC timer, resolution/FPS badge, free-space readout.
- **Black Screen mode**: a pure-black overlay with brightness turned down. Long-press to exit; double-tap to start or stop recording. You can also show a faint timer on it and have it switch on as soon as recording starts.
- **Hide preview**: keep recording with the camera preview hidden.
- **Volume buttons** start and stop recording (iOS 17.2 and later).
- **Camera controls**: front or back camera, torch, pinch zoom, zoom chips, tap to focus.
- **Quality**: 720p, 1080p or 4K at 30 or 60 fps, video stabilization, HEVC or H.264, sound on or off. Recording plays nicely with music already playing on the phone.
- **Recording options**: auto-stop after 5 to 120 minutes, a 3 to 30 second start countdown, haptic feedback, and auto-resume after an interruption. It also records in landscape if you hold the phone sideways (iOS 17 and later).
- **Video library**: thumbnails, duration, size and date. Play, share, save to Photos, rename and delete, plus multi-select to share or delete several at once.
- **Files app access**: videos are stored in *On My iPhone › Spy Cam › Recordings*.
- **Passcode lock** with Face ID or Touch ID, and the app is hidden in the app switcher.
- **Storage screen**: space used, free space and Delete All.

## About "background" recording on iPhone

Apple doesn't let any app use the camera while it is in the background or the phone is locked. When you leave the app, iOS stops the camera. Every App Store app of this kind works within that rule. This app handles it like this:

- Black Screen mode keeps the app open, so recording carries on, with the screen dark and auto-lock switched off.
- If you do leave the app, the clip so far is finished and saved. With **Resume After Interruptions** on, a new clip starts as soon as you come back.

## Running it

1. On a Mac with **Xcode 16 or later**, open `BackgroundRecorder.xcodeproj`.
2. Select the **BackgroundRecorder** target, open **Signing & Capabilities**, and choose your **Team**. Change the bundle identifier (`com.example.spycambackground`) to your own, such as `com.yourname.spycambackground`.
3. Plug in your iPhone, select it as the run destination, and press **Run**. You need a real phone, because the Simulator has no camera.
4. On the phone, the first time only: go to *Settings › General › VPN & Device Management* and trust your developer certificate.

The app supports iOS 16 and later, on iPhone, in portrait.

## Customising

- **App name and tagline**: `AppInfo` in `BackgroundRecorder/Support/Prefs.swift`. The home-screen name is `INFOPLIST_KEY_CFBundleDisplayName` in the build settings.
- **Colours**: `BackgroundRecorder/Views/Theme.swift`.
- **App icon**: `BackgroundRecorder/Assets.xcassets/AppIcon.appiconset/AppIcon.png` (1024×1024, no transparency).
- **Version shown on the splash screen**: `MARKETING_VERSION` in the build settings.

## Project layout

```
BackgroundRecorder/
  App/        App entry point and app state (splash → lock → main)
  Camera/     CameraManager (AVFoundation capture + recording) and the preview view
  Storage/    Recording files, thumbnails, durations, Save to Photos
  Security/   Passcode (stored in the Keychain) and Face ID / Touch ID
  Views/      Splash, Recorder, Black Screen, Library/Player, Settings, Lock
  Support/    Preferences, formatting, haptics, brightness
```

`.github/workflows/build.yml` builds the app on a macOS runner on every push, which checks that it compiles.

## Before submitting to the App Store

- App Review looks closely at recording apps. Describe the app as a dash-cam/discreet recorder for your own use, and follow local recording-consent laws.
- Apple often rejects apps that present themselves as hidden or "spy" recorders (App Review Guidelines 1.4.4 and 5.1). For the App Store, a neutral listing name such as "Background Cam Recorder" is safer. You can keep "Spy Cam" as the home-screen name if you install the app yourself.
