import 'package:material_ui/material_ui.dart';

import '../services/assistant.dart';
import '../theme.dart';
import '../widgets/voice_orb.dart' show TagMark;
import 'settings_screen.dart';

/// A ready-made command shown as a product-style card.
class Example {
  final String cat, en, hi, badge;
  final IconData icon;
  final Color tint;
  const Example(this.cat, this.icon, this.tint, this.en, this.hi, [this.badge = '']);
}

const _examples = [
  Example('YouTube', Icons.play_circle_fill_rounded, Color(0xFFFFE3E3),
      'Search Arijit Singh songs on YouTube', 'यूट्यूब पर अरिजीत सिंह के गाने चलाओ', 'Trending'),
  Example('Apps', Icons.photo_camera_rounded, Color(0xFFFCE7F3), 'Open Instagram', 'इंस्टाग्राम खोलो', 'Popular'),
  Example('Control', Icons.swipe_up_rounded, Color(0xFFE6F0FF), 'Swipe up', 'अगली रील', 'Reels'),
  Example('Control', Icons.favorite_rounded, Color(0xFFFFE8EC), 'Like', 'लाइक करो'),
  Example('Calls', Icons.call_rounded, Color(0xFFE8F5EA), 'Call 98765 43210', 'मम्मी को कॉल करो', 'Asks first'),
  Example('Phone', Icons.flashlight_on_rounded, Color(0xFFFFF4CC), 'Torch on', 'टॉर्च जलाओ'),
  Example('Phone', Icons.volume_up_rounded, Color(0xFFEDE7FF), 'Volume up', 'आवाज़ बढ़ाओ'),
  Example('Control', Icons.arrow_back_rounded, Color(0xFFF1F1EC), 'Go back', 'वापस जाओ'),
  Example('Apps', Icons.chat_rounded, Color(0xFFE3F8EA), 'Open WhatsApp', 'व्हाट्सएप खोलो'),
  Example('YouTube', Icons.music_note_rounded, Color(0xFFFFE3E3), 'Play lofi on YouTube', 'यूट्यूब पर भजन लगाओ'),
  Example('Phone', Icons.screenshot_rounded, Color(0xFFE6F0FF), 'Take a screenshot', 'स्क्रीनशॉट लो'),
  Example('Phone', Icons.schedule_rounded, Color(0xFFF1F1EC), 'What time is it?', 'कितने बजे हैं?'),
];

const _cats = [
  ('All', Icons.grid_view_rounded),
  ('YouTube', Icons.smart_display_outlined),
  ('Apps', Icons.apps_rounded),
  ('Control', Icons.touch_app_outlined),
  ('Calls', Icons.call_outlined),
  ('Phone', Icons.phone_android_rounded),
];

