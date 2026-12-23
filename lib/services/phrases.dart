/// Everything Tag listens for in Auto mode.
///
/// The offline speech engine is given exactly these sentences, so a short
/// command such as “hey swipe up” is matched against the commands Tag knows
/// instead of being guessed as ordinary dictation. Each sentence maps to a
/// plain command that [CommandParser] understands.
library;

/// Marks “any other word” for the speech engine.
const unk = '[unk]';

class Phrases {
  Phrases._();

  static final Map<String, String> en = _build(_enTemplates, _enApps);
  static final Map<String, String> hi = {
    ..._build(_musicTemplates, _music),
    ..._build(_hiTemplates, _hiApps),
  };

  static Map<String, String> of(String lang) => lang == 'hi' ? hi : en;

  static const enWake = ['hey tag', 'okay tag', 'hello tag', 'tag', 'hey'];
  static const hiWake = ['हे टैग', 'ओके टैग', 'हेलो टैग', 'टैग', 'हे', 'अरे'];

  /// Sentences with a free part (a song, a person): these only tell Tag that
  /// such a request was made; the free part is then recognised separately.
  static const _enOpen = [
    'play $unk', 'play $unk $unk', 'play $unk song', 'play $unk on youtube', 'play $unk $unk on youtube',
    'open youtube and play $unk', 'open youtube and play $unk song',
    'open youtube and search $unk', 'open youtube and search for $unk',
    'open youtube and search for $unk song', 'open youtube and search for $unk $unk song',
    'search $unk', 'search for $unk', 'search $unk on youtube', 'search for $unk on youtube',
    'search $unk on google', 'youtube $unk', 'call $unk', 'call $unk $unk', 'open $unk',
    unk, '$unk $unk', '$unk $unk $unk',
  ];
  static const _hiOpen = [
    '$unk का गाना चलाओ', '$unk का गाना लगाओ', '$unk का गाना लगा दो', '$unk का गाना बजाओ',
    '$unk के गाने चलाओ', '$unk के गाने लगाओ', '$unk के गाने लगा दो', '$unk गाना चलाओ', '$unk गाना लगाओ',
    '$unk गाना लगा दो', '$unk गाना बजाओ', '$unk चलाओ', '$unk चला दो', '$unk लगाओ', '$unk लगा दो',
    '$unk बजाओ', '$unk सुनाओ', 'यूट्यूब पर $unk चलाओ', 'यूट्यूब पर $unk का गाना चलाओ',
    'यूट्यूब पर $unk लगाओ', 'यूट्यूब पे $unk चलाओ', 'यूट्यूब में $unk चलाओ', 'यूट्यूब पर $unk सर्च करो',
    'यूट्यूब खोलो और $unk चलाओ', 'यूट्यूब खोलो और $unk सर्च करो', '$unk सर्च करो',
    '$unk को फोन लगाओ', '$unk को कॉल करो', '$unk को फोन करो', '$unk खोलो', 'ओपन $unk', 'प्ले $unk',
    unk, '$unk $unk', '$unk $unk $unk',
  ];

  /// The list handed to the engine for one language. The engine learns which
  /// word may follow which, so every name and every sentence shape has to
  /// appear, but not every combination: that keeps it quick to load.
  static List<String> grammar(String lang) {
    final hindi = lang == 'hi';
    final wakes = hindi ? hiWake : enWake;
    final said = [
      ..._sample(hindi ? _hiTemplates : _enTemplates, hindi ? _hiApps : _enApps),
      if (hindi) ..._sample(_musicTemplates, _music),
      ...(hindi ? _hiOpen : _enOpen),
    ];
    return {
      ...wakes,
      ...said,
      for (final s in said) '${hindi ? 'हे' : 'hey'} $s',
      for (final w in wakes)
        for (final s in said) '$w ${s.split(' ').first}',
    }.toList();
  }

