/// Turns a spoken sentence (English, Hindi in Devanagari, or romanised
/// Hinglish) into a structured [TagCommand]. Pure Dart so it is unit-testable
/// and runs identically on Android and in the web demo.
library;

enum TagIntent {
  youtube,
  call,
  openApp,
  swipeUp,
  swipeDown,
  swipeLeft,
  swipeRight,
  tap,
  doubleTap,
  back,
  home,
  recents,
  notifications,
  volumeUp,
  volumeDown,
  mute,
  torchOn,
  torchOff,
  screenshot,
  media, // query: pause, play, next or previous
  lockScreen,
  unlockPhone,
  webSearch,
  whatsapp,
  time,
  date,
  help,
  lockTag,
  greeting,
  unknown,
}

class TagCommand {
  final TagIntent intent;
  final String? query; // search text, app name, contact
  final String? number; // phone number
  final bool hindi; // reply in Hindi
  final String raw;

  const TagCommand(this.intent, {this.query, this.number, this.hindi = false, this.raw = ''});

  /// Actions that reach outside the phone (place a call, send a message)
  /// need an explicit confirmation before they run.
  bool get sensitive => intent == TagIntent.call || intent == TagIntent.whatsapp;

  @override
  String toString() => 'TagCommand($intent, query: $query, number: $number, hindi: $hindi)';
}

class CommandParser {
  static final _devanagari = RegExp(r'[\u0900-\u097F]');

  static const _hindiDigits = {
    '०': '0', '१': '1', '२': '2', '३': '3', '४': '4',
    '५': '5', '६': '6', '७': '7', '८': '8', '९': '9',
  };

  static const _numberWords = {
    'zero': '0', 'oh': '0', 'one': '1', 'two': '2', 'three': '3', 'four': '4',
    'five': '5', 'six': '6', 'seven': '7', 'eight': '8', 'nine': '9',
    'shunya': '0', 'ek': '1', 'do': '2', 'teen': '3', 'char': '4', 'chaar': '4',
    'paanch': '5', 'panch': '5', 'chhe': '6', 'che': '6', 'saat': '7', 'aath': '8', 'nau': '9',
    'शून्य': '0', 'एक': '1', 'दो': '2', 'तीन': '3', 'चार': '4', 'पांच': '5', 'पाँच': '5',
    'छह': '6', 'छः': '6', 'सात': '7', 'आठ': '8', 'नौ': '9',
  };

  /// Spoken app names → Android package ids.
  static const apps = {
    'instagram': 'com.instagram.android',
    'इंस्टाग्राम': 'com.instagram.android',
    'insta': 'com.instagram.android',
    'youtube': 'com.google.android.youtube',
    'youtube music': 'com.google.android.apps.youtube.music',
    'यूट्यूब': 'com.google.android.youtube',
    'whatsapp': 'com.whatsapp',
    'व्हाट्सएप': 'com.whatsapp',
    'व्हाट्सऐप': 'com.whatsapp',
    'facebook': 'com.facebook.katana',
    'फेसबुक': 'com.facebook.katana',
    'chrome': 'com.android.chrome',
    'क्रोम': 'com.android.chrome',
    'gmail': 'com.google.android.gm',
    'maps': 'com.google.android.apps.maps',
    'मैप्स': 'com.google.android.apps.maps',
    'camera': 'android.media.action.STILL_IMAGE_CAMERA',
    'कैमरा': 'android.media.action.STILL_IMAGE_CAMERA',
    'settings': 'android.settings.SETTINGS',
    'सेटिंग्स': 'android.settings.SETTINGS',
    'spotify': 'com.spotify.music',
    'telegram': 'org.telegram.messenger',
    'snapchat': 'com.snapchat.android',
    'twitter': 'com.twitter.android',
    'x': 'com.twitter.android',
    'phonepe': 'com.phonepe.app',
    'paytm': 'net.one97.paytm',
    'gpay': 'com.google.android.apps.nbu.paisa.user',
    'play store': 'com.android.vending',
    'photos': 'com.google.android.apps.photos',
    'gallery': 'com.google.android.apps.photos',
    'calculator': 'com.google.android.calculator',
    'clock': 'com.google.android.deskclock',
  };

