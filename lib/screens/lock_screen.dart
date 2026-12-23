import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/security_store.dart';
import '../services/voice_biometrics.dart';
import '../services/voice_recorder.dart';
import '../theme.dart';
import '../widgets/voice_orb.dart';
import 'enroll_screen.dart' show passphraseEn;
import 'pin_pad.dart';

/// Voice-match unlock with PIN fallback and attempt lockout.
class LockScreen extends StatefulWidget {
  final VoidCallback onUnlocked;
  const LockScreen({super.key, required this.onUnlocked});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _rec = VoiceRecorder();
  final _bio = VoiceBiometrics();
  final _store = SecurityStore();
  bool _listening = false, _usePin = false;
  double _level = 0;
  String _pin = '';
  String? _message, _pinError;
  Duration? _locked;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _refreshLock();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _rec.dispose();
    super.dispose();
  }

  Future<void> _refreshLock() async {
    final l = await _store.lockedFor();
    if (!mounted) return;
    setState(() => _locked = l);
    _tick?.cancel();
    if (l != null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) => _refreshLock());
    }
  }

  Future<void> _fail(String why) async {
    final left = await _store.registerFailure();
    await _refreshLock();
    if (!mounted) return;
    setState(() => _message = left == 0 ? 'Too many attempts.' : '$why  $left attempts left.');
  }

  Future<void> _verifyVoice() async {
    if (_listening || _locked != null) return;
    setState(() {
      _listening = true;
      _message = null;
    });
    try {
      final clip = await _rec.capture(onLevel: (l) => mounted ? setState(() => _level = l) : null);
      final e = await _store.loadEnrollment();
      final p = clip == null ? null : _bio.voiceprint(clip);
      if (!mounted) return;
      setState(() => _listening = false);
      if (e == null) return;
      if (p == null) {
        setState(() => _message = 'Didn’t catch that — say the full phrase.');
        return;
      }
      final score = VoiceBiometrics.cosine(p, e.template);
      if (score >= e.threshold) {
        await _store.registerSuccess();
        widget.onUnlocked();
      } else {
        await _fail('Voice didn’t match.');
      }
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _listening = false;
        _message = 'Microphone unavailable. Use your PIN.';
      });
    }
  }

  Future<void> _pinChanged(String v) async {
    setState(() {
      _pin = v;
      _pinError = null;
    });
    if (v.length < 4) return;
    if (await _store.checkPin(v)) {
      await _store.registerSuccess();
      widget.onUnlocked();
    } else {
      final left = await _store.registerFailure();
      await _refreshLock();
      if (!mounted) return;
      setState(() {
        _pin = '';
        _pinError = left == 0 ? 'Locked for a while' : 'Wrong PIN · $left left';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final locked = _locked;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
              child: Column(children: [
                const Align(alignment: Alignment.centerLeft, child: TagMark()),
                const Spacer(),
                if (locked != null) ...[
                  const Icon(Icons.lock_clock_outlined, size: 48, color: TagColors.danger),
                  const SizedBox(height: 16),
                  Text('Tag is locked', style: t.headlineSmall),
                  const SizedBox(height: 8),
                  Text('Too many failed attempts. Try again in ${locked.inSeconds + 1}s.',
                      style: t.bodyMedium, textAlign: TextAlign.center),
                ] else if (_usePin) ...[
                  Text('Enter your PIN', style: t.headlineSmall),
                  const SizedBox(height: 24),
                  PinPad(value: _pin, onChanged: _pinChanged, error: _pinError),
                ] else ...[
                  Text('Welcome back', style: t.displaySmall),
                  const SizedBox(height: 10),
                  Text('Tap the orb and say\n“$passphraseEn”',
                      textAlign: TextAlign.center, style: t.bodyLarge),
                  const SizedBox(height: 36),
                  VoiceOrb(
                      active: _listening,
                      level: _level,
                      size: 120,
                      icon: Icons.fingerprint_rounded,
                      onTap: _verifyVoice),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 40,
                    child: Text(_listening ? 'Listening…' : (_message ?? ''),
                        textAlign: TextAlign.center,
                        style: t.bodyMedium?.copyWith(
                            color: _message != null && !_listening ? TagColors.danger : null)),
                  ),
                ],
                const Spacer(),
                if (locked == null)
                  TextButton(
                    onPressed: () => setState(() {
                      _usePin = !_usePin;
                      _pin = '';
                      _pinError = null;
                    }),
                    child: Text(_usePin ? 'Use my voice instead' : 'Use PIN instead',
                        style: const TextStyle(color: TagColors.brandDeep)),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