  /// What to listen for while a video or song plays: only “hey …”.
  static List<String> overMedia(String lang) {
    final hindi = lang == 'hi';
    final hey = hindi ? 'हे' : 'hey';
    return {
      for (final e in of(lang).entries)
        if (!e.value.startsWith('play ')) '$hey ${e.key}',
      if (hindi)
        for (final s in _sample(_musicTemplates, _music)) '$hey $s',
      unk,
    }.toList();
  }

  static List<String> _sample(Map<String, String> templates, Map<String, String> apps) {
    final names = apps.keys.toList();
    final out = <String>[];
    var n = 0;
    templates.forEach((t, _) {
      if (!t.contains('{A}')) return out.addAll(_expand(t));
      for (final shape in _expand(t)) {
        for (var i = 0; i < 3; i++) {
          out.add(shape.replaceAll('{A}', names[n++ % names.length]));
        }
      }
      // Every name once with this template's first and last shape.
      final shapes = _expand(t);
      for (final a in names) {
        out.add(shapes.first.replaceAll('{A}', a));
        out.add(shapes.last.replaceAll('{A}', a));
      }
    });
    return out;
  }

  // ------------------------------------------------------------------ apps

  /// How the English model spells an app → what to open. Names missing from
  /// its vocabulary are written as the ordinary words they sound like.
  static const _enApps = {
    'youtube': 'youtube', 'you tube': 'youtube', 'instagram': 'instagram',
    'whatsapp': 'whatsapp', "what's up": 'whatsapp', 'whats up': 'whatsapp',
    'facebook': 'facebook', 'chrome': 'chrome', 'google': 'google', 'gmail': 'gmail',
    'maps': 'maps', 'google maps': 'maps', 'camera': 'camera', 'the camera': 'camera',
    'settings': 'settings', 'spotify': 'spotify', 'telegram': 'telegram',
    'snap chat': 'snapchat', 'twitter': 'twitter', 'photos': 'photos', 'gallery': 'gallery',
    'calculator': 'calculator', 'clock': 'clock', 'calendar': 'calendar', 'contacts': 'contacts',
    'messages': 'messages', 'play store': 'play store', 'amazon': 'amazon',
    'flip cart': 'flipkart', 'net flicks': 'netflix', 'hot star': 'hotstar', 'uber': 'uber', 'ola': 'ola',
    'linked in': 'linkedin', 'files': 'files', 'true caller': 'truecaller', 'browser': 'chrome',
    'phone pay': 'phonepe', 'google pay': 'gpay', 'blink it': 'blinkit', 'zoom': 'zoom', 'teams': 'teams',
    'threads': 'threads', 'discord': 'discord', 'drive': 'drive', 'music': 'music',
  };
  static const _hiApps = {
    'यूट्यूब': 'youtube', 'इंस्टाग्राम': 'instagram', 'इंस्टा': 'instagram', 'व्हाट्सएप': 'whatsapp',
    'वॉट्सएप': 'whatsapp', 'फेसबुक': 'facebook', 'क्रोम': 'chrome', 'गूगल': 'google', 'जीमेल': 'gmail',
    'मैप्स': 'maps', 'कैमरा': 'camera', 'सेटिंग्स': 'settings', 'सेटिंग': 'settings',
    'टेलीग्राम': 'telegram', 'स्नैपचैट': 'snapchat', 'ट्विटर': 'twitter', 'फोटो': 'photos',
    'गैलरी': 'gallery', 'कैलकुलेटर': 'calculator', 'घड़ी': 'clock', 'कैलेंडर': 'calendar',
    'मैसेज': 'messages', 'पेटीएम': 'paytm', 'फोनपे': 'phonepe', 'अमेज़न': 'amazon', 'अमेजन': 'amazon',
    'फ्लिपकार्ट': 'flipkart', 'नेटफ्लिक्स': 'netflix', 'हॉटस्टार': 'hotstar', 'जोमैटो': 'zomato',
    'स्विगी': 'swiggy', 'मिंत्रा': 'myntra', 'उबर': 'uber', 'ओला': 'ola', 'लिंक्डइन': 'linkedin',
    'जियो सावन': 'jiosaavn',
  };

  // ----------------------------------------------------------------- music