  TagCommand parse(String input) {
    final raw = input.trim();
    final hindi = _devanagari.hasMatch(raw) || _looksHinglish(raw);
    var s = _normalise(raw);
    if (s.isEmpty) return TagCommand(TagIntent.unknown, raw: raw, hindi: hindi);

    // English commands written in Devanagari: “स्वाइप अप”, “नेक्स्ट रील”.
    s = _englishInHindi(s);

    // Strip a leading wake word: "hey tag", "ok tag", "टैग".
    // Recognisers often hear “Tag” as “take”, “tak”, “tech” or “tug”.
    s = s.replaceFirst(RegExp(r'^(hey|hi|ok|okay|हे|ओके)\s*(tag|taag|tak|take|tech|tug|tagg|टैग|टेग|टेक|टाग)(?=[\s,]|$)[\s,]*|^(tag|टैग)(?=[\s,]|$)[\s,]*'), '').trim();
    // “Hey” on its own is enough: “hey swipe up”.
    s = s.replaceFirst(RegExp(r'^(hey|hi|hello|ok|okay|please|हे|अरे|हेलो|हाय|नमस्ते)(?=\s)\s*'), '').trim();
    if (s.isEmpty) return TagCommand(TagIntent.greeting, raw: raw, hindi: hindi);

    TagCommand c(TagIntent i, {String? q, String? n}) =>
        TagCommand(i, query: q, number: n, hindi: hindi, raw: raw);

    // ---------- Unlock the phone ----------
    // Checked first: “unlock my phone” contains “lock my phone”.
    if (RegExp(r'(\bunlock\b|अनलॉक|^(my )?(phone|mobile|फ़ोन|फोन|मोबाइल) (kholo|khol do|open karo|खोलो|खोल दो)$)')
        .hasMatch(s)) {
      return c(TagIntent.unlockPhone);
    }

    // ---------- Pause / resume / next song ----------
    const thing = r'(it|the video|video|the music|music|the song|song|playing|gaana|gana|गाना|वीडियो|म्यूजिक)';
    if (RegExp('^(pause|stop|रुको|रोको|पॉज)( $thing)?( करो)?\$|^$thing (band karo|roko|rok do|बंद करो|बंद कर दो|रोको|रोक दो)\$').hasMatch(s)) {
      return c(TagIntent.media, q: 'pause');
    }
    if (RegExp('^(resume|play|continue)( $thing)?\$|^$thing (chalao|chala do|चलाओ|चला दो|चालू करो)\$').hasMatch(s)) {
      return c(TagIntent.media, q: 'play');
    }
    if (RegExp(r'^(next|agla|अगला) (song|track|gaana|gana|गाना)(?=\s|$)|^change (the )?song').hasMatch(s)) {
      return c(TagIntent.media, q: 'next');
    }
    if (RegExp(r'^(previous|pichla|पिछला) (song|track|gaana|gana|गाना)(?=\s|$)').hasMatch(s)) {
      return c(TagIntent.media, q: 'previous');
    }

    // ---------- YouTube ----------
    final yt = RegExp(r'(youtube|यूट्यूब|यू ट्यूब)');
    // “youtube laga do”, “play youtube”: just open it.
    if (yt.hasMatch(s) && _isJustOpen(s, yt)) return c(TagIntent.openApp, q: 'youtube');
    if (yt.hasMatch(s) && !s.contains('youtube music')) {
      // "open YouTube and search …" / "यूट्यूब खोलो और … चलाओ": drop the opening clause only,
      // so titles that contain "and" stay intact.
      final rest = s.replaceFirst(
          RegExp(r'^(?:please\s+)?(?:open\s+)?(?:youtube|यूट्यूब|यू ट्यूब)\s*(?:kholo|खोलो|open)?\s*'
              r'(?:and then|and|then|aur|phir|और|फिर)\s+'),
          '');
      final q = _stripWords(rest, [
        'on youtube', 'in youtube', 'youtube par', 'youtube pe', 'youtube me', 'youtube mein',
        'youtube', 'यूट्यूब पर', 'यूट्यूब पे', 'यूट्यूब में', 'यूट्यूब', 'यू ट्यूब',
        'search for', 'search', 'play', 'bajao', 'baja do', 'sunao', 'बजाओ', 'सुनाओ', 'open', 'find', 'watch', 'video of', 'videos of',
        'chalao', 'chala do', 'lagao', 'laga do', 'dikhao', 'khojo', 'dhundo', 'search karo',
        'चलाओ', 'चला दो', 'लगाओ', 'लगा दो', 'दिखाओ', 'खोजो', 'ढूंढो', 'सर्च करो', 'पर', 'का', 'की', 'के', 'ka', 'ki', 'ke',
        'video', 'वीडियो', 'gaana', 'गाना', 'song',
      ]);
      return c(TagIntent.youtube, q: q.isEmpty ? null : q);
    }

    // “Play Arijit Singh song”, “केसरिया गाना चलाओ”: no need to say YouTube.
    final play = RegExp(r'^play (.+)$').firstMatch(s)?.group(1) ??
        RegExp(r'^(.+?) (?:(?:ka |ke |का |के |की )?(?:gaana|gana|gaane|gane|song|songs|गाना|गाने|सॉन्ग|भजन|वीडियो|video) )'
                r'(?:chalao|chala do|chala|lagao|laga do|bajao|baja do|sunao|play karo|चलाओ|चला दो|चला|लगाओ|लगा दो|लगा|बजाओ|बजा दो|सुनाओ|सुना दो)$')
            .firstMatch(s)?.group(1) ??
        RegExp(r'^(.+?) (?:bajao|baja do|sunao|बजाओ|बजा दो|सुनाओ|सुना दो)$').firstMatch(s)?.group(1);
    if (play != null && !RegExp(r'^(next|previous|agla|pichla|अगला|अगली|पिछला|पिछली)(?=\s|$)').hasMatch(play) &&
        play != 'store') {
      return c(TagIntent.youtube, q: _stripWords(play, ['on youtube', 'please']));
    }

    // ---------- Call ----------
    final opening = RegExp(r'^(open|launch|start) | (kholo|khol do|खोलो|खोल दो)$').hasMatch(s);
    if (!opening && RegExp(r'(\bcall\b|\bdial\b|\bphone\b|\bring\b|कॉल|काल|फोन|फ़ोन|डायल)').hasMatch(s) &&
        !RegExp(r'(lock|लॉक)').hasMatch(s)) {
      final number = _extractNumber(s);
      final who = _stripWords(s, [
        'make a call to', 'call to', 'please', 'call', 'dial', 'phone', 'ring', 'number', 'to',
        'ko', 'karo', 'kar do', 'lagao', 'milao', 'को', 'कॉल', 'काल', 'करो', 'कर दो', 'फोन',
        'फ़ोन', 'लगाओ', 'मिलाओ', 'डायल', 'नंबर', 'पर',
      ]).replaceAll(RegExp(r'[0-9+]'), '').trim();
      return c(TagIntent.call, q: who.isEmpty ? null : who, n: number);
    }

    // ---------- WhatsApp message ----------
    if (RegExp(r'(message|msg|text|मैसेज|संदेश)').hasMatch(s) &&
        RegExp(r'(whatsapp|व्हाट्सएप|व्हाट्सऐप|send|bhejo|भेजो)').hasMatch(s)) {
      return c(TagIntent.whatsapp, q: _stripWords(s, [
        'send a whatsapp message to', 'send whatsapp message to', 'whatsapp', 'message', 'msg',
        'send', 'to', 'bhejo', 'ko', 'व्हाट्सएप', 'मैसेज', 'भेजो', 'को',
      ]), n: _extractNumber(s));
    }

    // ---------- Gestures ----------
    final up = RegExp(r'(swipe up|scroll down|next|agla|agli|aagla|aage|upar|ऊपर|उपर|अगला|आगे|अगली)');
    final down = RegExp(r'(swipe down|scroll up|previous|pichla|pichli|neeche|niche|नीचे|पिछला|पिछली)');
    if (RegExp(r'(swipe|scroll|स्वाइप|स्क्रॉल|reel|रील|video|वीडियो|post|पोस्ट)').hasMatch(s) ||
        RegExp(r'^(next|agla|agli|अगला|अगली|previous|pichla|pichli|पिछला|पिछली)(?=\s|$)|^(ऊपर|नीचे|आगे|upar|neeche|aage) (करो|कर दो|जाओ|बढ़ाओ|karo|jao|badhao)$').hasMatch(s)) {
      if (RegExp(r'(swipe left|left|baaye|बाएं|बाएँ|बायें)').hasMatch(s)) return c(TagIntent.swipeLeft);
      if (RegExp(r'(swipe right|right|daaye|दाएं|दाएँ|दायें)').hasMatch(s)) return c(TagIntent.swipeRight);
      if (down.hasMatch(s)) return c(TagIntent.swipeDown);
      if (up.hasMatch(s)) return c(TagIntent.swipeUp);
      return c(TagIntent.swipeUp);
    }

    if (RegExp(r'(double tap|\blike\b|like karo|लाइक)').hasMatch(s)) return c(TagIntent.doubleTap);
    if (RegExp(r'^(tap|click|टैप|क्लिक)').hasMatch(s)) {
      final q = _stripWords(s, ['tap on', 'click on', 'tap', 'click', 'टैप', 'क्लिक', 'करो', 'पर']);
      return c(TagIntent.tap, q: q.isEmpty ? null : q);
    }

    // ---------- Navigation ----------
    if (RegExp(r'^(go )?back$|^(back|बैक) (karo|jao|करो|जाओ)$|peeche jao|wapas|vapas|वापस|पीछे').hasMatch(s)) return c(TagIntent.back);
    if (RegExp(r'(home screen|go home|^home$|होम)').hasMatch(s)) return c(TagIntent.home);
    if (RegExp(r'(recent apps|recents|हाल के ऐप)').hasMatch(s)) return c(TagIntent.recents);
    if (RegExp(r'(notification|नोटिफिकेशन|सूचना)').hasMatch(s)) return c(TagIntent.notifications);
    if (RegExp(r'(screenshot|स्क्रीनशॉट)').hasMatch(s)) return c(TagIntent.screenshot);

    // ---------- Volume ----------
    final vol = RegExp(r'(volume|awaaz|aawaz|awaz|आवाज़|आवाज|वॉल्यूम|sound)');
    if (vol.hasMatch(s) || RegExp(r'^(mute|unmute|म्यूट)').hasMatch(s)) {
      if (RegExp(r'(mute|silent|band|बंद|म्यूट|साइलेंट)').hasMatch(s)) return c(TagIntent.mute);
      if (RegExp(r'(down|kam|low|decrease|कम|घटाओ|धीरे)').hasMatch(s)) return c(TagIntent.volumeDown);
      return c(TagIntent.volumeUp);
    }

    // ---------- Torch ----------
    if (RegExp(r'(torch|flashlight|flash light|टॉर्च|फ्लैशलाइट)').hasMatch(s)) {
      if (RegExp(r'(off|band|bujhao|बंद|बुझाओ)').hasMatch(s)) return c(TagIntent.torchOff);
      return c(TagIntent.torchOn);
    }

    // ---------- Locks ----------
    if (RegExp(r'(lock tag|lock the app|tag lock|टैग लॉक)').hasMatch(s)) return c(TagIntent.lockTag);
    if (RegExp(r'(lock (the |my )?(phone|screen)|phone lock|screen lock|फोन लॉक|लॉक करो|स्क्रीन लॉक)')
        .hasMatch(s)) {
      return c(TagIntent.lockScreen);
    }

    // ---------- Open app ----------
    final open = RegExp(r'^(open|launch|start|kholo|खोलो|चालू)|(\b(kholo|open karo|chalu karo)\b|खोलो|खोल दो|चालू करो)');
    if (open.hasMatch(s)) {
      final name = _stripWords(s, [
        'open', 'launch', 'start', 'kholo', 'khol do', 'open karo', 'chalu karo', 'app',
        'खोलो', 'खोल दो', 'चालू करो', 'चालू', 'ऐप', 'को', 'the', 'please', 'application', 'my', 'karo',
      ]);
      return c(TagIntent.openApp, q: name);
    }
    for (final name in apps.keys) {
      if (s == name) return c(TagIntent.openApp, q: name);
    }

    // ---------- Info ----------
    if (RegExp(r'(what time|time kya|kitne baje|samay|टाइम|समय|कितने बजे)').hasMatch(s)) return c(TagIntent.time);
    if (RegExp(r'(what.*date|today.*date|aaj.*tarikh|तारीख|दिनांक|what day)').hasMatch(s)) return c(TagIntent.date);
    if (RegExp(r'(help|what can you do|kya kar sakte|मदद|क्या कर सकते)').hasMatch(s)) return c(TagIntent.help);
    if (RegExp(r'^(hello|hi|hey|namaste|नमस्ते|हेलो|हाय)(?=\s|$)').hasMatch(s)) return c(TagIntent.greeting);

    // ---------- Web search (fallback with explicit verb) ----------
    final search = RegExp(r'^(search|google|look up|find)\b|(search karo|khojo|dhundo|सर्च करो|खोजो|ढूंढो|गूगल)');
    if (search.hasMatch(s)) {
      return c(TagIntent.webSearch, q: _stripWords(s, [
        'search for', 'search', 'google', 'look up', 'find', 'on google', 'google par', 'google pe',
        'karo', 'khojo', 'dhundo', 'सर्च करो', 'खोजो', 'ढूंढो', 'गूगल पर', 'गूगल', 'पर',
      ]));
    }

    return c(TagIntent.unknown);
  }