class HomeScreen extends StatefulWidget {
  final Assistant assistant;
  final VoidCallback onLock;
  const HomeScreen({super.key, required this.assistant, required this.onLock});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _text = TextEditingController();
  int _tab = 0;
  String _cat = 'All';
  Assistant get a => widget.assistant;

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
    super.dispose();
  }

  void _onChange() {
    if (mounted) setState(() {});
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

  void _run(String s) {
    final v = s.trim();
    if (v.isEmpty) return;
    _text.clear();
    FocusScope.of(context).unfocus();
    a.handle(v);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _home(context),
      _HistoryTab(a),
      _CommandsTab(onRun: _run),
      SettingsScreen(assistant: a, onLock: widget.onLock, embedded: true),
    ];
    return Scaffold(
      body: Stack(children: [
        IndexedStack(index: _tab, children: pages),
        if (_tab < 2)
          Positioned(left: 0, right: 0, bottom: 96, child: Center(child: _TalkPill(a))),
        Positioned(left: 12, right: 12, bottom: 12, child: SafeArea(top: false, child: _nav())),
      ]),
    );
  }

  // ------------------------------------------------------------------ home

  Widget _home(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final shown = _cat == 'All' ? _examples : _examples.where((e) => e.cat == _cat).toList();
    final recent = a.messages.where((m) => m.from == Speaker.tag && m.chip != null).toList().reversed.take(4);

    return CustomScrollView(slivers: [
      SliverToBoxAdapter(
        child: Container(
          color: Theme.of(context).colorScheme.surface,
          child: SafeArea(
            bottom: false,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Row(children: [
                  const TagMark(size: 30),
                  const SizedBox(width: 10),
                  Expanded(child: _StatusLine(a)),
                  _LangToggle(a),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                child: TextField(
                  controller: _text,
                  onSubmitted: _run,
                  textInputAction: TextInputAction.go,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                  decoration: InputDecoration(
                    hintText: a.lang == ListenLang.hindi
                        ? 'बोलें या लिखें: “यूट्यूब पर गाने चलाओ”'
                        : 'Say or type “open YouTube”…',
                    prefixIcon: const Icon(Icons.search_rounded, size: 26),
                    suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 1, height: 26, color: Theme.of(context).colorScheme.outline),
                      IconButton(
                        tooltip: 'Speak',
                        icon: Icon(a.listening ? Icons.graphic_eq_rounded : Icons.mic_rounded,
                            color: a.listening ? TagColors.brand : null),
                        onPressed: a.toggleListening,
                      ),
                    ]),
                  ),
                ),
              ),
              SizedBox(
                height: 74,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  children: [
                    for (final (name, icon) in _cats)
                      _CatTab(
                        name: name,
                        icon: icon,
                        selected: _cat == name,
                        isNew: name == 'Control',
                        onTap: () => setState(() => _cat = name),
                      ),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
      SliverToBoxAdapter(child: _HandsFreeBanner(a)),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 22, 16, 12),
          child: Text(_cat == 'All' ? 'Try saying' : '$_cat commands',
              style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
        ),
      ),
      SliverToBoxAdapter(
        child: SizedBox(
          height: 300,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: shown.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, i) => _CommandCard(
                e: shown[i], hindi: a.lang == ListenLang.hindi, onRun: _run),
          ),
        ),
      ),
      if (recent.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 22, 16, 10),
            child: Text('Just done', style: t.titleLarge),
          ),
        ),
        SliverList.list(children: [
          for (final m in recent)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Card(
                child: ListTile(
                  leading: Icon(m.ok ? Icons.check_circle_rounded : Icons.error_rounded,
                      color: m.ok ? TagColors.brand : TagColors.danger),
                  title: Text(m.chip!, style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: m.text.isEmpty ? null : Text(m.text),
                ),
              ),
            ),
        ]),
      ],
      const SliverToBoxAdapter(child: SizedBox(height: 190)),
    ]);
  }

  Widget _nav() {
    const items = [
      (Icons.home_rounded, 'Home'),
      (Icons.history_rounded, 'History'),
      (Icons.grid_view_rounded, 'Commands'),
      (Icons.tune_rounded, 'Settings'),
    ];
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 70,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(36),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 18, offset: const Offset(0, 4))],
      ),
      child: Row(children: [
        for (var i = 0; i < items.length; i++)
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _tab = i),
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                decoration: BoxDecoration(
                  color: _tab == i ? scheme.surfaceContainerHighest : Colors.transparent,
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(items[i].$1,
                      size: 27, color: _tab == i ? TagColors.brand : scheme.onSurfaceVariant),
                  const SizedBox(height: 2),
                  Text(items[i].$2,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: _tab == i ? FontWeight.w800 : FontWeight.w600,
                          color: _tab == i ? scheme.onSurface : scheme.onSurfaceVariant)),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}

// ---------------------------------------------------------------- pieces

class _StatusLine extends StatelessWidget {
  final Assistant a;
  const _StatusLine(this.a);

  @override
  Widget build(BuildContext context) {
    final on = a.handsFree;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(on ? 'Auto mode on' : 'Tap the mic to talk',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
      Row(children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
              color: on ? TagColors.brand : Theme.of(context).colorScheme.outline,
              shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(on ? 'Listening for “Hey Tag”' : 'Background listening off',
              overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
        ),
      ]),
    ]);
  }
}

