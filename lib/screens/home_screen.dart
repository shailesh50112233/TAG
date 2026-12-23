import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/assistant.dart';
import '../theme.dart';
import '../widgets/motion.dart';
import 'settings_screen.dart';

/// A ready-made command shown as a product-style card.
class Example {
  final String cat, en, hi;
  final IconData icon;
  final Color tint, deep;
  const Example(this.cat, this.icon, this.tint, this.deep, this.en, this.hi);
}

const _red = (Color(0xFFFFE9E6), Color(0xFFD9372B));
const _pink = (Color(0xFFFDE8F2), Color(0xFFC2297A));
const _blue = (Color(0xFFE6F0FF), Color(0xFF2563D9));
const _green = (Color(0xFFE5F6E8), Color(0xFF0C831F));
const _amber = (Color(0xFFFFF3CF), Color(0xFFA06A00));
const _violet = (Color(0xFFEFE9FF), Color(0xFF6641D6));

final _examples = [
  Example('YouTube', Icons.play_circle_fill_rounded, _red.$1, _red.$2, 'Hey, play Arijit Singh song',
      'हे, अरिजीत सिंह का गाना चलाओ'),
  Example('Reels', Icons.swipe_up_rounded, _blue.$1, _blue.$2, 'Hey swipe up', 'हे, नेक्स्ट रील'),
  Example('Apps', Icons.smart_display_rounded, _red.$1, _red.$2, 'Hey, play YouTube', 'हे, यूट्यूब लगा दो'),
  Example('Apps', Icons.photo_camera_rounded, _pink.$1, _pink.$2, 'Open Instagram', 'इंस्टाग्राम खोलो'),
  Example('Reels', Icons.favorite_rounded, _pink.$1, _pink.$2, 'Hey, like this reel', 'हे, लाइक करो'),
  Example('Phone', Icons.lock_open_rounded, _green.$1, _green.$2, 'Unlock my phone', 'फ़ोन अनलॉक करो'),
  Example('Music', Icons.pause_circle_filled_rounded, _violet.$1, _violet.$2, 'Hey pause', 'हे, गाना बंद करो'),
  Example('Reels', Icons.swipe_down_rounded, _blue.$1, _blue.$2, 'Hey, previous reel', 'हे, पिछली रील'),
  Example('Music', Icons.skip_next_rounded, _violet.$1, _violet.$2, 'Hey, next song', 'हे, अगला गाना'),
  Example('Apps', Icons.chat_rounded, _green.$1, _green.$2, 'Open WhatsApp', 'व्हाट्सएप खोलो'),
  Example('Phone', Icons.flashlight_on_rounded, _amber.$1, _amber.$2, 'Torch on', 'टॉर्च जलाओ'),
  Example('Phone', Icons.volume_up_rounded, _violet.$1, _violet.$2, 'Volume up', 'आवाज़ बढ़ाओ'),
  Example('Phone', Icons.arrow_back_rounded, _amber.$1, _amber.$2, 'Go back', 'वापस जाओ'),
  Example('Calls', Icons.call_rounded, _green.$1, _green.$2, 'Hey, call Rahul', 'हे, राहुल को कॉल करो'),
  Example('YouTube', Icons.temple_hindu_rounded, _amber.$1, _amber.$2, 'Play Hanuman Chalisa',
      'हनुमान चालीसा चलाओ'),
  Example('Phone', Icons.screenshot_rounded, _blue.$1, _blue.$2, 'Take a screenshot', 'स्क्रीनशॉट लो'),
];

final _cats = [
  ('All', Icons.apps_rounded, _amber),
  ('Reels', Icons.swipe_up_rounded, _blue),
  ('YouTube', Icons.play_arrow_rounded, _red),
  ('Music', Icons.music_note_rounded, _violet),
  ('Apps', Icons.grid_view_rounded, _pink),
  ('Phone', Icons.phone_android_rounded, _amber),
  ('Calls', Icons.call_rounded, _green),
];

class HomeScreen extends StatefulWidget {
  final Assistant assistant;
  final VoidCallback onLock;
  const HomeScreen({super.key, required this.assistant, required this.onLock});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  Assistant get a => widget.assistant;

  @override
  void initState() {
    super.initState();
    a.confirm = _confirm;
    a.onLockRequested = widget.onLock;
  }

