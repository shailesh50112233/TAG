/// Decides whether what the offline engine heard is meant for Tag.
///
/// Pure Dart: tested with transcripts recorded from the real engine
/// (test/fixtures/heard.json).
library;

import 'command_parser.dart';
import 'phrases.dart';

class Word {
  final String text;
  final double conf, start, end;
  const Word(this.text, this.conf, this.start, this.end);
  factory Word.from(Map<Object?, Object?> m) => Word(
        m['w'] as String,
        (m['c'] as num?)?.toDouble() ?? 1,
        (m['s'] as num?)?.toDouble() ?? 0,
        (m['e'] as num?)?.toDouble() ?? 0,
      );
}

/// One engine's reading of the same few seconds of sound.
class Heard {
  final String lang; // 'en' or 'hi'
  final List<Word> words;
  const Heard(this.lang, this.words);
  factory Heard.from(Map<Object?, Object?> m) => Heard(m['lang'] as String,
      [for (final w in (m['words'] as List? ?? const [])) Word.from(w as Map)]);
  String get text => words.map((w) => w.text).join(' ');
}

enum Verdict {
  ignore,
  command, // run [Decision.text]
  wake, // only “hey” / “hey tag”: wait for the command
  dictate, // a song or a name was asked for: transcribe freely, then [ListenerBrain.dictated]
}

class Decision {
  final Verdict verdict;
  final String text;
  final bool woke;
  const Decision(this.verdict, [this.text = '', this.woke = false]);
  static const ignore = Decision(Verdict.ignore);
  @override
  String toString() => '${verdict.name}${text.isEmpty ? '' : '($text)'}';
}

class ListenerBrain {
  final CommandParser _parser = CommandParser();

  static const _wake = {
    'hey tag', 'okay tag', 'hello tag', 'tag', 'hey', //
    'हे टैग', 'ओके टैग', 'हेलो टैग', 'टैग', 'हे', 'अरे',
  };

  /// One sentence, spoken while nothing is playing.
  /// [speech]: seconds of speech in the clip.
  Decision decide(List<Heard> heard,
      {required double speech, bool requireWake = false, bool armed = false}) {
    ({String cmd, double score, bool woke})? best;
    var wakeOnly = false, open = false, openWoke = false;
    final secs = speech <= 0 ? 1.0 : speech;

    // Both engines heard the same command: each backs the other up.
    final cmds = [for (final h in heard) Phrases.of(h.lang)[_split(h).rest.map((w) => w.text).join(' ')]];
    final agree = cmds.length > 1 && cmds[0] != null && cmds.toSet().length == 1;

    for (final h in heard) {
      final (:woke, :rest) = _split(h);
      if (rest.isEmpty) {
        if (woke && h.words.length <= 2 && speech < 1.4 && _min(h.words) >= 0.8) wakeOnly = true;
        continue;
      }
      final text = rest.map((w) => w.text).join(' ');
      final called = woke || armed;
      final cmd = Phrases.of(h.lang)[text] ?? (called ? _oneNameOff(rest, h.lang) : null);
      if (cmd != null) {
        // A real command fills the whole sentence. When Tag only recognised
        // a few words inside something longer, there are holes between them.
        final own = woke ? h.words : rest;
        final filled = own.fold(0.0, (a, w) => a + w.end - w.start) / secs;
        // In a long request people pause before the name.
        final pause = called && rest.length >= 5 ? 0.5 : 0.3;
        final whole = _largestGap(own) <= pause && filled >= (called ? 0.5 : 0.7);
        final conf = _mean(rest) + (agree ? 0.1 : 0);
        final low = _min(rest) + (agree ? 0.1 : 0);
        // Without “hey” it must also be clearly heard: people talk near
        // their phone all day.
        final ok = whole &&
            (called
                ? conf >= 0.6 && low >= 0.4
                : !requireWake && conf >= 0.8 && low >= 0.5 &&
                    (rest.length > 1 || conf >= 0.95 && filled >= 0.85));
        final score = conf + 0.1 * filled + 0.05 * rest.length;
        if (ok) {
          if (best == null || score > best.score) best = (cmd: cmd, score: score, woke: called);
          continue;
        }
      }
      if (_asksForSomething(text, called)) {
        open = true;
        openWoke = openWoke || called;
      }
    }
    if (best != null) return Decision(Verdict.command, best.cmd, best.woke);
    if (open && (openWoke || !requireWake)) return Decision(Verdict.dictate, '', openWoke);
    if (wakeOnly) return const Decision(Verdict.wake, '', true);
    return Decision.ignore;
  }