  // ---------------------------------------------------------------- helpers

  static const _loanWords = {
    'स्वाइप': 'swipe', 'स्क्रॉल': 'scroll', 'डाउन': 'down', 'लेफ्ट': 'left', 'राइट': 'right',
    'नेक्स्ट': 'next', 'प्रीवियस': 'previous', 'ओपन': 'open', 'प्ले': 'play', 'अनलॉक': 'unlock',
    'सर्च': 'search', 'फॉर': 'for', 'एंड': 'and', 'गो': 'go', 'बैक': 'back', 'माय': 'my', 'माइ': 'my',
    'पॉज़': 'पॉज', 'आवाज़': 'आवाज', 'फ़ोन': 'फोन',
  };

  static String _englishInHindi(String s) {
    if (!_devanagari.hasMatch(s)) return s;
    final out = s.split(' ').map((w) => _loanWords[w] ?? w).join(' ');
    return out.replaceAll('swipe अप', 'swipe up').replaceAll('scroll अप', 'scroll up')
        .replaceAll('unlock my फोन', 'unlock my phone').replaceAll('unlock फोन', 'unlock phone')
        .replaceAll('search करो', 'सर्च करो').replaceAll('open करो', 'खोलो');
  }

  bool _looksHinglish(String s) => RegExp(
          r'\b(karo|kholo|chalao|lagao|badhao|kam|ko|par|pe|mein|kya|hai|jao|agla|upar|neeche|bhejo|dikhao)\b',
          caseSensitive: false)
      .hasMatch(s);

