import 'package:material_ui/material_ui.dart';

import 'background.dart';
import 'screens/enroll_screen.dart';
import 'screens/home_screen.dart';
import 'screens/lock_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/splash_screen.dart';
import 'services/assistant.dart';
import 'services/security_store.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TagApp());
}

/// Entry point for the hands-free service's background engine.
@pragma('vm:entry-point')
Future<void> tagBackgroundMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  await runBackground();
}

enum Stage { loading, onboarding, enrolling, locked, ready }

class TagApp extends StatefulWidget {
  const TagApp({super.key});

  @override
  State<TagApp> createState() => _TagAppState();
}

class _TagAppState extends State<TagApp> with WidgetsBindingObserver {
  final _assistant = Assistant();
  final _store = SecurityStore();
  Stage _stage = Stage.loading;
  DateTime? _pausedAt;
  late bool _dark;

  /// Re-lock when Tag has been in the background longer than this.
  static const _relockAfter = Duration(minutes: 5);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _dark = _assistant.darkMode;
    // Rebuild the whole app only when the theme changes; every screen
    // listens for what it shows by itself.
    _assistant.addListener(() {
      if (_assistant.darkMode != _dark) setState(() => _dark = _assistant.darkMode);
    });
    _boot();
  }

  Future<void> _boot() async {
    await Future.wait([
      _assistant.init().timeout(const Duration(seconds: 6), onTimeout: () {}),
      Future<void>.delayed(const Duration(milliseconds: 900)), // let the brand animation finish
    ]);
    final enrolled = await _store.isEnrolled;
    if (mounted) setState(() => _stage = enrolled ? Stage.locked : Stage.onboarding);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) _pausedAt = DateTime.now();
    if (s == AppLifecycleState.resumed && _stage != Stage.loading) _assistant.onResume();
    if (s == AppLifecycleState.resumed && _pausedAt != null && _stage == Stage.ready) {
      if (DateTime.now().difference(_pausedAt!) > _relockAfter) _lock();
    }
  }

  Future<void> _lock() async {
    final enrolled = await _store.isEnrolled;
    setState(() => _stage = enrolled ? Stage.locked : Stage.onboarding);
  }

  static final _light = TagTheme.light(), _night = TagTheme.dark();

  @override
  Widget build(BuildContext context) {
    _assistant.unlocked = _stage == Stage.ready;
    final Widget page = switch (_stage) {
      Stage.loading => const SplashScreen(),
      Stage.onboarding => OnboardingScreen(
          onStart: () => setState(() => _stage = Stage.enrolling),
          onSkip: () => setState(() => _stage = Stage.ready)),
      Stage.enrolling => EnrollScreen(onDone: () => setState(() => _stage = Stage.ready)),
      Stage.locked => LockScreen(onUnlocked: () => setState(() => _stage = Stage.ready)),
      Stage.ready => HomeScreen(assistant: _assistant, onLock: _lock),
    };
    return MaterialApp(
      title: 'Tag',
      debugShowCheckedModeBanner: false,
      theme: _light,
      darkTheme: _night,
      themeMode: _dark ? ThemeMode.dark : ThemeMode.light,
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 380),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(
              position: Tween(begin: const Offset(0, 0.025), end: Offset.zero).animate(a), child: child),
        ),
        child: KeyedSubtree(key: ValueKey(_stage), child: page),
      ),
    );
  }
}