  /// Popular singers, songs and kinds of video. The Hindi model knows these
  /// names (the English one doesn't), so “play Arijit Singh song” is matched
  /// there even when the rest of the sentence is English.
  static const _music = {
    'अरिजीत सिंह': 'arijit singh', 'श्रेया घोषाल': 'shreya ghoshal', 'कुमार सानू': 'kumar sanu',
    'उदित नारायण': 'udit narayan', 'सोनू निगम': 'sonu nigam', 'नेहा कक्कड़': 'neha kakkar',
    'बादशाह': 'badshah', 'हनी सिंह': 'honey singh', 'यो यो हनी सिंह': 'yo yo honey singh',
    'दिलजीत दोसांझ': 'diljit dosanjh', 'दिलजीत': 'diljit dosanjh', 'सिद्धू': 'sidhu moose wala',
    'आतिफ असलम': 'atif aslam', 'जुबिन नौटियाल': 'jubin nautiyal', 'दर्शन रावल': 'darshan raval',
    'अरमान मलिक': 'armaan malik', 'लता मंगेशकर': 'lata mangeshkar', 'किशोर कुमार': 'kishore kumar',
    'मोहम्मद रफी': 'mohammed rafi', 'रहमान': 'a r rahman', 'गुरु रंधावा': 'guru randhawa',
    'करण औजला': 'karan aujla', 'अलका याग्निक': 'alka yagnik', 'आशा भोसले': 'asha bhosle',
    'खेसारी लाल यादव': 'khesari lal yadav', 'पवन सिंह': 'pawan singh', 'केसरिया': 'kesariya',
    'तुम ही हो': 'tum hi ho', 'अपना बना ले': 'apna bana le', 'हनुमान चालीसा': 'hanuman chalisa',
    'गणेश आरती': 'ganesh aarti', 'गायत्री मंत्र': 'gayatri mantra', 'भजन': 'bhajan',
    'हिंदी': 'hindi', 'पुराने': 'old hindi', 'पंजाबी': 'punjabi', 'भोजपुरी': 'bhojpuri',
    'हरियाणवी': 'haryanvi', 'बॉलीवुड': 'bollywood', 'रोमांटिक': 'romantic hindi', 'सैड': 'sad hindi',
    'पार्टी': 'party', 'लव': 'love', 'कॉमेडी': 'comedy', 'क्रिकेट': 'cricket', 'न्यूज': 'news',
    'समाचार': 'hindi news', 'कार्टून': 'cartoon', 'कपिल शर्मा': 'kapil sharma show',
    'तारक मेहता': 'taarak mehta',
  };
  static const _musicDo = '(चलाओ|चला|चला दो|लगाओ|लगा दो|बजाओ|सुनाओ)';
  static const _musicTemplates = {
    '{A} (का गाना|के गाने|का सॉन्ग|गाना|गाने|सॉन्ग|भजन|वीडियो) $_musicDo': 'play {A} on youtube',
    'यूट्यूब (पर|पे|में) {A} (|का गाना|के गाने|का सॉन्ग|गाना|गाने|सॉन्ग) (चलाओ|चला दो|लगाओ|लगा दो|बजाओ|सर्च करो)':
        'play {A} on youtube',
    'यूट्यूब (खोलो|ओपन करो) और {A} (|का गाना|के गाने|गाना) (चलाओ|लगाओ|सर्च करो)': 'play {A} on youtube',
    '{A} $_musicDo': 'play {A} on youtube',
    'प्ले {A} (|सॉन्ग|सॉन्ग्स|सॉन्ग ऑन यूट्यूब|ऑन यूट्यूब)': 'play {A} on youtube',
    '(सर्च|सर्च फॉर) {A} (|सॉन्ग|सॉन्ग्स|ऑन यूट्यूब|सॉन्ग ऑन यूट्यूब)': 'play {A} on youtube',
    'ओपन यूट्यूब (एंड|) (सर्च|सर्च फॉर|प्ले) {A} (|सॉन्ग|सॉन्ग्स)': 'play {A} on youtube',
  };

  // -------------------------------------------------------------- commands