  Future<bool> _confirm(String title, String body) async =>
      mounted &&
      (await showDialog<bool>(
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
          false);

  void _run(String s) {
    final v = s.trim();
    if (v.isEmpty) return;
    FocusScope.of(context).unfocus();
    a.handle(v);
  }

  late final _pages = [
    _HomeTab(assistant: a, onRun: _run),
    _HistoryTab(a),
    _CommandsTab(onRun: _run),
    SettingsScreen(assistant: a, onLock: widget.onLock, embedded: true),
  ];

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return PopScope(
      canPop: _tab == 0, // back goes to Home first, then leaves
      onPopInvokedWithResult: (popped, _) {
        if (!popped) setState(() => _tab = 0);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
            .copyWith(statusBarColor: Colors.transparent),
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          body: Stack(children: [
            for (final (i, p) in _pages.indexed)
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: _tab != i,
                  // The fade must stay outside TickerMode, or a page that is
                  // being left would stop fading and stay on top.
                  child: AnimatedOpacity(
                    opacity: _tab == i ? 1 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: TickerMode(enabled: _tab == i, child: RepaintBoundary(child: p)),
                  ),
                ),
              ),
            Positioned.fill(child: _ListeningSheet(a)),
            Align(
              alignment: Alignment.bottomCenter,
              child: _NavBar(tab: _tab, assistant: a, onTab: (i) => setState(() => _tab = i)),
            ),
          ]),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ bottom bar

class _NavBar extends StatelessWidget {
  final int tab;
  final Assistant assistant;
  final ValueChanged<int> onTab;
  const _NavBar({required this.tab, required this.assistant, required this.onTab});

  static const _items = [
    (Icons.home_rounded, 'Home'),
    (Icons.history_rounded, 'History'),
    (Icons.format_list_bulleted_rounded, 'Commands'),
    (Icons.tune_rounded, 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget item(int i) {
      final on = tab == i;
      final color = on ? scheme.onSurface : scheme.onSurfaceVariant;
      return Expanded(
        child: Pressable(
          onTap: () => onTab(i),
          scale: 0.9,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              padding: EdgeInsets.symmetric(horizontal: on ? 16 : 8, vertical: 4),
              decoration: BoxDecoration(
                  color: on ? TagColors.yellow : TagColors.yellow.withValues(alpha: 0),
                  borderRadius: BorderRadius.circular(16)),
              child: Icon(_items[i].$1, size: 23, color: on ? TagColors.ink : color),
            ),
            const SizedBox(height: 3),
            Text(_items[i].$2,
                maxLines: 1,
                textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15),
                style: TextStyle(
                    fontSize: 11.5, fontWeight: on ? FontWeight.w800 : FontWeight.w600, color: color)),
          ]),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 16, offset: const Offset(0, -3)),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 68,
          child: Row(children: [
            item(0),
            item(1),
            _MicButton(assistant),
            item(2),
            item(3),
          ]),
        ),
      ),
    );
  }
}

