import 'package:material_ui/material_ui.dart';

import '../services/assistant.dart';
import '../services/security_store.dart';
import '../theme.dart';

class SettingsScreen extends StatefulWidget {
  final Assistant assistant;
  final VoidCallback onLock;
  final bool embedded; // shown as a bottom-nav tab rather than a pushed page
  const SettingsScreen({super.key, required this.assistant, required this.onLock, this.embedded = false});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with WidgetsBindingObserver {
  bool? _accessibility;
  Assistant get a => widget.assistant;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final v = await a.device.isAccessibilityEnabled();
    if (mounted) setState(() => _accessibility = v);
  }

  Future<void> _reset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Erase voiceprint and PIN?'),
        content: const Text('You’ll need to train your voice again.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: TagColors.danger),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Erase')),
        ],
      ),
    );
    if (ok == true) {
      await SecurityStore().wipe();
      if (!mounted) return;
      if (!widget.embedded) Navigator.of(context).pop();
      widget.onLock();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget section(String s) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 24, 4, 8),
          child: Text(s.toUpperCase(),
              style: t.labelSmall?.copyWith(letterSpacing: 1.1, color: TagColors.brandDeep)),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(padding: EdgeInsets.fromLTRB(16, 0, 16, widget.embedded ? 120 : 32), children: [
            section('Device control'),
            Card(
              child: ListTile(
                leading: Icon(
                    _accessibility == true ? Icons.check_circle_rounded : Icons.accessibility_new_rounded,
                    color: _accessibility == true ? TagColors.success : TagColors.brand),
                title: const Text('Accessibility service'),
                subtitle: Text(_accessibility == true
                    ? 'On — Tag can swipe, tap and navigate in any app. Press the accessibility button to talk to Tag from inside other apps.'
                    : 'Off — required for swipe, tap, back, home and lock.'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: a.device.openAccessibilitySettings,
              ),
            ),
            section('Auto mode'),
            Card(
              child: Column(children: [
                SwitchListTile(
                  title: const Text('Auto mode'),
                  subtitle: const Text(
                      'Say “Hey Tag …” any time, like Siri or Gemini — Tag closed, screen off or locked. Shows a notification while on.'),
                  value: a.handsFree,
                  onChanged: (v) async {
                    await a.setHandsFree(v);
                    if (mounted) setState(() {});
                  },
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Only respond after “Hey Tag”'),
                  subtitle: const Text(
                      'Off: just say “open Instagram” or “unlock my phone”. On: Tag ignores anything that doesn’t start with “Hey Tag”.'),
                  value: a.requireWake,
                  onChanged: (v) => setState(() {
                    a.requireWake = v;
                    a.savePrefs();
                  }),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Voice match before unlocking'),
                  subtitle: const Text(
                      'Extra check: when the phone is locked, Tag vibrates and listens for your pass-phrase before it opens the unlock screen.'),
                  value: a.voiceWhenLocked,
                  onChanged: (v) => setState(() {
                    a.voiceWhenLocked = v;
                    a.savePrefs();
                  }),
                ),
              ]),
            ),
            section('Voice'),
            Card(
              child: Column(children: [
                ListTile(
                  title: const Text('Listening language'),
                  trailing: DropdownButton<ListenLang>(
                    value: a.lang,
                    underline: const SizedBox(),
                    items: const [
                      DropdownMenuItem(value: ListenLang.english, child: Text('English (India)')),
                      DropdownMenuItem(value: ListenLang.hindi, child: Text('हिंदी')),
                    ],
                    onChanged: (v) => setState(() {
                      a.lang = v!;
                      a.savePrefs();
                    }),
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Speak replies'),
                  value: a.speakReplies,
                  onChanged: (v) => setState(() {
                    a.speakReplies = v;
                    a.savePrefs();
                  }),
                ),
              ]),
            ),
            section('Security'),
            Card(
              child: Column(children: [
                SwitchListTile(
                  title: const Text('Confirm calls and messages'),
                  subtitle: const Text('Ask before Tag contacts anyone'),
                  value: a.confirmSensitive,
                  onChanged: (v) => setState(() {
                    a.confirmSensitive = v;
                    a.savePrefs();
                  }),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.lock_outline_rounded),
                  title: const Text('Lock Tag now'),
                  onTap: () {
                    if (!widget.embedded) Navigator.of(context).pop();
                    widget.onLock();
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded, color: TagColors.danger),
                  title: const Text('Erase voiceprint & retrain', style: TextStyle(color: TagColors.danger)),
                  onTap: _reset,
                ),
              ]),
            ),
            section('Appearance'),
            Card(
              child: SwitchListTile(
                title: const Text('Dark theme'),
                value: a.darkMode,
                onChanged: (v) => setState(() {
                  a.darkMode = v;
                  a.savePrefs();
                }),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Privacy: your voiceprint is a list of numbers stored encrypted in the Android Keystore. '
              'Recordings are never saved or uploaded. Tag acts only while unlocked, and the accessibility '
              'service performs gestures only when you give a command.',
              style: t.bodySmall,
            ),
          ]),
        ),
      ),
    );
  }
}