class _CatTab extends StatelessWidget {
  final String name;
  final IconData icon;
  final bool selected, isNew;
  final VoidCallback onTap;
  const _CatTab(
      {required this.name, required this.icon, required this.selected, required this.isNew, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Container(
        width: 84,
        padding: const EdgeInsets.only(top: 8),
        decoration: BoxDecoration(
          border: Border(
              bottom: BorderSide(color: selected ? scheme.onSurface : Colors.transparent, width: 4)),
        ),
        child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
          Column(children: [
            Icon(icon, size: 30, color: selected ? scheme.onSurface : scheme.onSurfaceVariant),
            const SizedBox(height: 6),
            Text(name,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected ? scheme.onSurface : scheme.onSurfaceVariant)),
          ]),
          if (isNew)
            Positioned(
              top: -6,
              right: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(color: TagColors.danger, borderRadius: BorderRadius.circular(8)),
                child: const Text('New',
                    style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
              ),
            ),
        ]),
      ),
    );
  }
}

class _HandsFreeBanner extends StatelessWidget {
  final Assistant a;
  const _HandsFreeBanner(this.a);

  @override
  Widget build(BuildContext context) {
    final on = a.handsFree;
    return Container(
      color: TagColors.bannerEdge,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF14513F), TagColors.banner]),
          borderRadius: BorderRadius.circular(18),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 10, offset: const Offset(0, 4))],
        ),
        child: Row(children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
                color: TagColors.yellow, borderRadius: BorderRadius.circular(14)),
            child: const Icon(Icons.record_voice_over_rounded, color: TagColors.ink, size: 30),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Auto mode',
                  style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              Text(
                  on
                      ? 'Say “Hey Tag, open YouTube and play Arijit Singh” — Tag stays closed.'
                      : 'Turn on to use your phone by voice, without opening Tag.',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13.5, height: 1.35)),
            ]),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => a.setHandsFree(!on),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: on ? Colors.white : TagColors.yellow,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: on ? TagColors.brand : TagColors.yellow, width: 1.5),
              ),
              child: Text(on ? 'ON' : 'Enable',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: on ? TagColors.brand : TagColors.ink)),
            ),
          ),
        ]),
      ),
    );
  }
}

class _CommandCard extends StatelessWidget {
  final Example e;
  final bool hindi;
  final ValueChanged<String> onRun;
  const _CommandCard({required this.e, required this.hindi, required this.onRun});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final say = hindi ? e.hi : e.en;
    return SizedBox(
      width: 162,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Stack(clipBehavior: Clip.none, children: [
          Container(
            height: 150,
            width: double.infinity,
            decoration: BoxDecoration(
              color: e.tint,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.outline),
            ),
            child: Icon(e.icon, size: 64, color: TagColors.ink.withValues(alpha: 0.82)),
          ),
          if (e.badge.isNotEmpty)
            Positioned(
              top: 0,
              left: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(16), bottomRight: Radius.circular(12)),
                ),
                child: Text(e.badge,
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w800, color: TagColors.danger)),
              ),
            ),
          Positioned(
            right: 8,
            bottom: -18,
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => onRun(say),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: TagColors.brand, width: 1.5),
                  ),
                  child: const Text('RUN',
                      style: TextStyle(
                          color: TagColors.brand, fontWeight: FontWeight.w900, fontSize: 15)),
                ),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 26),
        Text('“${e.en}”',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, height: 1.25)),
        const SizedBox(height: 4),
        Text(e.hi,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: TagColors.blue)),
        const Spacer(),
        Row(children: [
          Icon(Icons.bolt_rounded, size: 16, color: scheme.onSurfaceVariant),
          Text(' ${e.cat}', style: Theme.of(context).textTheme.bodySmall),
        ]),
      ]),
    );
  }
}

/// Floating green "Tap to talk" pill, like a cart button.
class _TalkPill extends StatelessWidget {
  final Assistant a;
  const _TalkPill(this.a);

