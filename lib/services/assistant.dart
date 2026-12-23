import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'command_parser.dart';
import 'device_controller.dart';

enum Speaker { user, tag }

class ChatMessage {
  final Speaker from;
  final String text;
  final String? chip; // small action label, e.g. "Swipe up"
  final bool ok;
  ChatMessage(this.from, this.text, {this.chip, this.ok = true});
}

enum ListenLang { english, hindi }

/// Ask the UI to confirm a sensitive action (calls, messages).
typedef Confirm = Future<bool> Function(String title, String body);

class Assistant extends ChangeNotifier {
  Assistant({DeviceController? device}) : device = device ?? DeviceController();

  final DeviceController device;
  final _parser = CommandParser();
  final _stt = SpeechToText();
  final _tts = FlutterTts();

  final messages = <ChatMessage>[];
  bool listening = false;
  bool sttReady = false;

  /// 0..1 microphone level. Separate from [notifyListeners], because it
  /// changes many times a second and only the wave needs to be redrawn.
  final micLevel = ValueNotifier<double>(0);
  String partial = '';

  ListenLang lang = ListenLang.english;
  bool speakReplies = true;
  bool confirmSensitive = true;
  bool darkMode = false;
  Confirm? confirm;

  /// Set by the app shell; false while the voice lock screen is showing.
  bool unlocked = false;

  /// Hands-free: a foreground service keeps listening for “Hey Tag” even
  /// when Tag is closed or the screen is locked.
  bool handsFree = false;

  /// Ask for the voice pass-phrase before unlocking from Auto mode.
  bool voiceWhenLocked = false;

  /// Only act on sentences that start with “Hey Tag”. Off: any command works.
  bool requireWake = false;

  /// In the background engine, replies are shown as a small on-screen
  /// message (no sound) through this hook.
  void Function(String text)? showNotice;

  /// True inside the background engine the hands-free service runs.
  bool background = false;

  Future<void> loadPrefs() async {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    lang = ListenLang.values[p.getInt('lang') ?? 0];
    speakReplies = p.getBool('speak') ?? false; // silent by default
    confirmSensitive = p.getBool('confirm') ?? true;
    darkMode = p.getBool('dark') ?? false;
    handsFree = p.getBool('handsFree') ?? false;
    voiceWhenLocked = p.getBool('voiceWhenLocked') ?? false;
    requireWake = p.getBool('requireWake') ?? false;
  }

  /// Minimal start-up for the hands-free service's background engine.
  Future<void> initBackground() async {
    background = true;
    unlocked = true;
    await loadPrefs();
    try {
      await _tts.setSpeechRate(0.5);
    } catch (_) {}
  }

  Future<void> setHandsFree(bool on) async {
    if (on) {
      // Auto mode opens and drives other apps, which needs the accessibility service.
      if (!await device.isAccessibilityEnabled()) {
        _say('One step left: turn on Tag in Accessibility settings, then enable Auto mode again.',
            'एक काम बाकी है: Accessibility सेटिंग में Tag चालू करें, फिर Auto mode दोबारा चालू करें।',
            hindi: lang == ListenLang.hindi, ok: false);
        await device.openAccessibilitySettings();
        handsFree = false;
        // Switch it on by itself once the user comes back with the setting on.
        _wantHandsFree = true;
        notifyListeners();
        return;
      }
      _wantHandsFree = false;
      final ok = await device.startHandsFree();
      handsFree = ok;
      if (!ok) {
        _say('Allow the microphone and notifications so Tag can listen in the background.',
            'बैकग्राउंड में सुनने के लिए माइक्रोफ़ोन और नोटिफ़िकेशन की अनुमति दें।',
            hindi: lang == ListenLang.hindi, ok: false);
      }
    } else {
      await device.stopHandsFree();
      handsFree = false;
    }
    await savePrefs();
  }

  bool _wantHandsFree = false;

  /// Tag came back to the screen: catch up with what changed meanwhile
  /// (accessibility switched on, Auto mode stopped from its notification).
  Future<void> onResume() async {
    if (device.simulated) return;
    if (_wantHandsFree && await device.isAccessibilityEnabled()) return setHandsFree(true);
    final on = await device.isHandsFreeRunning();
    if (handsFree && !on) {
      await loadPrefs(); // “Stop” in the notification switches the setting off
      notifyListeners();
    }
  }

