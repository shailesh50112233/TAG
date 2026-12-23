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
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: TagColors.yellow,
      body: Column(
        children: [
          // Yellow brand header.
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
              child: Column(
                children: [
                  const TagMark(size: 56, ink: TagColors.ink),
                  const SizedBox(height: 6),
                  const Text(
                    'India’s Voice Assistant',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: TagColors.ink),
                  ),
                  const SizedBox(height: 18),
                  const VoiceOrb(active: false, size: 84),
                ],
              ),
            ),
          ),
          // White sheet with the pitch.
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: SafeArea(
                top: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 26, 24, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: ListView(
                              padding: EdgeInsets.zero,
                              children: [
                                Text('Your phone,\nby voice.', style: t.displaySmall),
                                const SizedBox(height: 18),
                                const _Feature(
                                  Icons.record_voice_over_rounded,
                                  'Voice match',
                                  'Only your voice unlocks Tag. Your voiceprint stays encrypted on this phone.',
                                ),
                                const _Feature(
                                  Icons.bolt_rounded,
                                  'Auto mode',
                                  '“Hey, play YouTube” or “hey swipe up” from any app. No need to open Tag.',
                                ),
                                const _Feature(
                                  Icons.translate_rounded,
                                  'Hindi + English',
                                  '“Swipe up”, “अगली रील”, “Instagram kholo” — all understood.',
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(onPressed: onStart, child: const Text('Train my voice')),
                          ),
                          if (kIsWeb && onSkip != null)
                            Center(
                              child: TextButton(
                                onPressed: onSkip,
                                child: const Text(
                                  'Skip — try the assistant demo',
                                  style: TextStyle(color: TagColors.brand, fontWeight: FontWeight.w800),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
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
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: TagColors.yellowSoft, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, size: 22, color: TagColors.ink),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(body, style: t.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
