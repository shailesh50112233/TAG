# Tag — your phone, by voice

Tag is a Flutter voice assistant for Android. It understands **English, Hindi
(Devanagari) and Hinglish**, unlocks with **your voice**, and controls the phone:
it opens apps, searches YouTube and Google, places calls, and swipes, taps and
likes inside other apps such as Instagram.

<p>
<img src="docs/screenshots/1-onboarding.png" width="260">
<img src="docs/screenshots/2-assistant.png" width="260">
</p>

## What it can do

| Say (any of) | Tag does |
|---|---|
| “Open Instagram” · “Instagram kholo” · “इंस्टाग्राम खोलो” | Launches the app (any installed app, matched by name) |
| “Swipe up” · “next reel” · “agla” · “अगली रील” | Swipe gesture in the app on screen |
| “Swipe down” · “neeche scroll karo” · “पिछला” | Swipe down |
| “Like” · “like karo” · “लाइक करो” | Double-taps the centre (Instagram/Reels like) |
| “Tap Follow” | Finds the “Follow” button on screen and taps it |
| “Search lofi on YouTube” · “यूट्यूब पर अरिजीत सिंह के गाने चलाओ” | YouTube search |
| “Call 98765 43210” · “मम्मी को कॉल करो” · “call nine eight …” | Calls a number or contact (asks to confirm first) |
| “Go back” · “वापस जाओ” · “home” · “recent apps” · “notifications” | System navigation |
| “Volume badhao” · “आवाज़ कम करो” · “mute” | Media volume |
| “Torch on” · “टॉर्च बंद करो” | Flashlight |
| “Screenshot” · “lock my phone” | Screenshot / lock screen (Android 9+) |
| “Search weather in Delhi” · “गूगल पर … खोजो” | Web search |
| “What time is it?” · “कितने बजे हैं” | Spoken answer |

Replies are spoken back in the language you used.

### Inside other apps
Enable **Settings → Accessibility → Tag voice control**. Android then shows an
accessibility button; press it while you are in Instagram or YouTube, say
“swipe up”, and Tag performs it without you leaving the app.

## Security

- **Voice match unlock.** During setup you say a pass-phrase 3 times. Tag turns
  each recording into a 36-number voiceprint (MFCC mean, spread and dynamics),
  averages them and calibrates your personal acceptance threshold. Unlocking
  compares a new sample against it (cosine similarity).
- **Nothing leaves the phone.** Recordings are processed in memory and
  discarded; only the voiceprint is stored, in `flutter_secure_storage`
  (Android Keystore-encrypted). `allowBackup` is off.
- **Backup PIN**, stored as a salted, 10 000-round SHA-256 hash; trivial PINs
  (`1234`, `0000`) are refused; comparison is constant-time.
- **Lockout**: 5 failed voice/PIN attempts lock Tag for 2 minutes.
- **Auto re-lock** after 5 minutes in the background.
- **Commands from the accessibility button are refused while Tag is locked.**
- **Calls and messages need confirmation** (can be turned off in Settings).
- The accessibility service only acts when you give a command; it doesn't
  collect what's on screen.

### Honest limits
- **Tag can't unlock the Android lock screen itself.** Android doesn't let
  third-party apps bypass the system keyguard (only the system's own Smart
  Lock can). Voice match unlocks *Tag*; your phone still uses its PIN or
  fingerprint.
- The voiceprint is a lightweight on-device model. It reliably tells your voice
  from clearly different voices, but it isn't bank-grade and a recording of you
  could fool it. Treat it as convenience plus the PIN as the real secret. A
  neural speaker-embedding model (e.g. ECAPA via TFLite) is the next upgrade.
- Gestures are generic swipes and taps. They work in Instagram, YouTube Shorts,
  and similar apps, but not inside apps that block accessibility (e.g. some
  banking apps).
- No always-on wake word yet. You start listening with the orb or the
  accessibility button. A foreground-service hotword (“Hey Tag”) is a good
  next step.

## Build and run

```bash
flutter pub get
flutter test                 # parser + voiceprint tests
flutter run                  # Android device with USB debugging
flutter build apk --release  # → build/app/outputs/flutter-apk/app-release.apk
flutter build web --no-web-resources-cdn   # browser demo (actions simulated)
```

Requires Flutter 3.50+ and the Android SDK. Min Android 7.0 (API 24).

## Code map

```
lib/
  main.dart                     app shell: onboarding → enroll → lock → home, auto re-lock
  theme.dart                    warm paper + clay design system (light/dark)
  services/
    command_parser.dart         English/Hindi/Hinglish → intents (unit tested)
    assistant.dart              speech-to-text, intent execution, spoken replies
    device_controller.dart      MethodChannel to Android (simulated on web)
    voice_biometrics.dart       MFCC voiceprint, enrollment, verification
    voice_recorder.dart         raw 16 kHz PCM capture
    security_store.dart         Keystore storage, PIN hashing, lockout
  screens/                      onboarding, enroll, PIN, lock, home, settings
  widgets/voice_orb.dart        animated voice orb + wordmark
android/app/src/main/kotlin/com/tag/tag/
  MainActivity.kt               intents: apps, YouTube, calls, contacts, volume, torch
  TagAccessibilityService.kt    swipe/tap/global actions + in-app voice button
```