  @override
  Widget build(BuildContext context) {
    final hindi = a.lang == ListenLang.hindi;
    final title = a.listening ? (hindi ? 'सुन रहा हूँ…' : 'Listening…') : (hindi ? 'बोलिए' : 'Tap to talk');
    final sub = a.listening
        ? (a.partial.isEmpty ? (hindi ? 'अब बोलिए' : 'Go ahead') : a.partial)
        : (hindi ? 'हिंदी या English' : 'Hindi or English');
    return GestureDetector(
      onTap: a.toggleListening,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 300,
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
        decoration: BoxDecoration(
          color: a.listening ? TagColors.brandDeep : TagColors.brand,
          borderRadius: BorderRadius.circular(40),
          boxShadow: [BoxShadow(color: TagColors.brand.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6))],
        ),
        child: Row(children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 52 + (a.listening ? a.level * 6 : 0),
            height: 52 + (a.listening ? a.level * 6 : 0),
            decoration: const BoxDecoration(color: TagColors.yellow, shape: BoxShape.circle),
            child: Icon(a.listening ? Icons.graphic_eq_rounded : Icons.mic_rounded,
                color: TagColors.ink, size: 28),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(title,
                  style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
              Text(sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 13.5)),
            ]),
          ),
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), shape: BoxShape.circle),
            child: Icon(a.listening ? Icons.stop_rounded : Icons.chevron_right_rounded,
                color: Colors.white, size: 30),
          ),
        ]),
      ),
    );
  }
}

class _LangToggle extends StatelessWidget {
  final Assistant a;
  const _LangToggle(this.a);

  @override
  Widget build(BuildContext context) {
    final hindi = a.lang == ListenLang.hindi;
    Widget seg(String label, bool sel, ListenLang l) => GestureDetector(
          onTap: () {
            a.lang = l;
            a.savePrefs();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: sel ? TagColors.ink : Colors.transparent,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(label,
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: sel ? Colors.white : Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: TagColors.yellow,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        seg('EN', !hindi, ListenLang.english),
        seg('हिं', hindi, ListenLang.hindi),
      ]),
    );
  }
}

// ------------------------------------------------------------- other tabs

class _HistoryTab extends StatelessWidget {
  final Assistant a;
  const _HistoryTab(this.a);

  @override
  Widget build(BuildContext context) {
    final items = a.messages.reversed.toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        actions: [
          IconButton(tooltip: 'Clear', icon: const Icon(Icons.delete_sweep_outlined), onPressed: a.clear),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 200),
        itemCount: items.length,
        itemBuilder: (_, i) => _Bubble(items[i]),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final ChatMessage m;
  const _Bubble(this.m);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final user = m.from == Speaker.user;
    if (user) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(top: 10, left: 60),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          decoration: BoxDecoration(color: TagColors.yellow, borderRadius: BorderRadius.circular(18)),
          child: Text(m.text,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: TagColors.ink)),
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.only(top: 10, right: 40),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outline),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (m.chip != null)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(m.ok ? Icons.check_circle_rounded : Icons.error_rounded,
                size: 17, color: m.ok ? TagColors.brand : TagColors.danger),
            const SizedBox(width: 6),
            Flexible(
              child: Text(m.chip!,
                  style: TextStyle(
                      fontWeight: FontWeight.w800, color: m.ok ? TagColors.brand : TagColors.danger)),
            ),
          ]),
        if (m.chip != null && m.text.isNotEmpty) const SizedBox(height: 6),
        if (m.text.isNotEmpty) Text(m.text, style: Theme.of(context).textTheme.bodyLarge),
      ]),
    );
  }
}

class _CommandsTab extends StatelessWidget {
  final ValueChanged<String> onRun;
  const _CommandsTab({required this.onRun});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('All commands')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
        children: [
          for (final (cat, _) in _cats.skip(1)) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
              child: Text(cat, style: Theme.of(context).textTheme.titleLarge),
            ),
            for (final e in _examples.where((x) => x.cat == cat))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    leading: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(color: e.tint, borderRadius: BorderRadius.circular(12)),
                      child: Icon(e.icon, color: TagColors.ink),
                    ),
                    title: Text(e.en, style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text(e.hi,
                        style: const TextStyle(color: TagColors.blue, fontWeight: FontWeight.w700)),
                    trailing: OutlinedButton(onPressed: () => onRun(e.en), child: const Text('RUN')),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