class _MicButton extends StatelessWidget {
  final Assistant a;
  const _MicButton(this.a);

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 84,
        child: OverflowBox(
          maxHeight: 100,
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Pressable(
              label: 'Talk to Tag',
              scale: 0.9,
              onTap: a.toggleListening,
              child: ListenableBuilder(
                listenable: a,
                builder: (context, _) => AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  width: 66,
                  height: 66,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: a.listening ? TagColors.danger : TagColors.brand,
                    border: Border.all(color: Theme.of(context).colorScheme.surface, width: 5),
                    boxShadow: [
                      BoxShadow(
                          color: TagColors.brand.withValues(alpha: 0.28),
                          blurRadius: 14,
                          offset: const Offset(0, 5)),
                    ],
                  ),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: Icon(a.listening ? Icons.stop_rounded : Icons.mic_rounded,
                        key: ValueKey(a.listening), color: Colors.white, size: 28),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Slides up while Tag listens inside the app: shows the words as they come.
class _ListeningSheet extends StatelessWidget {
  final Assistant a;
  const _ListeningSheet(this.a);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: a,
        builder: (context, _) {
          final on = a.listening;
          final hindi = a.lang == ListenLang.hindi;
          return IgnorePointer(
            ignoring: !on,
            child: Stack(children: [
              Positioned.fill(
                child: GestureDetector(
                  onTap: a.toggleListening,
                  child: AnimatedOpacity(
                    opacity: on ? 1 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: const ColoredBox(color: Color(0x73000000)),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: AnimatedSlide(
                  offset: Offset(0, on ? 0 : 1),
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  child: Container(
                    width: double.infinity,
                    padding: EdgeInsets.fromLTRB(28, 28, 28, 120 + MediaQuery.paddingOf(context).bottom),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                    ),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      VoiceWave(active: on, color: TagColors.brand, height: 54, level: a.micLevel),
                      const SizedBox(height: 18),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 160),
                        curve: Curves.easeOut,
                        child: Text(
                          a.partial.isEmpty ? (hindi ? 'बोलिए, सुन रहा हूँ' : 'Go ahead, I’m listening') : a.partial,
                          textAlign: TextAlign.center,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(hindi ? 'जैसे: “यूट्यूब पर भजन लगाओ”' : 'Try “play Punjabi song” or “open WhatsApp”',
                          textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
                    ]),
                  ),
                ),
              ),
            ]),
          );
        },
      );
}

// ------------------------------------------------------------------ home

class _HomeTab extends StatefulWidget {
  final Assistant assistant;
  final ValueChanged<String> onRun;
  const _HomeTab({required this.assistant, required this.onRun});

  @override
  State<_HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<_HomeTab> {
  String _cat = 'All';
  Assistant get a => widget.assistant;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final shown = _cat == 'All' ? _examples : _examples.where((e) => e.cat == _cat).toList();
    return Column(children: [
      Container(height: MediaQuery.paddingOf(context).top, color: _headerColor(context)),
      Expanded(child: _content(t, shown)),
    ]);
  }

  Widget _content(TextTheme t, List<Example> shown) {
    final text = MediaQuery.textScalerOf(context); // grow with the phone's font size
    return CustomScrollView(slivers: [
      SliverToBoxAdapter(child: _Header(a)),
      SliverPersistentHeader(
        pinned: true,
        delegate: _SearchHeader(a, widget.onRun),
      ),
      SliverToBoxAdapter(child: _AutoModeCard(a)),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 26, 16, 14),
          child: Text('What do you want to do?', style: t.headlineSmall),
        ),
      ),
      SliverToBoxAdapter(
        child: SizedBox(
          height: 76 + text.scale(24),
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            itemCount: _cats.length,
            itemBuilder: (_, i) {
              final (name, icon, colors) = _cats[i];
              return _CatCircle(
                name: name,
                icon: icon,
                tint: colors.$1,
                deep: colors.$2,
                selected: _cat == name,
                onTap: () => setState(() => _cat = name),
              );
            },
          ),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
        sliver: SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 240, mainAxisExtent: 92 + text.scale(72), crossAxisSpacing: 12, mainAxisSpacing: 12),
          itemCount: shown.length,
          itemBuilder: (_, i) => _CommandCard(key: ValueKey(shown[i].en), e: shown[i], a: a, onRun: widget.onRun),
        ),
      ),
      _JustDone(a),
      const SliverToBoxAdapter(child: SizedBox(height: 130)),
    ]);
  }
}

Color _headerColor(BuildContext c) =>
    Theme.of(c).brightness == Brightness.dark ? const Color(0xFF2A2410) : TagColors.yellow;

class _Header extends StatelessWidget {
  final Assistant a;
  const _Header(this.a);

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: _headerColor(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(children: [
            Expanded(child: ListenableBuilder(listenable: a, builder: (_, _) => _StatusLine(a.handsFree))),
            ListenableBuilder(listenable: a, builder: (_, _) => _LangToggle(a)),
          ]),
        ),
      );
}

class _StatusLine extends StatelessWidget {
  final bool on;
  const _StatusLine(this.on);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).colorScheme.onSurface;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(on ? 'Tag is listening' : 'Tag is resting',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, height: 1.15, color: text)),
      const SizedBox(height: 2),
      Text(on ? 'Say “hey …” in any app' : 'Turn on Auto mode to use it in any app',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: text.withValues(alpha: 0.72))),
    ]);
  }
}

/// The search box stays at the top while the page scrolls under it.
class _SearchHeader extends SliverPersistentHeaderDelegate {
  final Assistant a;
  final ValueChanged<String> onRun;
  _SearchHeader(this.a, this.onRun);

  static const _box = 74.0;
  @override
  double get minExtent => _box;
  @override
  double get maxExtent => _box;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => Container(
        height: _box,
        decoration: BoxDecoration(
          color: _headerColor(context),
          boxShadow: overlapsContent
              ? [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 10, offset: const Offset(0, 2))]
              : null,
        ),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
        child: _SearchBox(a, onRun),
      );

  @override
  bool shouldRebuild(_SearchHeader old) => false;
}

