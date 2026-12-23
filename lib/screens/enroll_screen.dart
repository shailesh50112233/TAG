import 'package:material_ui/material_ui.dart';

import '../services/security_store.dart';
import '../services/voice_biometrics.dart';
import '../services/voice_recorder.dart';
import '../theme.dart';
import '../widgets/voice_orb.dart';
import 'pin_pad.dart';

const passphraseEn = 'Hey Tag, it’s me. Unlock my phone.';
const passphraseHi = 'हे टैग, मैं हूँ। मेरा फ़ोन खोलो।';

/// Records the pass-phrase 3 times, builds the voiceprint, then sets a PIN.
class EnrollScreen extends StatefulWidget {
  final VoidCallback onDone;
  const EnrollScreen({super.key, required this.onDone});

  @override
  State<EnrollScreen> createState() => _EnrollScreenState();
}

class _EnrollScreenState extends State<EnrollScreen> {
  static const samplesNeeded = 3;
  final _rec = VoiceRecorder();
  final _bio = VoiceBiometrics();
  final _store = SecurityStore();
  final _prints = <List<double>>[];
  bool _recording = false;
  bool _askPin = false;
  double _level = 0;
  String? _error;

  @override
  void dispose() {
    _rec.dispose();
    super.dispose();
  }

  Future<void> _record() async {
    if (_recording) return;
    setState(() {
      _recording = true;
      _error = null;
    });
    try {
      final clip = await _rec.capture(onLevel: (l) => mounted ? setState(() => _level = l) : null);
      if (clip == null) {
        _error = 'Microphone permission is needed to train your voice.';
      } else {
        final p = _bio.voiceprint(clip);
        if (p == null) {
          _error = 'I couldn’t hear enough. Speak the full phrase a little louder.';
        } else if (_prints.isNotEmpty && VoiceBiometrics.cosine(p, _prints.last) < 0.7) {
          _error = 'That sounded different from the last one. Try again in the same voice.';
        } else {
          _prints.add(p);
        }
      }
    } catch (e) {
      _error = 'Recording failed: $e';
    }
    if (!mounted) return;
    setState(() => _recording = false);
    if (_prints.length == samplesNeeded) {
      await _store.saveEnrollment(_bio.enroll(_prints));
      setState(() => _askPin = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (_askPin) {
      return PinSetupScreen(
        onDone: (pin) async {
          await _store.setPin(pin);
          widget.onDone();
        },
      );
    }
    final step = _prints.length + 1;
    return Scaffold(
      appBar: AppBar(title: const Text('Train your voice')),
      body: SafeArea(
        // Fills the screen when there is room, scrolls when there isn't.
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Column(
                      children: [
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(samplesNeeded, (i) {
                            final done = i < _prints.length;
                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 250),
                              margin: const EdgeInsets.symmetric(horizontal: 4),
                              width: done ? 28 : 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: done ? TagColors.brand : Theme.of(context).colorScheme.outline,
                                borderRadius: BorderRadius.circular(5),
                              ),
                            );
                          }),
                        ),
                        const SizedBox(height: 24),
                        Text('Sample $step of $samplesNeeded', style: t.bodyMedium),
                        const SizedBox(height: 8),
                        Text('Tap the orb and say:', style: t.titleMedium),
                        const SizedBox(height: 16),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              children: [
                                Text('“$passphraseEn”', textAlign: TextAlign.center, style: t.headlineSmall),
                                const SizedBox(height: 8),
                                Text('or  “$passphraseHi”', textAlign: TextAlign.center, style: t.bodyMedium),
                              ],
                            ),
                          ),
                        ),
                        const Spacer(),
                        VoiceOrb(active: _recording, level: _level, size: 110, onTap: _record),
                        const SizedBox(height: 12),
                        Text(_recording ? 'Listening… keep speaking' : 'Tap to record', style: t.bodyMedium),
                        const SizedBox(height: 12),
                        AnimatedOpacity(
                          opacity: _error == null ? 0 : 1,
                          duration: const Duration(milliseconds: 200),
                          child: Text(
                            _error ?? '',
                            textAlign: TextAlign.center,
                            style: t.bodyMedium?.copyWith(color: TagColors.danger),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          'Use the same phrase each time, in a quiet room. '
                          'Only a numeric voiceprint is kept — never the recording.',
                          textAlign: TextAlign.center,
                          style: t.bodySmall,
                        ),
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
