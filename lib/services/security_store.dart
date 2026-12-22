import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'voice_biometrics.dart';

/// Secrets live in Android Keystore-backed encrypted storage:
///  * the voiceprint template + acceptance threshold
///  * a salted, iterated SHA-256 hash of the backup PIN (never the PIN)
///  * the failed-attempt counter and lockout deadline
class SecurityStore {
  static const _s = FlutterSecureStorage();
  static const maxAttempts = 5;
  static const lockout = Duration(minutes: 2);

  Future<bool> get isEnrolled async => (await _s.read(key: 'voice_template')) != null;
  Future<bool> get hasPin async => (await _s.read(key: 'pin_hash')) != null;

  Future<void> saveEnrollment(Enrollment e) async {
    await _s.write(key: 'voice_template', value: jsonEncode(e.template));
    await _s.write(key: 'voice_threshold', value: e.threshold.toString());
  }

  Future<Enrollment?> loadEnrollment() async {
    final t = await _s.read(key: 'voice_template');
    final th = await _s.read(key: 'voice_threshold');
    if (t == null || th == null) return null;
    return Enrollment((jsonDecode(t) as List).cast<num>().map((e) => e.toDouble()).toList(),
        double.parse(th));
  }

  Future<void> setPin(String pin) async {
    final salt = base64Encode(List<int>.generate(16, (_) => Random.secure().nextInt(256)));
    await _s.write(key: 'pin_salt', value: salt);
    await _s.write(key: 'pin_hash', value: _hash(pin, salt));
  }

  Future<bool> checkPin(String pin) async {
    final salt = await _s.read(key: 'pin_salt');
    final hash = await _s.read(key: 'pin_hash');
    if (salt == null || hash == null) return false;
    return _constantTimeEquals(_hash(pin, salt), hash);
  }

  /// Remaining lockout, or null when attempts are allowed.
  Future<Duration?> lockedFor() async {
    final until = int.tryParse(await _s.read(key: 'locked_until') ?? '');
    if (until == null) return null;
    final left = DateTime.fromMillisecondsSinceEpoch(until).difference(DateTime.now());
    return left.isNegative ? null : left;
  }

  Future<int> registerFailure() async {
    final n = (int.tryParse(await _s.read(key: 'fails') ?? '0') ?? 0) + 1;
    if (n >= maxAttempts) {
      await _s.write(
          key: 'locked_until', value: DateTime.now().add(lockout).millisecondsSinceEpoch.toString());
      await _s.write(key: 'fails', value: '0');
      return 0;
    }
    await _s.write(key: 'fails', value: '$n');
    return maxAttempts - n;
  }

  Future<void> registerSuccess() async {
    await _s.delete(key: 'fails');
    await _s.delete(key: 'locked_until');
  }

  Future<void> wipe() => _s.deleteAll();

  String _hash(String pin, String salt) {
    List<int> bytes = utf8.encode('$salt:$pin');
    for (var i = 0; i < 10000; i++) {
      bytes = sha256.convert(bytes).bytes;
    }
    return base64Encode(bytes);
  }

  bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var r = 0;
    for (var i = 0; i < a.length; i++) {
      r |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return r == 0;
  }
}
