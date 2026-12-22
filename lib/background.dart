import 'package:flutter/services.dart';

import 'services/assistant.dart';
import 'services/command_parser.dart';
import 'services/security_store.dart';
import 'services/voice_biometrics.dart';
import 'services/voice_recorder.dart';

/// Runs inside the Auto mode foreground service's own Flutter engine, so
/// commands work while Tag is closed. The native service owns the
/// microphone loop; it hands recognised sentences here.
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

  ch.setMethodCallHandler((call) async {
    switch (call.method) {
      case 'classify':
        // Is this sentence meant for Tag? 'unlock', 'command' or 'none'.
        final a = (call.arguments as Map).cast<String, Object?>();
        final woke = a['woke'] == true;
        await assistant.loadPrefs();
        if (!woke && assistant.requireWake) return 'none';
        final c = parser.parse(a['text'] as String? ?? '');
        if (c.intent == TagIntent.unlockPhone) return 'unlock';
        const chatter = {TagIntent.unknown, TagIntent.greeting, TagIntent.time, TagIntent.date, TagIntent.help};
        if (chatter.contains(c.intent)) return woke && c.intent != TagIntent.unknown ? 'command' : 'none';
        return 'command';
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
  await ch.invokeMethod('ready');
}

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
