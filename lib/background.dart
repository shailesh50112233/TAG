import 'package:flutter/services.dart';

import 'services/assistant.dart';
import 'services/security_store.dart';
import 'services/voice_biometrics.dart';
import 'services/voice_recorder.dart';

/// Runs inside the hands-free foreground service's own Flutter engine, so
/// commands work while Tag's screen is closed. The native service owns the
/// microphone loop and wake word; it hands over recognised text here.
Future<void> runBackground() async {
  final assistant = Assistant();
  await assistant.initBackground();
  final store = SecurityStore();
  const ch = MethodChannel('tag/background');

  ch.setMethodCallHandler((call) async {
    switch (call.method) {
      case 'command':
        await assistant.loadPrefs();
        await assistant.handle(call.arguments as String);
        return true;
      case 'needsVoiceMatch':
        await assistant.loadPrefs();
        return assistant.voiceWhenLocked && await store.isEnrolled;
      case 'verifyVoice':
        return _verify(assistant, store);
      case 'say':
        final a = (call.arguments as Map).cast<String, String>();
        await assistant.speakAndWait(a['en']!, a['hi']!);
        return true;
    }
    return null;
  });
  await ch.invokeMethod('ready');
}

/// Asks for the pass-phrase, records it and compares it with the voiceprint.
Future<bool> _verify(Assistant a, SecurityStore store) async {
  if (await store.lockedFor() != null) {
    await a.speakAndWait('Too many failed attempts. Try again later.',
        'बहुत ज़्यादा गलत कोशिशें। थोड़ी देर बाद कोशिश करें।');
    return false;
  }
  final enrollment = await store.loadEnrollment();
  if (enrollment == null) return true; // nothing enrolled yet
  await a.speakAndWait('Say your passphrase.', 'अपना पासफ़्रेज़ बोलिए।');
  final rec = VoiceRecorder();
  try {
    final clip = await rec.capture();
    final print = clip == null ? null : VoiceBiometrics().voiceprint(clip);
    if (print != null && VoiceBiometrics.cosine(print, enrollment.template) >= enrollment.threshold) {
      await store.registerSuccess();
      return true;
    }
    await store.registerFailure();
    await a.speakAndWait('Voice didn’t match.', 'आवाज़ मेल नहीं खाई।');
    return false;
  } catch (_) {
    return false;
  } finally {
    await rec.dispose();
  }
}
