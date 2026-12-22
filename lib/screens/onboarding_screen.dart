import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/voice_orb.dart';

class OnboardingScreen extends StatelessWidget {
  final VoidCallback onStart;
  final VoidCallback? onSkip;
  const OnboardingScreen({super.key, required this.onStart, this.onSkip});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const TagMark(),
                const Spacer(),
                const Center(child: VoiceOrb(active: false, size: 96)),
                const SizedBox(height: 28),
                Text('Your phone,\nby voice.', style: t.displaySmall),
                const SizedBox(height: 12),
                Text('Tag is a personal assistant that listens in English and हिंदी, '
                    'and does things for you — open apps, search YouTube, place calls, '
                    'and swipe through Instagram hands-free.', style: t.bodyLarge),
                const SizedBox(height: 28),
                const _Feature(Icons.record_voice_over_outlined, 'Voice match',
                    'Only your voice unlocks Tag. Your voiceprint stays encrypted on this device.'),
                const _Feature(Icons.touch_app_outlined, 'Real device control',
                    'Swipe, tap, like, back, home — in any app, through Android Accessibility.'),
                const _Feature(Icons.translate_rounded, 'Hindi + English',
                    '“Swipe up”, “अगली रील”, “Instagram kholo” — all understood.'),
                const Spacer(),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(onPressed: onStart, child: const Text('Train my voice')),
                ),
                if (kIsWeb && onSkip != null)
                  Center(
                    child: TextButton(
                      onPressed: onSkip,
                      child: const Text('Skip — try the assistant demo',
                          style: TextStyle(color: TagColors.clayDeep)),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _Feature extends StatelessWidget {
  final IconData icon;
  final String title, body;
  const _Feature(this.icon, this.title, this.body);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
              color: TagColors.clay.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, size: 20, color: TagColors.clayDeep),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: t.titleMedium),
            const SizedBox(height: 2),
            Text(body, style: t.bodyMedium),
          ]),
        ),
      ]),
    );
  }
}