  /// The engine sometimes mixes two names of the list (“उदित सिंह” for
  /// “अरिजीत सिंह”). If a longer request for a song is right except for one
  /// word, take the known sentence whose word is spelled most alike.
  String? _oneNameOff(List<Word> said, String lang) {
    if (said.length < 5) return null;
    String? best;
    var bestOff = 0.7; // share of letters that may differ
    for (final MapEntry(key: phrase, value: cmd) in Phrases.of(lang).entries) {
      if (!cmd.startsWith('play ')) continue;
      final known = phrase.split(' ');
      if (known.length != said.length) continue;
      var wrong = -1, count = 0;
      for (var i = 0; i < known.length && count < 2; i++) {
        if (known[i] != said[i].text) {
          wrong = i;
          count++;
        }
      }
      if (count != 1 || said[wrong].text == '[unk]') continue;
      final off = _distance(known[wrong], said[wrong].text) / known[wrong].length;
      if (off < bestOff) {
        bestOff = off;
        best = cmd;
      }
    }
    return best;
  }

  static int _distance(String a, String b) {
    var row = List.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final next = [i];
      for (var j = 1; j <= b.length; j++) {
        final swap = row[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1);
        final skip = (row[j] < next[j - 1] ? row[j] : next[j - 1]) + 1;
        next.add(swap < skip ? swap : skip);
      }
      row = next;
    }
    return row.last;
  }

  /// Length of sound the engine looks back at (WINDOW_MS in SpeechEngine.kt).
  static const overMediaSeconds = 2.0;

  static const _popular = {
    'open youtube', 'open instagram', 'open whatsapp', 'swipe up', 'swipe down', 'go back', 'go home', //
  };

  /// The last two seconds while a video or song plays. Only “hey …” counts,
  /// so what is said in the video doesn't control the phone.
  Decision overMedia(List<Heard> heard) {
    ({String cmd, double score})? best;
    for (final h in heard) {
      final at = h.words.lastIndexWhere((w) => w.text == 'hey' || w.text == 'हे');
      if (at < 0 || at == h.words.length - 1) continue;
      final said = h.words.sublist(at);
      // Still being spoken: the next look, a moment later, has all of it.
      if (said.last.end > overMediaSeconds - 0.12) continue;
      final cmd = Phrases.of(h.lang)[said.skip(1).map((w) => w.text).join(' ')];
      // Opening a wrong app is worse than having to say it again.
      final least = cmd != null && cmd.startsWith('open ') && !_popular.contains(cmd) ? 0.7 : 0.5;
      // One short word after “hey” is easily found in someone else's speech.
      final sure = said.length == 2 ? 0.9 : 0.75;
      if (cmd == null || _mean(said) < sure || _min(said) < least || _largestGap(said) > 0.3) continue;
      // If the two engines disagree, bet on what people ask for most.
      final score = _mean(said) + 0.05 * said.length + (_popular.contains(cmd) ? 0.5 : 0);
      if (best == null || score > best.score) best = (cmd: cmd, score: score);
    }
    return best == null ? Decision.ignore : Decision(Verdict.command, best.cmd, true);
  }

  /// Free transcripts of a sentence that asked for a song, a search, a call
  /// or an app whose name isn't in the list.
  Decision dictated(List<Heard> free, {required bool woke, String prefer = 'en'}) {
    TagCommand? best;
    var bestScore = 0.0;
    for (final h in free) {
      if (h.words.isEmpty) continue;
      final said = _fromVerb(_fixSpelling(_split(h).rest.map((w) => w.text).join(' ')), h.lang);
      if (said == null) continue;
      final c = _parser.parse(said);
      final score = _mean(h.words) + (h.lang == prefer ? 0.05 : 0);
      if (score <= bestScore || _mean(h.words) < 0.55 || !_fits(c, said, woke)) continue;
      best = c;
      bestScore = score;
    }
    return best == null ? Decision.ignore : Decision(Verdict.command, best.raw, woke);
  }

  bool _fits(TagCommand c, String said, bool woke) {
    final q = c.query ?? '';
    switch (c.intent) {
      case TagIntent.youtube:
        return q.length > 1 || woke;
      case TagIntent.call:
      case TagIntent.openApp:
      case TagIntent.webSearch:
        return woke && (q.length > 1 || c.number != null);
      case TagIntent.unknown:
      case TagIntent.greeting:
      case TagIntent.whatsapp:
      case TagIntent.lockTag:
        return false;
      default:
        return woke;
    }
  }

  /// Requests start with their verb in English and end with it in Hindi.
  /// One stray word in front (a misheard “hey tag”) is dropped; anything
  /// else is somebody talking.
  static String? _fromVerb(String s, String lang) {
    if (lang == 'hi') {
      final t = s.replaceFirst(RegExp(r'^(से|है|ही|हे|सही|फिर) '), '');
      return _hiVerbEnd.hasMatch(t) || _hiVerbStart.hasMatch(t) ? t : null;
    }
    return RegExp(r'^(?:\S+ )?((?:play|search|open|call|dial|youtube)\b.*)$').firstMatch(s)?.group(1);
  }

  static final _hiVerbEnd = RegExp(
      r'(चला|चलाओ|चला दो|लगा|लगाओ|लगा दो|बजाओ|बजा दो|सुनाओ|सुना दो|खोलो|खोल दो|सर्च करो|दिखाओ|कॉल करो|फोन करो|कॉल लगाओ|फोन लगाओ)$');
  static final _hiVerbStart = RegExp(r'^(ओपन|प्ले|सर्च) ');

  static final _asks = RegExp(r'^(play|search|open youtube|open you tube|youtube|you tube)\b.*\[unk\]|'
      r'\bon (youtube|you tube)$|\bsong$|'
      r'(गाना|गाने)|यूट्यूब (पर|पे|में|खोलो और)');
  static final _asksWoke =
      RegExp(r'\[unk\]|\b(play|search|call|open|song)\b|कॉल|फोन|सर्च|चला|लगा|बजा|सुना|खोल|ओपन|प्ले');

  bool _asksForSomething(String text, bool woke) =>
      _asks.hasMatch(text) || woke && _asksWoke.hasMatch(text);

  /// Splits off “hey” / “hey tag”, which has to come first.
  ({bool woke, List<Word> rest}) _split(Heard h) {
    final w = h.words;
    if (w.length > 1 && _wake.contains('${w[0].text} ${w[1].text}')) return (woke: true, rest: w.sublist(2));
    // “हे” is sometimes written “ही” when a command follows.
    if (w.isNotEmpty && (_wake.contains(w[0].text) || w[0].text == 'ही' && w.length > 1)) {
      return (woke: true, rest: w.sublist(1));
    }
    return (woke: false, rest: w);
  }

  static double _largestGap(List<Word> w) {
    var g = 0.0;
    for (var i = 1; i < w.length; i++) {
      final d = w[i].start - w[i - 1].end;
      if (d > g) g = d;
    }
    return g;
  }

  String _fixSpelling(String s) => s
      .replaceAll('you tube', 'youtube')
      .replaceAll("what's up", 'whatsapp')
      .replaceAllMapped(RegExp(r'\b(play|open|on|search) you (too|to|do|two)\b'), (m) => '${m[1]} youtube');

  static double _mean(List<Word> w) => w.isEmpty ? 0 : w.fold(0.0, (a, x) => a + x.conf) / w.length;
  static double _min(List<Word> w) => w.fold(1.0, (a, x) => x.conf < a ? x.conf : a);
}
