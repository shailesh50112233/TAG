# Tag — your phone, by voice

Tag is a Flutter voice assistant for Android. It understands **English, Hindi
(Devanagari) and Hinglish**, unlocks with **your voice**, and controls the phone:
it opens apps, searches YouTube and Google, places calls, and swipes, taps and
likes inside other apps such as Instagram.

<p>
<img src="docs/screenshots/0-splash.png" width="240">
<img src="docs/screenshots/1-onboarding.png" width="240">
<img src="docs/screenshots/2-home.png" width="240">
</p>

Splash → onboarding / voice training → home. The home screen has a voice search
bar, category circles, an Auto mode card with a switch, “Try
saying” command cards with **RUN** buttons, a floating green **Tap to talk** pill
and a bottom navigation bar (Home, History, Commands, Settings).

## What it can do

| Say (any of) | Tag does |
|---|---|
| “Open Instagram” · “Instagram kholo” · “इंस्टाग्राम खोलो” | Launches the app (any installed app, matched by name) |
| “Swipe up” · “next reel” · “agla” · “अगली रील” | Swipe gesture in the app on screen |
| “Swipe down” · “neeche scroll karo” · “पिछला” | Swipe down |
| “Like” · “like karo” · “लाइक करो” | Double-taps the centre (Instagram/Reels like) |
| “Tap Follow” | Finds the “Follow” button on screen and taps it |
| “Search lofi on YouTube” · “यूट्यूब पर अरिजीत सिंह के गाने चलाओ” | Opens YouTube and plays the top video |
| “Call 98765 43210” · “मम्मी को कॉल करो” · “call nine eight …” | Calls a number or contact (asks to confirm first) |
| “Go back” · “वापस जाओ” · “home” · “recent apps” · “notifications” | System navigation |
| “Volume badhao” · “आवाज़ कम करो” · “mute” | Media volume |
| “Torch on” · “टॉर्च बंद करो” | Flashlight |
| “Screenshot” · “lock my phone” | Screenshot / lock screen (Android 9+) |
| “Search weather in Delhi” · “गूगल पर … खोजो” | Web search |
| “What time is it?” · “कितने बजे हैं” | Spoken answer |

Replies are spoken back in the language you used.

### Auto mode (works with Tag closed)
Turn on the **Auto mode** switch on the home screen (Tag first takes you to
**Settings → Accessibility → Tag voice control**, which lets it open apps and
swipe). Then close Tag and talk:

- **“Hey YouTube laga do”**, “hey play YouTube”, “open Instagram”, “हे यूट्यूब लगा दो”
- **“Hey swipe up”**, “hey next reel”, “हे अगली रील”, “hey like this reel” while watching reels
- **“Hey play Arijit Singh song”**: opens YouTube and starts the first video
- “Hey pause”, “hey next song”, “volume up”, “torch on”, “go back”
- **“Unlock my phone”**: wakes the screen and opens Android's unlock

In a quiet room “hey” is optional for clear, short commands (Settings can make it
required). While a video or song plays, “hey” is always needed, so the video's
own sound doesn't control the phone. Say it in one go: “hey swipe up”.

**How it listens.** Tag opens the microphone once and recognises speech itself,
offline, with [Vosk](https://alphacephei.com/vosk/) (one Indian-English and one
Hindi model). It matches what it hears against its own list of commands
(`lib/services/phrases.dart`); only song and people's names are transcribed
freely. There is no beep and no blinking microphone icon, because Android's
restarting speech recognizer isn't used. Android does show a steady small
microphone dot: it does that for any app that is listening.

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
- **Tag can't skip a secure lock screen.** In Auto mode Tag wakes the
  screen and opens the unlock prompt. With **no lock / swipe lock** the phone
  opens straight away. With a **PIN, pattern, fingerprint or face** lock, Android
  always asks for it, and no app can bypass that (only the system's own Smart
  Lock can keep a phone unlocked). Face unlock makes this nearly instant.
- **Auto mode stops after a reboot** until you open Tag once. Android 14 and
  later don't let a microphone service start by itself at boot.
- **Loud videos can drown your voice.** With computer-generated test voices Tag
  understood about 9 in 10 commands in quiet and 7–8 in 10 over a playing video.
  Closer, clearer speech or lower volume helps. Unusual song names said in
  English are the weakest spot; the Hindi form usually works better.
- **Listening uses battery and memory** (about 300 MB). Some phones (OnePlus,
  Xiaomi, Oppo, Vivo, Realme) stop background apps: allow Tag under
  Settings → Run in the background, and in the phone's own Auto-start setting.
- In Auto mode **calls open the dialer** (you tap call), because nobody
  is there to tap “Confirm”.
- The voiceprint is a lightweight on-device model. It reliably tells your voice
  from clearly different voices, but it isn't bank-grade and a recording of you
  could fool it. Treat it as convenience plus the PIN as the real secret. A
  neural speaker-embedding model (e.g. ECAPA via TFLite) is the next upgrade.
- **Autoplay reads YouTube's results layout** (video duration labels). If a
  YouTube update changes that layout, Tag still opens the search and you tap
  the video yourself.
- Gestures are generic swipes and taps. They work in Instagram, YouTube Shorts,
  and similar apps, but not inside apps that block accessibility (e.g. some
  banking apps).

## Build and run

```bash
tool/fetch_models.sh         # once: the offline speech models (~80 MB, not in git)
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
  main.dart                     app shell: splash → onboarding → enroll → lock → home
  background.dart               runs commands in the Auto mode service's engine
  theme.dart                    yellow + green design system (light/dark)
  services/
    phrases.dart                every sentence Auto mode listens for
    listener_brain.dart         is what was heard meant for Tag? (tested on real engine output)
    command_parser.dart         English/Hindi/Hinglish → intents (unit tested)
    assistant.dart              speech-to-text, intent execution, spoken replies
    device_controller.dart      MethodChannel to Android (simulated on web)
    voice_biometrics.dart       MFCC voiceprint, enrollment, verification
    voice_recorder.dart         raw 16 kHz PCM capture
    security_store.dart         Keystore storage, PIN hashing, lockout
  screens/                      splash, onboarding, enroll, PIN, lock, home, settings
  widgets/                      voice orb, wordmark, press/wave/hint animations
android/app/src/main/kotlin/com/tag/tag/
  MainActivity.kt               app engine, permissions, starts Auto mode
  DeviceActions.kt              intents: apps, YouTube, calls, contacts, volume, torch
  TagAccessibilityService.kt    swipe/tap/global actions + in-app voice button
  TagVoiceService.kt            Auto mode: background service, unlock, feedback
  SpeechEngine.kt               open microphone + offline recognition (Vosk)
  UnlockActivity.kt             wakes the screen and asks Android to unlock
```
