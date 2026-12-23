import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Bridge to the native Android side (MainActivity + TagAccessibilityService).
/// On the web demo every call is simulated so the full flow can be tried in a
/// browser.
class DeviceController {
  static const _ch = MethodChannel('tag/device');

  /// Called when the native accessibility button captured a voice command
  /// while Tag was in the background (e.g. user is inside Instagram).
  void setBackgroundCommandHandler(Future<void> Function(String text) handler) {
    if (kIsWeb) return;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'backgroundCommand') await handler(call.arguments as String);
    });
  }

  bool get simulated => kIsWeb || defaultTargetPlatform != TargetPlatform.android;

  Future<bool> _invoke(String method, [Map<String, dynamic>? args]) async {
    if (simulated) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      return true;
    }
    try {
      return (await _ch.invokeMethod<bool>(method, args)) ?? false;
    } on PlatformException catch (e) {
      debugPrint('Tag native error: ${e.code} ${e.message}');
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> isAccessibilityEnabled() async =>
      simulated ? true : await _invoke('isAccessibilityEnabled');
  Future<void> openAccessibilitySettings() => _invoke('openAccessibilitySettings');

  Future<bool> gesture(String direction) => _invoke('swipe', {'direction': direction});
  Future<bool> tapCenter({bool double = false}) => _invoke('tap', {'double': double});
  Future<bool> tapText(String text) => _invoke('tapText', {'text': text});
  Future<bool> globalAction(String action) => _invoke('globalAction', {'action': action});

  /// [name] is what the user said, used to find the app by its label when
  /// the package isn't installed under the expected id.
  Future<bool> openApp(String packageOrAction, {String? name}) =>
      _invoke('openApp', {'target': packageOrAction, 'name': name ?? ''});
  /// Opens the real YouTube app, searches [q] and starts the top video.
  Future<bool> youtubePlay(String q) => _invoke('youtube', {'query': q, 'play': true});
  Future<bool> webSearch(String q) => _invoke('webSearch', {'query': q});
  Future<bool> call(String number, {bool dialOnly = false}) =>
      _invoke('call', {'number': number, 'dialOnly': dialOnly});
  Future<String?> findContact(String name) async {
    if (simulated) return null;
    try {
      return await _ch.invokeMethod<String>('findContact', {'name': name});
    } catch (_) {
      return null;
    }
  }

  Future<bool> whatsapp(String number, String text) =>
      _invoke('whatsapp', {'number': number, 'text': text});
  Future<bool> volume(String direction) => _invoke('volume', {'direction': direction});
  Future<bool> torch(bool on) => _invoke('torch', {'on': on});

  /// 'pause', 'play', 'next' or 'previous' in whatever app is playing.
  Future<bool> media(String action) => _invoke('media', {'action': action});

  /// Frees the microphone for the app itself; zero gives it back.
  Future<void> pauseListening(Duration d) async {
    if (!simulated) await _invoke('pauseListening', {'ms': d.inMilliseconds});
  }

  /// Phones that save battery aggressively stop Auto mode after a while.
  Future<bool> isBatteryUnrestricted() async => simulated ? true : await _invoke('isBatteryUnrestricted');
  Future<void> requestBatteryUnrestricted() => _invoke('requestBatteryUnrestricted');

  // Hands-free (always-listening foreground service).
  Future<bool> startHandsFree() => _invoke('startHandsFree');
  Future<bool> stopHandsFree() => _invoke('stopHandsFree');
  Future<bool> isHandsFreeRunning() async => simulated ? false : await _invoke('isHandsFreeRunning');
}
