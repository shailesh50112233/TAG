import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tag/services/command_parser.dart';
import 'package:tag/services/voice_biometrics.dart';

void main() {
  final p = CommandParser();

  group('Auto mode extras', () {
    test('unlock my phone is not lock', () {
      expect(p.parse('unlock my phone').intent, TagIntent.unlockPhone);
      expect(p.parse('lock my phone').intent, TagIntent.lockScreen);
      expect(p.parse('फ़ोन खोलो').intent, TagIntent.unlockPhone);
    });
    test('misheard wake words', () {
      expect(p.parse('hey take open instagram').query, 'instagram');
      expect(p.parse('हे टेक इंस्टाग्राम खोलो').intent, TagIntent.openApp);
    });
    test('app names', () {
      expect(p.parse('open the Instagram application').query, 'instagram');
      expect(p.parse('open YouTube Music').intent, TagIntent.openApp);
    });
  });

  group('Auto mode YouTube', () {
    test('open youtube and search for a song', () {
      final c = p.parse('Hey Tag, open YouTube and search for Arijit Singh song');
      expect(c.intent, TagIntent.youtube);
      expect(c.query, 'arijit singh');
    });
    test('titles keep their "and"', () {
      expect(p.parse('play tom and jerry on youtube').query, 'tom and jerry');
    });
    test('hinglish', () {
      final c = p.parse('youtube kholo aur arijit singh ka gaana bajao');
      expect(c.intent, TagIntent.youtube);
      expect(c.query, 'arijit singh');
    });
    test('hindi', () {
      final c = p.parse('हे टैग यूट्यूब खोलो और अरिजीत सिंह का गाना चलाओ');
      expect(c.intent, TagIntent.youtube);
      expect(c.query, 'अरिजीत सिंह');
    });
  });

  group('English', () {
    test('youtube search', () {
      final c = p.parse('Search lofi beats on YouTube');
      expect(c.intent, TagIntent.youtube);
      expect(c.query, 'lofi beats');
    });
    test('open youtube only', () => expect(p.parse('open youtube').intent, TagIntent.openApp));
    test('call number', () {
      final c = p.parse('Call 98765 43210');
      expect(c.intent, TagIntent.call);
      expect(c.number, '9876543210');
    });
    test('call spoken digits', () {
      expect(p.parse('call nine eight seven six five four three two one zero').number, '9876543210');
    });
    test('call contact', () => expect(p.parse('call mom').query, 'mom'));
    test('swipe up', () => expect(p.parse('swipe up').intent, TagIntent.swipeUp));
    test('next reel', () => expect(p.parse('next reel').intent, TagIntent.swipeUp));
    test('swipe down', () => expect(p.parse('swipe down').intent, TagIntent.swipeDown));
    test('like', () => expect(p.parse('like this').intent, TagIntent.doubleTap));
    test('open app', () => expect(p.parse('Open Instagram').query, 'instagram'));
    test('wake word', () => expect(p.parse('Hey Tag, go back').intent, TagIntent.back));
    test('volume', () => expect(p.parse('volume down').intent, TagIntent.volumeDown));
    test('torch off', () => expect(p.parse('turn off the torch').intent, TagIntent.torchOff));
    test('lock phone', () => expect(p.parse('lock my phone').intent, TagIntent.lockScreen));
    test('time', () => expect(p.parse('what time is it').intent, TagIntent.time));
    test('google', () => expect(p.parse('search weather in Delhi').query, 'weather in delhi'));
  });

  group('Hindi / Hinglish', () {
    test('यूट्यूब', () {
      final c = p.parse('यूट्यूब पर अरिजीत सिंह के गाने चलाओ');
      expect(c.intent, TagIntent.youtube);
      expect(c.hindi, true);
      expect(c.query, contains('अरिजीत सिंह'));
    });
    test('youtube par', () {
      final c = p.parse('youtube par comedy video chalao');
      expect(c.intent, TagIntent.youtube);
      expect(c.query, 'comedy');
      expect(c.hindi, true);
    });
    test('कॉल', () {
      final c = p.parse('मम्मी को कॉल करो');
      expect(c.intent, TagIntent.call);
      expect(c.query, 'मम्मी');
    });
    test('Devanagari digits', () => expect(p.parse('९८७६५४३२१० पर कॉल करो').number, '9876543210'));
    test('अगली रील', () => expect(p.parse('अगली रील').intent, TagIntent.swipeUp));
    test('upar swipe karo', () => expect(p.parse('upar swipe karo').intent, TagIntent.swipeUp));
    test('neeche scroll', () => expect(p.parse('neeche scroll karo').intent, TagIntent.swipeDown));
    test('instagram kholo', () {
      final c = p.parse('Instagram kholo');
      expect(c.intent, TagIntent.openApp);
      expect(c.query, 'instagram');
    });
    test('इंस्टाग्राम खोलो', () => expect(p.parse('इंस्टाग्राम खोलो').query, 'इंस्टाग्राम'));
    test('volume badhao', () => expect(p.parse('volume badhao').intent, TagIntent.volumeUp));
    test('आवाज़ कम करो', () => expect(p.parse('आवाज़ कम करो').intent, TagIntent.volumeDown));
    test('वापस जाओ', () => expect(p.parse('वापस जाओ').intent, TagIntent.back));
    test('टॉर्च जलाओ', () => expect(p.parse('टॉर्च जलाओ').intent, TagIntent.torchOn));
    test('like karo', () => expect(p.parse('like karo').intent, TagIntent.doubleTap));
    test('समय', () => expect(p.parse('कितने बजे हैं').intent, TagIntent.time));
  });

  group('Voice biometrics', () {
    final bio = VoiceBiometrics();
    Float64List voice(double f0, double formant, int seed) {
      final r = math.Random(seed);
      return Float64List.fromList(List.generate(VoiceBiometrics.sampleRate * 2, (i) {
        final t = i / VoiceBiometrics.sampleRate;
        final env = 0.5 + 0.5 * math.sin(2 * math.pi * 3 * t).abs();
        return env *
                (0.5 * math.sin(2 * math.pi * f0 * t) +
                    0.3 * math.sin(2 * math.pi * formant * t) +
                    0.15 * math.sin(2 * math.pi * formant * 2.3 * t)) +
            0.01 * (r.nextDouble() - 0.5);
      }));
    }

    test('same speaker accepted, different speaker rejected', () {
      final prints = [for (var s = 0; s < 3; s++) bio.voiceprint(voice(120, 700, s))!];
      final e = bio.enroll(prints);
      final same = VoiceBiometrics.cosine(bio.voiceprint(voice(121, 705, 9))!, e.template);
      final other = VoiceBiometrics.cosine(bio.voiceprint(voice(260, 1800, 9))!, e.template);
      expect(same, greaterThanOrEqualTo(e.threshold));
      expect(other, lessThan(e.threshold));
    });

    test('silence rejected', () {
      expect(bio.voiceprint(Float64List(VoiceBiometrics.sampleRate * 2)), isNull);
    });
  });

  group('phrases people really say', () {
    void t(String said, TagIntent intent, [String? q]) => test(said, () {
          final c = CommandParser().parse(said);
          expect(c.intent, intent, reason: '$c');
          if (q != null) expect(c.query, q);
        });
    for (final s in ['hey youtube laga do', 'hey play youtube', 'youtube chalao', 'हे यूट्यूब लगा दो', 'हे प्ले यूट्यूब']) {
      test(s, () {
        final c = CommandParser().parse(s);
        expect(c.intent, TagIntent.openApp);
        expect(c.query, 'youtube');
      });
    }
    t('hey swipe up next reel', TagIntent.swipeUp);
    t('next reel', TagIntent.swipeUp);
    t('हे स्वाइप अप', TagIntent.swipeUp);
    t('नेक्स्ट रील', TagIntent.swipeUp);
    t('अगली रील', TagIntent.swipeUp);
    t('ऊपर करो', TagIntent.swipeUp);
    t('पिछली रील', TagIntent.swipeDown);
    t('play arijit singh song', TagIntent.youtube, 'arijit singh song');
    t('play funny video', TagIntent.youtube, 'funny video');
    t('केसरिया गाना चलाओ', TagIntent.youtube, 'केसरिया');
    t('अरिजीत सिंह का गाना चला', TagIntent.youtube, 'अरिजीत सिंह');
    t('open phonepe', TagIntent.openApp, 'phonepe');
    t('open phone', TagIntent.openApp, 'phone');
    t('ओपन जोमैटो', TagIntent.openApp, 'जोमैटो');
    t('अनलॉक माय फोन', TagIntent.unlockPhone);
    t('hey pause', TagIntent.media, 'pause');
    t('गाना बंद करो', TagIntent.media, 'pause');
    t('next song', TagIntent.media, 'next');
    t('resume', TagIntent.media, 'play');
    t('राहुल को फोन लगाओ', TagIntent.call, 'राहुल');
    t('hey', TagIntent.greeting);
    t('गो बैक', TagIntent.back);
  });
}