class _SearchBox extends StatefulWidget {
  final Assistant a;
  final ValueChanged<String> onRun;
  const _SearchBox(this.a, this.onRun);

  @override
  State<_SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<_SearchBox> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _go(String s) {
    _text.clear();
    widget.onRun(s);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Stack(alignment: Alignment.centerLeft, children: [
      TextField(
        controller: _text,
        focusNode: _focus,
        onSubmitted: _go,
        textInputAction: TextInputAction.go,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
          prefixIcon: Icon(Icons.search_rounded, size: 24, color: scheme.onSurface),
          suffixIcon: ListenableBuilder(
            listenable: _text,
            builder: (_, _) => _text.text.isEmpty
                ? const SizedBox.shrink()
                : IconButton(
                    tooltip: 'Run',
                    icon: const Icon(Icons.arrow_forward_rounded, color: TagColors.brand),
                    onPressed: () => _go(_text.text)),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(left: 48, right: 12),
        child: IgnorePointer(
          child: ListenableBuilder(
            listenable: Listenable.merge([_text, _focus, widget.a]),
            builder: (_, _) => _text.text.isNotEmpty
                ? const SizedBox.shrink()
                : RollingHint(
                    prefix: 'Type ',
                    hints: widget.a.lang == ListenLang.hindi
                        ? const ['यूट्यूब लगा दो', 'अरिजीत सिंह का गाना चलाओ', 'इंस्टाग्राम खोलो', 'टॉर्च जलाओ']
                        : const ['play YouTube', 'open Instagram', 'play Arijit Singh song', 'torch on'],
                    style: TextStyle(
                        fontFamily: 'Outfit',
                        fontSize: 15.5,
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurfaceVariant)),
          ),
        ),
      ),
    ]);
  }
}

/// The one switch that matters, with whatever is still missing to make it work.
class _AutoModeCard extends StatefulWidget {
  final Assistant a;
  const _AutoModeCard(this.a);

  @override
  State<_AutoModeCard> createState() => _AutoModeCardState();
}

class _AutoModeCardState extends State<_AutoModeCard> with WidgetsBindingObserver {
  bool _accessibility = true, _battery = true;
  Assistant get a => widget.a;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    a.addListener(_changed);
    _wasOn = a.handsFree;
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    a.removeListener(_changed);
    super.dispose();
  }

  late bool _wasOn;
  void _changed() {
    if (_wasOn == a.handsFree) return;
    setState(() => _wasOn = a.handsFree);
    _check();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final acc = await a.device.isAccessibilityEnabled();
    final bat = await a.device.isBatteryUnrestricted();
    if (mounted && (acc != _accessibility || bat != _battery)) {
      setState(() {
        _accessibility = acc;
        _battery = bat;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final on = a.handsFree;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: on ? const Color(0xFF0B5E22) : const Color(0xFF26292B),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            VoiceWave(active: on, color: TagColors.yellow, height: 34),
            const SizedBox(width: 14),
            const Expanded(
              child: Text('Auto mode',
                  style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
            ),
            Semantics(
              label: 'Auto mode',
              child: Switch(
                value: on,
                activeTrackColor: TagColors.yellow,
                activeThumbColor: TagColors.ink,
                inactiveTrackColor: Colors.white24,
                inactiveThumbColor: Colors.white,
                onChanged: (v) {
                  HapticFeedback.mediumImpact();
                  a.setHandsFree(v);
                },
              ),
            ),
          ]),
          const SizedBox(height: 10),
          Text(
            on
                ? 'Close Tag and use your phone. Say “hey YouTube laga do”, or “hey swipe up” while you watch reels.'
                : 'Control your phone by voice from any app, even with Tag closed. No beeps, works offline.',
            style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 14.5, height: 1.4, fontWeight: FontWeight.w500),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: Column(children: [
              if (!_accessibility)
                _Fix(Icons.touch_app_rounded, 'Let Tag open apps and swipe', 'Turn on',
                    a.device.openAccessibilitySettings),
              if (on && !_battery)
                _Fix(Icons.battery_charging_full_rounded, 'Keep Tag running in the background', 'Allow',
                    a.device.requestBatteryUnrestricted),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Fix extends StatelessWidget {
  final IconData icon;
  final String text, action;
  final VoidCallback onTap;
  const _Fix(this.icon, this.text, this.action, this.onTap);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Pressable(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              Icon(icon, size: 22, color: TagColors.ink),
              const SizedBox(width: 10),
              Expanded(
                child: Text(text,
                    style: const TextStyle(color: TagColors.ink, fontSize: 14, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(color: TagColors.yellow, borderRadius: BorderRadius.circular(10)),
                child: Text(action,
                    style: const TextStyle(color: TagColors.ink, fontSize: 13.5, fontWeight: FontWeight.w800)),
              ),
            ]),
          ),
        ),
      );
}

class _CatCircle extends StatelessWidget {
  final String name;
  final IconData icon;
  final Color tint, deep;
  final bool selected;
  final VoidCallback onTap;
  const _CatCircle(
      {required this.name,
      required this.icon,
      required this.tint,
      required this.deep,
      required this.selected,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 78,
      child: Pressable(
        onTap: onTap,
        scale: 0.92,
        child: Column(children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              color: selected ? deep : tint,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 28, color: selected ? Colors.white : deep),
          ),
          const SizedBox(height: 7),
          Text(name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? scheme.onSurface : scheme.onSurfaceVariant)),
        ]),
      ),
    );
  }
}

