// What the real offline engine (Vosk) heard in synthesised Indian-English and
// Hindi recordings, and what Tag must make of it. The recordings are
// computer voices; real voices in a real room will do somewhat differently.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tag/services/command_parser.dart';
import 'package:tag/services/listener_brain.dart';
import 'package:tag/services/phrases.dart';

List<Heard> heard(Object? l) => [for (final h in l as List) Heard.from(h as Map)];
List load(String f) => jsonDecode(File('test/fixtures/$f').readAsStringSync()) as List;

void main() {
  final brain = ListenerBrain();

  Decision full(Map c, {bool requireWake = false}) {
    final d = brain.decide(heard(c['heard']), speech: (c['speech'] as num).toDouble(), requireWake: requireWake);
    return d.verdict == Verdict.dictate ? brain.dictated(heard(c['free']), woke: d.woke) : d;
  }

  test('quiet room: spoken commands are understood', () {
    var right = 0, wrong = 0, total = 0;
    for (final c in load('heard.json').where((c) => c['want'] != null)) {
      total++;
      final d = full(c as Map);
      if (d.text == c['want']) {
        right++;
      } else {
        if (d.verdict == Verdict.command) wrong++;
        printOnFailure('${c['said']} -> $d');
        // ignore: avoid_print
        print('  missed: ${c['said']} -> $d');
      }
    }
    // ignore: avoid_print
    print('quiet: $right of $total right, $wrong wrong');
    expect(right / total, greaterThan(0.85));
    expect(wrong / total, lessThan(0.04));
  });

  test('quiet room: ordinary conversation never triggers anything', () {
    for (final c in load('heard.json').where((c) => c['want'] == null)) {
      expect(full(c as Map).verdict, isNot(Verdict.command), reason: '${c['said']}');
    }
  });

  test('over a playing video: “hey …” works and nothing else does', () {
    final right = <int, int>{}, total = <int, int>{};
    var wrong = 0, minutes = 0, falseAlarms = 0;
    for (final c in load('over_media.json')) {
      final hits = [
        for (final w in c['windows'] as List)
          if (brain.overMedia(heard(w)) case Decision(verdict: Verdict.command, :final text)) text,
      ];
      if (c['said'] == null) {
        minutes++;
        falseAlarms += hits.length;
        continue;
      }
      final snr = c['snr'] as int;
      total[snr] = (total[snr] ?? 0) + 1;
      if (hits.isEmpty) continue;
      // Tag acts on the first one it hears.
      if (hits.first == c['want']) {
        right[snr] = (right[snr] ?? 0) + 1;
      } else {
        wrong++;
        // ignore: avoid_print
        print('  wrong: ${c['said']} -> $hits');
      }
    }
    // ignore: avoid_print
    print('over video: $right of $total right, $wrong wrong, $falseAlarms false alarms in $minutes min');
    expect(right[20]! / total[20]!, greaterThan(0.7));
    expect(wrong, lessThanOrEqualTo(1));
    expect(falseAlarms, 0);
  });

  test('“Hey Tag” can be required', () {
    final c = load('heard.json').firstWhere((c) => c['said'] == 'open instagram') as Map;
    expect(full(c).text, 'open instagram');
    expect(full(c, requireWake: true).verdict, Verdict.ignore);
  });

  test('every sentence Tag listens for runs a command', () {
    final parser = CommandParser();
    for (final l in ['en', 'hi']) {
      for (final cmd in Phrases.of(l).values.toSet()) {
        final c = parser.parse(cmd);
        expect(c.intent, isNot(anyOf(TagIntent.unknown, TagIntent.greeting)), reason: cmd);
        if (cmd.startsWith('open ')) expect(c.intent, TagIntent.openApp, reason: cmd);
        if (cmd.startsWith('play ')) expect(c.query, cmd.substring(5).replaceAll(' on youtube', ''), reason: cmd);
      }
    }
  });

  test('one mixed-up name in a song request still plays the right singer', () {
    // Heard by the engine on Android for “hey tag open youtube and search for arijit singh song”.
    const words = [
        Word('हे', 0.95, 0.60, 0.78),
        Word('टैग', 1.00, 0.78, 1.11),
        Word('ओपन', 1.00, 1.14, 1.47),
        Word('यूट्यूब', 1.00, 1.47, 1.89),
        Word('एंड', 1.00, 2.07, 2.25),
        Word('सर्च', 1.00, 2.25, 2.58),
        Word('फॉर', 1.00, 2.58, 2.82),
        Word('उदित', 0.72, 3.18, 3.39),
        Word('सिंह', 1.00, 3.39, 3.63),
        Word('सॉन्ग', 0.86, 3.69, 4.02),
    ];
    final d = ListenerBrain().decide([const Heard('en', []), Heard('hi', words)], speech: 3.4);
    expect(d.text, 'play arijit singh on youtube');
    // Without “hey” nothing is guessed.
    final talk = ListenerBrain().decide([Heard('hi', words.sublist(2))], speech: 2.85);
    expect(talk.verdict, isNot(Verdict.command));
  });
}