  /// `(a|b)` alternatives, `{A}` an app name. Value: the command to run.
  static const _enTemplates = {
    '(open|launch|start) {A}': 'open {A}',
    '(open|launch) {A} app': 'open {A}',
    '(play|start) (youtube|you tube)': 'open youtube',
    '(youtube|you tube) (open|play|on)': 'open youtube',
    '(swipe|scroll|slide) up': 'swipe up',
    'swipe up (next|the next) (reel|video)': 'swipe up',
    'swipe up and next (reel|video)': 'swipe up',
    'swipe up (reel|the reel|the video)': 'swipe up',
    '(next|the next) (reel|reels|real|video|one|post|short|shorts)': 'swipe up',
    'go to (next|the next) (reel|video)': 'swipe up',
    'next': 'swipe up',
    'scroll': 'swipe up',
    '(swipe|slide) down': 'swipe down',
    'scroll down': 'swipe up',
    '(previous|last) (reel|real|video|one|post)': 'swipe down',
    'previous': 'swipe down',
    'swipe left': 'swipe left',
    'swipe right': 'swipe right',
    'go back': 'go back',
    'back': 'go back',
    '(go home|go to home|home screen|go to home screen)': 'go home',
    '(close|close the|close this) app': 'go home',
    '(recent apps|show recent apps)': 'recent apps',
    '(show|open) notifications': 'show notifications',
    'volume (up|app|of)': 'volume up',
    '(increase|raise) (volume|the volume)': 'volume up',
    'turn up (volume|the volume)': 'volume up',
    'volume down': 'volume down',
    '(decrease|reduce|lower) (volume|the volume)': 'volume down',
    'turn down (volume|the volume)': 'volume down',
    '(mute|mute it|mute the video|mute the phone)': 'mute',
    '(pause|pause it|pause the video|pause the music|pause the song|pause video)': 'pause',
    'stop (it|the video|the music|the song|video|music|playing)': 'pause',
    '(resume|continue playing|play it|resume the video|play the video|play video|play music|play the music)': 'resume',
    '(next song|next track|change the song)': 'next song',
    'previous (song|track)': 'previous song',
    'like (this|it|this reel|this video|the video|the reel|this post)': 'like',
    'double tap': 'double tap',
    'unlock (phone|my phone|the phone|my mobile|the mobile)': 'unlock my phone',
    'lock (phone|my phone|the phone|the screen|my mobile)': 'lock my phone',
    '(turn|switch) on (torch|the torch|flashlight|the flashlight|the light)': 'torch on',
    '(turn|switch) off (torch|the torch|flashlight|the flashlight|the light)': 'torch off',
    '(torch|flashlight) on': 'torch on',
    '(torch|flashlight) off': 'torch off',
    '(take|take a) screenshot': 'screenshot',
    'screenshot': 'screenshot',
  };