  Future<void> init() async {
    await loadPrefs();
    // Android may have stopped the listener while Tag was closed: start it again.
    if (handsFree && !device.simulated && !await device.isHandsFreeRunning()) {
      // Not awaited: Android may be asking for a permission.
      device.startHandsFree().then((ok) async {
        if (ok) return;
        handsFree = false;
        await savePrefs();
      });
    }
    device.setBackgroundCommandHandler((t) async {
      // Commands from the accessibility button run only while Tag is unlocked.
      if (!unlocked) {
        return _say('Tag is locked. Open Tag and unlock it with your voice first.',
            'टैग लॉक है। पहले अपनी आवाज़ से अनलॉक करें।', hindi: lang == ListenLang.hindi, ok: false);
      }
      await handle(t);
    });
    try {
      sttReady = await _stt.initialize(
        onStatus: (s) {
          if (s == 'done' || s == 'notListening') {
            if (listening) device.pauseListening(Duration.zero);
            listening = false;
            micLevel.value = 0;
            notifyListeners();
          }
        },
        onError: (e) {
          device.pauseListening(Duration.zero);
          listening = false;
          micLevel.value = 0;
          notifyListeners();
        },
      );
    } catch (_) {
      sttReady = false;
    }
    try {
      await _tts.setSpeechRate(kIsWeb ? 1.0 : 0.5);
    } catch (_) {}
    if (messages.isEmpty) {
      messages.add(ChatMessage(Speaker.tag,
          'Hi, I’m Tag. Tap the green mic and speak in English or Hindi — try “open Instagram”, “swipe up”, or “यूट्यूब पर गाने चलाओ”.'));
    }
    notifyListeners();
  }

