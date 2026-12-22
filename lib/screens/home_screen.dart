import 'package:material_ui/material_ui.dart';

import '../services/assistant.dart';
import '../theme.dart';
import '../widgets/voice_orb.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  final Assistant assistant;
  final VoidCallback onLock;
  const HomeScreen({super.key, required this.assistant, required this.onLock});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  Assistant get a => widget.assistant;

  static const _suggestions = [
    'Open Instagram',
    'Swipe up',
    'यूट्यूब पर अरिजीत सिंह के गाने चलाओ',
    'Call 98765 43210',
    'Volume badhao',
    'Like karo',
    'Torch on',
    'Go back',
    'What time is it?',
  ];

  @override
  void initState() {
    super.initState();
    a.addListener(_onChange);
    a.confirm = _confirm;
    a.onLockRequested = widget.onLock;
  }

  @override
  void dispose() {
    a.removeListener(_onChange);
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onChange() {
    if (!mounted) return;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Future<bool> _confirm(String title, String body) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Confirm')),
          ],
        ),
      ) ??
      false;

  void _send([String? s]) {
    final v = (s ?? _text.text).trim();
    if (v.isEmpty) return;
    _text.clear();
    a.handle(v);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const TagMark(size: 24),
        actions: [
          _LangToggle(a),
          IconButton(
              tooltip: 'Lock Tag', icon: const Icon(Icons.lock_outline_rounded), onPressed: widget.onLock),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => SettingsScreen(assistant: a, onLock: widget.onLock))),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(children: [
              if (a.device.simulated)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                      color: TagColors.clay.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(12)),
                  child: Text(
                      'Browser demo — speech and replies are real; phone actions are simulated. '
                      'Install the Android app for full device control.',
                      style: t.bodySmall?.copyWith(color: TagColors.clayDeep)),
                ),
              Expanded(
                child: ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  itemCount: a.messages.length + (a.partial.isNotEmpty ? 1 : 0),
                  itemBuilder: (_, i) {
                    if (i == a.messages.length) {
                      return _Bubble(ChatMessage(Speaker.user, a.partial), pending: true);
                    }
                    return _Bubble(a.messages[i]);
                  },
                ),
              ),
              SizedBox(
                height: 44,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: _suggestions.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => ActionChip(
                    label: Text(_suggestions[i]),
                    onPressed: () => _send(_suggestions[i]),
                    backgroundColor: scheme.surface,
                    side: BorderSide(color: scheme.outline),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              VoiceOrb(active: a.listening, level: a.level, size: 76, onTap: a.toggleListening),
              Text(
                a.listening
                    ? (a.lang == ListenLang.hindi ? 'सुन रहा हूँ…' : 'Listening…')
                    : (a.lang == ListenLang.hindi ? 'बोलने के लिए टैप करें' : 'Tap to speak'),
                style: t.bodySmall,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: TextField(
                  controller: _text,
                  onSubmitted: _send,
                  textInputAction: TextInputAction.send,
                  decoration: InputDecoration(
                    hintText: 'Or type a command…',
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.arrow_upward_rounded),
                      color: TagColors.clay,
                      onPressed: _send,
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _LangToggle extends StatelessWidget {
  final Assistant a;
  const _LangToggle(this.a);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: SegmentedButton<ListenLang>(
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(
          visualDensity: VisualDensity.compact,
          selectedBackgroundColor: TagColors.clay,
          selectedForegroundColor: Colors.white,
          side: BorderSide(color: Theme.of(context).colorScheme.outline),
        ),
        segments: const [
          ButtonSegment(value: ListenLang.english, label: Text('EN')),
          ButtonSegment(value: ListenLang.hindi, label: Text('हिं')),
        ],
        selected: {a.lang},
        onSelectionChanged: (s) {
          a.lang = s.first;
          a.savePrefs();
        },
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final ChatMessage m;
  final bool pending;
  const _Bubble(this.m, {this.pending = false});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final user = m.from == Speaker.user;

    final chip = m.chip == null
        ? null
        : Container(
            margin: EdgeInsets.only(bottom: m.text.isEmpty ? 0 : 6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: (m.ok ? TagColors.success : TagColors.danger).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(m.ok ? Icons.check_circle_outline_rounded : Icons.error_outline_rounded,
                  size: 15, color: m.ok ? TagColors.success : TagColors.danger),
              const SizedBox(width: 6),
              Text(m.chip!,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: m.ok ? TagColors.success : TagColors.danger)),
            ]),
          );

    if (user) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(top: 10, left: 60),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text(m.text,
              style: t.bodyLarge?.copyWith(
                  color: pending ? scheme.onSurfaceVariant : null,
                  fontStyle: pending ? FontStyle.italic : null)),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 14, right: 40),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          margin: const EdgeInsets.only(top: 6, right: 12),
          width: 10,
          height: 10,
          decoration: const BoxDecoration(color: TagColors.clay, shape: BoxShape.circle),
        ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ?chip,
            if (m.text.isNotEmpty) Text(m.text, style: t.bodyLarge),
          ]),
        ),
      ]),
    );
  }
}