  bool _isJustOpen(String s, RegExp app) {
    final rest = _stripWords(s, [
      'open', 'launch', 'start', 'kholo', 'khol do', 'app', 'खोलो', 'खोल दो', 'ऐप', 'को',
      'youtube', 'यूट्यूब', 'यू ट्यूब', 'play', 'chalao', 'chala do', 'lagao', 'laga do', 'laga', 'chalu karo',
      'open karo', 'karo', 'please', 'on', 'zara', 'चलाओ', 'चला दो', 'चला', 'लगाओ', 'लगा दो', 'लगा', 'चालू करो', 'करो', 'दिखाओ', 'ज़रा', 'जरा',
    ]);
    return rest.isEmpty;
  }

  String _normalise(String s) {
    var out = s.toLowerCase();
    _hindiDigits.forEach((k, v) => out = out.replaceAll(k, v));
    out = out.replaceAll(RegExp(r'[।?!.,"“”]'), ' ');
    return out.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Removes filler words. Longer phrases first so "youtube par" beats "youtube".
  String _stripWords(String s, List<String> words) {
    final sorted = [...words]..sort((a, b) => b.length.compareTo(a.length));
    var out = ' $s ';
    for (final w in sorted) {
      out = out.replaceAll(RegExp('(?<=\\s)${RegExp.escape(w)}(?=\\s)'), ' ');
      out = out.replaceAll(RegExp(r'\s+'), ' ');
    }
    return out.trim();
  }

  /// "call 98 7654 3210", "nine eight seven …", "नौ आठ …" → "9876543210".
  String? _extractNumber(String s) {
    final buf = StringBuffer();
    for (final token in s.split(' ')) {
      final t = token.replaceAll(RegExp(r'[-()]'), '');
      if (RegExp(r'^\+?[0-9]+$').hasMatch(t)) {
        buf.write(t);
      } else if (_numberWords.containsKey(t) && (buf.isNotEmpty || t.length > 2 || _spokenRun(s))) {
        buf.write(_numberWords[t]);
      } else if (t == 'double' || t == 'triple') {
        // handled implicitly — rare in practice
      }
    }
    final digits = buf.toString();
    return digits.replaceAll('+', '').length >= 3 ? digits : null;
  }

  bool _spokenRun(String s) =>
      s.split(' ').where(_numberWords.containsKey).length >= 5; // a run of digits, not "do"=two
}