  static const _open = '(खोलो|खोल दो|खोल|खोला|लगाओ|लगा दो|चलाओ|चला|चला दो|चालू करो|चालू कर दो|ओपन करो|दिखाओ)';
  static const _hiTemplates = {
    '{A} $_open': 'open {A}',
    '(ओपन|स्टार्ट) {A}': 'open {A}',
    'प्ले यूट्यूब': 'open youtube',
    '(स्वाइप|स्क्रॉल) (अप|करो|कर दो|ऊपर|ऊपर करो)': 'swipe up',
    'स्वाइप अप नेक्स्ट (रील|वीडियो)': 'swipe up',
    'स्वाइप अप (करो|कर दो)': 'swipe up',
    '(अगला|अगली|नेक्स्ट) (रील|रील्स|वीडियो|पोस्ट)': 'swipe up',
    '(अगला|अगली|नेक्स्ट) (रील|वीडियो) (लगाओ|दिखाओ|चलाओ|करो|पर जाओ)': 'swipe up',
    '(अगला|अगली|नेक्स्ट)': 'swipe up',
    'नेक्स्ट करो': 'swipe up',
    'आगे (करो|बढ़ाओ|जाओ)': 'swipe up',
    'ऊपर (करो|कर दो|स्वाइप करो|स्क्रॉल करो)': 'swipe up',
    '(स्वाइप|स्क्रॉल) (डाउन|नीचे|नीचे करो)': 'swipe down',
    '(पिछला|पिछली) (रील|वीडियो|पोस्ट)': 'swipe down',
    '(पिछला|पिछली) (रील|वीडियो) (लगाओ|दिखाओ|चलाओ)': 'swipe down',
    'नीचे (करो|कर दो|स्वाइप करो)': 'swipe down',
    '(वापस|वापिस|पीछे|बैक) (जाओ|करो|चलो)': 'go back',
    '(गो बैक|बैक)': 'go back',
    'होम (पर जाओ|जाओ|स्क्रीन|स्क्रीन पर जाओ)': 'go home',
    'गो होम': 'go home',
    '(आवाज|आवाज़|वॉल्यूम) (बढ़ाओ|बढ़ा दो|तेज करो|अप|ज्यादा करो|बढ़ा)': 'volume up',
    '(आवाज|आवाज़|वॉल्यूम) (कम करो|कम कर दो|घटाओ|डाउन|धीरे करो|धीमी करो)': 'volume down',
    '(आवाज|आवाज़) (बंद करो|बंद कर दो)': 'mute',
    'म्यूट (करो|कर दो)': 'mute',
    '(गाना|वीडियो|म्यूजिक) (बंद करो|बंद कर दो|रोको|रोक दो|पॉज करो)': 'pause',
    '(रुको|रोको|रुक जाओ|पॉज|पॉज करो)': 'pause',
    '(गाना|वीडियो|म्यूजिक) (चालू करो|चलाओ|चला|चला दो)': 'resume',
    '(अगला|नेक्स्ट) गाना': 'next song',
    '(अगला|नेक्स्ट) गाना (चलाओ|चला|लगाओ|लगा दो)': 'next song',
    '(पिछला) गाना': 'previous song',
    '(पिछला) गाना (चलाओ|लगाओ)': 'previous song',
    'लाइक (करो|कर दो)': 'like',
    '(फोन|मोबाइल) (खोलो|खोल दो|अनलॉक|अनलॉक करो|अनलॉक कर दो)': 'unlock my phone',
    'मेरा (फोन|मोबाइल) (खोलो|अनलॉक करो|अनलॉक कर दो)': 'unlock my phone',
    'अनलॉक (करो|माय फोन|माइ फोन|फोन)': 'unlock my phone',
    '(फोन|मोबाइल|स्क्रीन) (लॉक|लॉक करो|लॉक कर दो|बंद करो)': 'lock my phone',
    'लॉक करो': 'lock my phone',
    '(टॉर्च|लाइट|बत्ती) (जलाओ|जला दो|जला|चालू करो|ऑन करो|ऑन)': 'torch on',
    '(टॉर्च|लाइट|बत्ती) (बंद करो|बंद कर दो|बुझाओ|बुझा दो|ऑफ करो|ऑफ)': 'torch off',
    'स्क्रीनशॉट (लो|ले लो)': 'screenshot',
    'नोटिफिकेशन दिखाओ': 'show notifications',
  };

  static Map<String, String> _build(Map<String, String> templates, Map<String, String> apps) {
    final out = <String, String>{};
    templates.forEach((t, cmd) {
      if (t.contains('{A}')) {
        apps.forEach((said, app) {
          for (final p in _expand(t.replaceAll('{A}', said))) {
            out.putIfAbsent(p, () => cmd.replaceAll('{A}', app));
          }
        });
      } else {
        for (final p in _expand(t)) {
          out.putIfAbsent(p, () => cmd);
        }
      }
    });
    return out;
  }

  static List<String> _expand(String t) {
    final m = RegExp(r'\(([^()]*)\)').firstMatch(t);
    if (m == null) return [t.split(' ').where((w) => w.isNotEmpty).join(' ')];
    return [
      for (final o in m.group(1)!.split('|')) ..._expand(t.replaceRange(m.start, m.end, o)),
    ];
  }
}