  Future<void> savePrefs() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt('lang', lang.index);
    await p.setBool('speak', speakReplies);
    await p.setBool('confirm', confirmSensitive);
    await p.setBool('dark', darkMode);
    await p.setBool('handsFree', handsFree);
    await p.setBool('voiceWhenLocked', voiceWhenLocked);
    await p.setBool('requireWake', requireWake);
    notifyListeners();
  }

  String get localeId => lang == ListenLang.hindi ? 'hi-IN' : 'en-IN';

  Future<void> toggleListening() async {
    if (listening) {
      await _stt.stop();
      device.pauseListening(Duration.zero);
      listening = false;
      notifyListeners();
      return;
    }
    if (!sttReady) {
      _say('Speech recognition isn’t available here. You can type a command below instead.',
          'वॉइस पहचान यहां उपलब्ध नहीं है, नीचे टाइप करें।', hindi: lang == ListenLang.hindi);
      return;
    }
    await _tts.stop();
    // One microphone: Auto mode waits while the app itself listens.
    await device.pauseListening(const Duration(seconds: 22));
    partial = '';
    listening = true;
    notifyListeners();
    await _stt.listen(
      onResult: (r) {
        partial = r.recognizedWords;
        if (r.finalResult) {
          listening = false;
          micLevel.value = 0;
          final text = partial;
          partial = '';
          if (text.trim().isNotEmpty) handle(text);
        }
        notifyListeners();
      },
      onSoundLevelChange: (l) {
        // Android reports ~-2..10 dB, web reports nothing.
        micLevel.value = ((l + 2) / 12).clamp(0.0, 1.0);
      },
      listenOptions: SpeechListenOptions(
        localeId: localeId,
        partialResults: true,
        listenMode: ListenMode.confirmation,
        pauseFor: const Duration(seconds: 3),
        listenFor: const Duration(seconds: 20),
      ),
    );
  }

  /// Entry point for every command, spoken or typed.
  Future<void> handle(String text) async {
    messages.add(ChatMessage(Speaker.user, text));
    notifyListeners();
    final cmd = _parser.parse(text);
    await _execute(cmd);
  }

  Future<void> _execute(TagCommand c) async {
    final h = c.hindi || lang == ListenLang.hindi;

    // Android silently refuses to let a closed app open another one, unless
    // its accessibility service is on. Say so instead of claiming success.
    const opensApps = {
      TagIntent.youtube, TagIntent.openApp, TagIntent.webSearch, TagIntent.call, TagIntent.whatsapp, //
    };
    if (background && opensApps.contains(c.intent) && await _needsAccessibility(() async => true, h) == null) {
      return;
    }

    if (c.sensitive && confirmSensitive && confirm != null) {
      final target = c.number ?? c.query ?? '';
      final ok = await confirm!(
        c.intent == TagIntent.call ? 'Place a call?' : 'Send a WhatsApp message?',
        target.isEmpty ? 'No number heard.' : 'Tag will contact $target.',
      );
      if (!ok) return _say('Okay, cancelled.', 'ठीक है, रद्द कर दिया।', hindi: h);
    }

    switch (c.intent) {
      case TagIntent.youtube:
        final q = c.query ?? '';
        final ok = q.isEmpty
            ? await device.openApp(CommandParser.apps['youtube']!)
            : await device.youtubePlay(q);
        // Silent: the song itself starts playing, so Tag shouldn't talk over it.
        return _say(q.isEmpty ? 'Opening YouTube.' : 'Playing “$q” on YouTube.',
            q.isEmpty ? 'यूट्यूब खोल रहा हूँ।' : 'यूट्यूब पर “$q” चला रहा हूँ।',
            hindi: h, chip: q.isEmpty ? 'YouTube' : '▶ YouTube: $q', ok: ok, silent: q.isNotEmpty);

      case TagIntent.call:
        var number = c.number;
        if (number == null && c.query != null) number = await device.findContact(c.query!);
        if (number == null) {
          if (device.simulated && c.query != null) {
            return _say('Calling ${c.query}.', '${c.query} को कॉल कर रहा हूँ।',
                hindi: h, chip: 'Call');
          }
          return _say('I couldn’t find that number. Try “call 98765 43210”.',
              'नंबर नहीं मिला। बोलें “कॉल 98765 43210”।', hindi: h, ok: false);
        }
        // In hands-free mode nobody can tap “Confirm”, so open the dialer instead.
        final ok = await device.call(number, dialOnly: background && confirmSensitive);
        return _say('Calling ${c.query ?? number}.', '${c.query ?? number} को कॉल कर रहा हूँ।',
            hindi: h, chip: 'Call $number', ok: ok);

      case TagIntent.whatsapp:
        final ok = await device.whatsapp(c.number ?? '', c.query ?? '');
        return _say('Opening WhatsApp.', 'व्हाट्सएप खोल रहा हूँ।', hindi: h, chip: 'WhatsApp', ok: ok);

      case TagIntent.openApp:
        final name = (c.query ?? '').trim();
        final pkg = CommandParser.apps[name] ??
            CommandParser.apps.entries
                .firstWhere((e) => name.contains(e.key), orElse: () => const MapEntry('', ''))
                .value;
        final ok = await device.openApp(pkg.isEmpty ? name : pkg, name: name);
        final shown = name.isEmpty ? name : name[0].toUpperCase() + name.substring(1);
        return _say(ok ? 'Opening $shown.' : 'I couldn’t find an app called $shown.',
            ok ? '$shown खोल रहा हूँ।' : '$shown नाम का ऐप नहीं मिला।',
            hindi: h, chip: 'Open $shown', ok: ok);

      case TagIntent.swipeUp:
      case TagIntent.swipeDown:
      case TagIntent.swipeLeft:
      case TagIntent.swipeRight:
        final dir = c.intent.name.replaceFirst('swipe', '').toLowerCase();
        final ok = await _needsAccessibility(() => device.gesture(dir), h);
        if (ok == null) return;
        return _say('', '', hindi: h, chip: 'Swipe $dir', ok: ok, silent: true);

      case TagIntent.tap:
        final ok = await _needsAccessibility(
            () => c.query == null ? device.tapCenter() : device.tapText(c.query!), h);
        if (ok == null) return;
        return _say(ok ? '' : 'I couldn’t find “${c.query}” on screen.',
            ok ? '' : 'स्क्रीन पर “${c.query}” नहीं मिला।',
            hindi: h, chip: 'Tap ${c.query ?? 'centre'}', ok: ok, silent: ok);

      case TagIntent.doubleTap:
        final ok = await _needsAccessibility(() => device.tapCenter(double: true), h);
        if (ok == null) return;
        return _say('Liked.', 'लाइक कर दिया।', hindi: h, chip: 'Double tap', ok: ok);

      case TagIntent.back:
      case TagIntent.home:
      case TagIntent.recents:
      case TagIntent.notifications:
      case TagIntent.screenshot:
      case TagIntent.lockScreen:
        final ok = await _needsAccessibility(() => device.globalAction(c.intent.name), h);
        if (ok == null) return;
        const labels = {
          TagIntent.back: 'Back', TagIntent.home: 'Home', TagIntent.recents: 'Recent apps',
          TagIntent.notifications: 'Notifications', TagIntent.screenshot: 'Screenshot',
          TagIntent.lockScreen: 'Lock screen',
        };
        return _say('', '', hindi: h, chip: '${labels[c.intent]}', ok: ok, silent: true);

      case TagIntent.volumeUp:
      case TagIntent.volumeDown:
      case TagIntent.mute:
        final dir = {TagIntent.volumeUp: 'up', TagIntent.volumeDown: 'down', TagIntent.mute: 'mute'}[c.intent]!;
        final ok = await device.volume(dir);
        return _say(
            {'up': 'Volume up.', 'down': 'Volume down.', 'mute': 'Muted.'}[dir]!,
            {'up': 'आवाज़ बढ़ा दी।', 'down': 'आवाज़ कम कर दी।', 'mute': 'म्यूट कर दिया।'}[dir]!,
            hindi: h, chip: 'Volume $dir', ok: ok);

      case TagIntent.media:
        final key = c.query ?? 'pause';
        final ok = await device.media(key);
        return _say('', '', hindi: h, ok: ok, silent: true, chip: {
          'pause': 'Pause', 'play': 'Play', 'next': 'Next song', 'previous': 'Previous song',
        }[key]);

      case TagIntent.torchOn:
      case TagIntent.torchOff:
        final on = c.intent == TagIntent.torchOn;
        final ok = await device.torch(on);
        return _say(on ? 'Torch on.' : 'Torch off.', on ? 'टॉर्च चालू।' : 'टॉर्च बंद।',
            hindi: h, chip: 'Torch ${on ? 'on' : 'off'}', ok: ok);

      case TagIntent.webSearch:
        final ok = await device.webSearch(c.query ?? '');
        return _say('Searching the web for “${c.query}”.', '“${c.query}” खोज रहा हूँ।',
            hindi: h, chip: 'Google', ok: ok);

      case TagIntent.time:
        final t = TimeOfDay.now();
        return _say('It’s ${t.label}.', 'अभी ${t.label} बजे हैं।', hindi: h);

      case TagIntent.date:
        final d = DateTime.now();
        const m = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
          'September', 'October', 'November', 'December'];
        return _say('Today is ${d.day} ${m[d.month - 1]} ${d.year}.',
            'आज ${d.day} ${m[d.month - 1]} ${d.year} है।', hindi: h);

      case TagIntent.help:
        return _say(
            'I can open apps, search YouTube or Google, make calls, swipe, tap, like, go back or home, change volume, toggle the torch, and take screenshots.',
            'मैं ऐप खोल सकता हूँ, यूट्यूब या गूगल पर खोज सकता हूँ, कॉल कर सकता हूँ, स्वाइप, टैप, लाइक, वापस, होम, आवाज़, टॉर्च और स्क्रीनशॉट कर सकता हूँ।',
            hindi: h);

      case TagIntent.greeting:
        return _say('Hi! What should I do?', 'नमस्ते! बताइए क्या करूँ?', hindi: h);

      case TagIntent.unlockPhone:
        // From Auto mode the native service unlocks before we get here.
        return _say('Phone is unlocked.', 'फ़ोन खुला है।', hindi: h, chip: 'Unlocked');

      case TagIntent.lockTag:
        onLockRequested?.call();
        return _say('Tag locked.', 'टैग लॉक कर दिया।', hindi: h);

      case TagIntent.unknown:
        return _say('Sorry, I didn’t get that. Say “help” to hear what I can do.',
            'माफ़ कीजिए, समझ नहीं आया। “मदद” बोलें।', hindi: h, ok: false);
    }
  }

  VoidCallback? onLockRequested;

  /// Returns null (and explains) when the accessibility service is off.
  Future<bool?> _needsAccessibility(Future<bool> Function() action, bool h) async {
    if (!await device.isAccessibilityEnabled()) {
      _say('To control other apps, turn on Tag in Settings → Accessibility.',
          'दूसरे ऐप चलाने के लिए Accessibility में Tag चालू करें।', hindi: h, ok: false);
      if (background) return null; // Android wouldn't show the settings from here
      await device.openAccessibilitySettings();
      return null;
    }
    return action();
  }

  void _say(String en, String hi,
      {required bool hindi, String? chip, bool ok = true, bool silent = false}) {
    final text = hindi ? hi : en;
    messages.add(ChatMessage(Speaker.tag, text, chip: chip, ok: ok));
    notifyListeners();
    if (background) {
      // Auto mode never talks: a short on-screen message instead.
      final note = text.isNotEmpty ? text : (chip ?? '');
      if (note.isNotEmpty) showNotice?.call(note);
      return;
    }
    if (speakReplies && !silent && text.isNotEmpty) {
      () async {
        try {
          await _tts.setLanguage(hindi ? 'hi-IN' : 'en-IN');
          await _tts.speak(text);
        } catch (_) {}
      }();
    }
  }

  /// Speaks and waits until finished (used before recording in hands-free).
  Future<void> speakAndWait(String en, String hi) async {
    final h = lang == ListenLang.hindi;
    try {
      await _tts.awaitSpeakCompletion(true);
      await _tts.setLanguage(h ? 'hi-IN' : 'en-IN');
      await _tts.speak(h ? hi : en);
    } catch (_) {}
  }

  void clear() {
    if (messages.length > 1) messages.removeRange(1, messages.length);
    notifyListeners();
  }
}

class TimeOfDay {
  final int h, m;
  TimeOfDay(this.h, this.m);
  factory TimeOfDay.now() {
    final n = DateTime.now();
    return TimeOfDay(n.hour, n.minute);
  }
  String get label {
    final hh = h % 12 == 0 ? 12 : h % 12;
    return '$hh:${m.toString().padLeft(2, '0')} ${h < 12 ? 'AM' : 'PM'}';
  }
}