class _CommandCard extends StatelessWidget {
  final Example e;
  final Assistant a;
  final ValueChanged<String> onRun;
  const _CommandCard({super.key, required this.e, required this.a, required this.onRun});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Pressable(
      onTap: () => onRun(a.lang == ListenLang.hindi ? e.hi : e.en),
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(20),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            height: 68,
            width: double.infinity,
            color: e.tint,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(children: [
              Icon(e.icon, size: 38, color: e.deep),
              const Spacer(),
              Container(
                width: 34,
                height: 34,
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: Icon(Icons.play_arrow_rounded, color: e.deep, size: 22),
              ),
            ]),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 12, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e.en,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, height: 1.2)),
                const SizedBox(height: 3),
                Text(e.hi,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 13, height: 1.35, fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant)),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _JustDone extends StatelessWidget {
  final Assistant a;
  const _JustDone(this.a);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: a,
        builder: (context, _) {
          final recent = a.messages.reversed
              .where((m) => m.from == Speaker.tag && (m.chip != null || !m.ok))
              .take(3)
              .toList();
          if (recent.isEmpty) return const SliverToBoxAdapter(child: SizedBox.shrink());
          return SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 26, 16, 0),
            sliver: SliverList.list(children: [
              Text('Just now', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 12),
              for (final m in recent)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    tileColor: Theme.of(context).colorScheme.surface,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    leading: Icon(m.ok ? Icons.check_circle_rounded : Icons.error_rounded,
                        color: m.ok ? TagColors.brand : TagColors.danger),
                    title: Text(m.chip ?? 'Needs your attention',
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: m.text.isEmpty ? null : Text(m.text),
                  ),
                ),
            ]),
          );
        },
      );
}

class _LangToggle extends StatelessWidget {
  final Assistant a;
  const _LangToggle(this.a);

  @override
  Widget build(BuildContext context) {
    final hindi = a.lang == ListenLang.hindi;
    Widget seg(String label, bool sel, ListenLang l) => Pressable(
          scale: 0.92,
          onTap: () {
            a.lang = l;
            a.savePrefs();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            constraints: const BoxConstraints(minWidth: 44, minHeight: 36),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: sel ? TagColors.ink : TagColors.ink.withValues(alpha: 0),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(label,
                style: TextStyle(fontWeight: FontWeight.w800, color: sel ? Colors.white : TagColors.ink)),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        actions: [
          IconButton(tooltip: 'Clear', icon: const Icon(Icons.delete_sweep_outlined), onPressed: a.clear),
        ],
      ),
      body: ListenableBuilder(
        listenable: a,
        builder: (_, _) {
          final items = a.messages.reversed.toList();
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 130),
            itemCount: items.length,
            itemBuilder: (_, i) => _Bubble(items[i]),
          );
        },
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
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 130),
        children: [
          for (final (cat, _, _) in _cats.skip(1)) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
              child: Text(cat, style: Theme.of(context).textTheme.titleLarge),
            ),
            for (final e in _examples.where((x) => x.cat == cat))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                    tileColor: Theme.of(context).colorScheme.surface,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    leading: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(color: e.tint, borderRadius: BorderRadius.circular(12)),
                      child: Icon(e.icon, color: e.deep),
                    ),
                    title: Text(e.en, style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text(e.hi),
                    trailing: const Icon(Icons.play_arrow_rounded, color: TagColors.brand),
                    onTap: () => onRun(e.en),
                  ),
              ),
          ],
        ],
      ),
    );
  }
}
