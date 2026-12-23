import 'dart:async';
import 'dart:typed_data';

import 'package:record/record.dart';

import 'device_controller.dart';
import 'voice_biometrics.dart';

/// Records a short raw PCM16 clip of the pass-phrase for enrollment/verify.
class VoiceRecorder {
  final _rec = AudioRecorder();

  Future<bool> ensurePermission() => _rec.hasPermission();

  /// Records for [duration]; [onLevel] gets 0..1 loudness for the UI.
  Future<Float64List?> capture(
      {Duration duration = const Duration(milliseconds: 3200), void Function(double)? onLevel}) async {
    if (!await _rec.hasPermission()) return null;
    // Auto mode lets go of the microphone while the passphrase is recorded.
    final device = DeviceController();
    await device.pauseListening(duration + const Duration(seconds: 3));
    try {
      return await _capture(duration, onLevel);
    } finally {
      await device.pauseListening(Duration.zero);
    }
  }

  Future<Float64List?> _capture(Duration duration, void Function(double)? onLevel) async {
    final bytes = BytesBuilder(copy: false);
    final stream = await _rec.startStream(const RecordConfig(
      encoder: AudioEncoder.pcm16bits,
      sampleRate: VoiceBiometrics.sampleRate,
      numChannels: 1,
      autoGain: false,
      echoCancel: false,
      noiseSuppress: true,
    ));
    final sub = stream.listen(bytes.add);
    StreamSubscription<Amplitude>? amp;
    if (onLevel != null) {
      amp = _rec.onAmplitudeChanged(const Duration(milliseconds: 80)).listen((a) {
        onLevel(((a.current + 50) / 50).clamp(0.0, 1.0));
      });
    }
    await Future<void>.delayed(duration);
    await _rec.stop();
    await amp?.cancel();
    await sub.cancel();
    onLevel?.call(0);
    return VoiceBiometrics.pcm16ToFloat(bytes.takeBytes());
  }

  Future<void> dispose() => _rec.dispose();
}
