import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/voice_orb.dart';

/// Full-bleed yellow brand splash, shown while Tag boots.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))
    ..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fade = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: TagColors.yellow,
        body: Center(
          child: FadeTransition(
            opacity: fade,
            child: ScaleTransition(
              scale: Tween(begin: 0.92, end: 1.0).animate(fade),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const TagMark(size: 104, ink: TagColors.ink),
                const SizedBox(height: 14),
                const Text('India’s Voice Assistant',
                    style: TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w600, color: TagColors.ink)),
                const SizedBox(height: 28),
                Container(
                  width: 240,
                  height: 1,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      TagColors.ink.withValues(alpha: 0),
                      TagColors.ink.withValues(alpha: 0.18),
                      TagColors.ink.withValues(alpha: 0),
                    ]),
                  ),
                ),
                const SizedBox(height: 28),
                const Text('HINDI  •  ENGLISH',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 4,
                        color: TagColors.ink)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
