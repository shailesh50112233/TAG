import 'package:flutter/services.dart';

import 'services/assistant.dart';
import 'services/command_parser.dart';
import 'services/listener_brain.dart';
import 'services/phrases.dart';
import 'services/security_store.dart';
import 'services/voice_biometrics.dart';
import 'services/voice_recorder.dart';

/// Runs inside the Auto mode foreground service's own Flutter engine, so
/// commands work while Tag is closed. The native service owns the
/// microphone and the speech engine; what they heard is judged here.
///
/// Auto mode is silent: replies appear as a short on-screen message
/// (`notice`) and the phone vibrates, nothing is spoken.
Future<void> runBackground() async {
  final assistant = Assistant();
  await assistant.initBackground();
  final store = SecurityStore();
  final parser = CommandParser();
  const ch = MethodChannel('tag/background');
  void notice(String text) => ch.invokeMethod('notice', text);
  assistant.showNotice = notice;

  final brain = ListenerBrain();
  List<Heard> heardIn(Map a) => [for (final h in a['heard'] as List) Heard.from(h as Map)];
  Map<String, Object> reply(Decision d) {
    final intent = parser.parse(d.text).intent;
    return {
      'verdict': d.verdict.name,
      'text': d.text,
      'woke': d.woke,
      'unlock': intent == TagIntent.unlockPhone,
      'needsUnlock': !_worksLocked.contains(intent),
    };
  }

  ch.setMethodCallHandler((call) async {
    switch (call.method) {
      case 'heard': // one spoken sentence: is it for Tag?
        final a = call.arguments as Map;
        await assistant.loadPrefs();
        return reply(brain.decide(heardIn(a),
            speech: (a['speech'] as num).toDouble(),
            armed: a['armed'] == true,
            requireWake: assistant.requireWake));
      case 'overMedia':
        return reply(brain.overMedia(heardIn(call.arguments as Map)));
      case 'dictated':
        final a = call.arguments as Map;
        return reply(brain.dictated(heardIn(a),
            woke: a['woke'] == true, prefer: assistant.lang == ListenLang.hindi ? 'hi' : 'en'));
      case 'command':
        await assistant.loadPrefs();
        await assistant.handle(call.arguments as String);
        return true;
      case 'needsVoiceMatch':
        await assistant.loadPrefs();
        return assistant.voiceWhenLocked && await store.isEnrolled;
      case 'verifyVoice':
        return _verify(notice, store);
      case 'say':
        final a = (call.arguments as Map).cast<String, String>();
        notice(assistant.lang == ListenLang.hindi ? a['hi']! : a['en']!);
        return true;
    }
    return null;
  });
  await ch.invokeMethod('ready', {
    'commands': {for (final l in ['en', 'hi']) l: Phrases.grammar(l)},
    'overMedia': {for (final l in ['en', 'hi']) l: Phrases.overMedia(l)},
  });
}

/// These don't need the phone unlocked first.
const _worksLocked = {
  TagIntent.volumeUp, TagIntent.volumeDown, TagIntent.mute, TagIntent.media,
  TagIntent.torchOn, TagIntent.torchOff, TagIntent.lockScreen,
};

/// Records the pass-phrase (the native side vibrates first, no sound) and
/// compares it with the enrolled voiceprint.
Future<bool> _verify(void Function(String) notice, SecurityStore store) async {
  if (await store.lockedFor() != null) {
    notice('Too many failed attempts. Try again later.');
    return false;
  }
  final enrollment = await store.loadEnrollment();
  if (enrollment == null) return true; // nothing enrolled yet
  notice('Say your passphrase');
  final rec = VoiceRecorder();
  try {
    final clip = await rec.capture();
    final print = clip == null ? null : VoiceBiometrics().voiceprint(clip);
    if (print != null && VoiceBiometrics.cosine(print, enrollment.template) >= enrollment.threshold) {
      await store.registerSuccess();
      return true;
    }
    await store.registerFailure();
    notice('Voice didn’t match');
    return false;
  } catch (_) {
    return false;
  } finally {
    await rec.dispose();
  }
}
