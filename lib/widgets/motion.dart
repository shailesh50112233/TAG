import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Shrinks slightly under the finger and gives a light tick, so every tap
/// feels answered at once.
class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final String? label;
  const Pressable({super.key, required this.child, required this.onTap, this.scale = 0.96, this.label});

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: widget.label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _set(true),
          onTapCancel: () => _set(false),
          onTapUp: (_) => _set(false),
          onTap: widget.onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  widget.onTap!();
                },
          child: AnimatedScale(
            scale: _down ? widget.scale : 1,
            duration: const Duration(milliseconds: 110),
            curve: Curves.easeOut,
            child: widget.child,
          ),
        ),
      );
}

/// Search hints that roll by one at a time.
class RollingHint extends StatefulWidget {
  final String prefix;
  final List<String> hints;
  final TextStyle style;
  const RollingHint({super.key, required this.prefix, required this.hints, required this.style});

  @override
  State<RollingHint> createState() => _RollingHintState();
}

class _RollingHintState extends State<RollingHint> {
  int _i = 0;
  late final Timer _timer = Timer.periodic(const Duration(milliseconds: 2600), (_) {
    if (mounted && TickerMode.valuesOf(context).enabled) setState(() => _i++);
  });

  @override
  void initState() {
    super.initState();
    _timer; // start
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hint = widget.hints[_i % widget.hints.length];
    return Row(children: [
      Text(widget.prefix, style: widget.style),
      Expanded(
        child: ClipRect(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 380),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            layoutBuilder: (now, before) =>
                Stack(alignment: Alignment.centerLeft, children: [...before, ?now]),
            transitionBuilder: (child, a) => SlideTransition(
              position: Tween(
                begin: Offset(0, child.key == ValueKey(hint) ? 1 : -1),
                end: Offset.zero,
              ).animate(a),
              child: FadeTransition(opacity: a, child: child),
            ),
            child: Text('“$hint”',
                key: ValueKey(hint), maxLines: 1, overflow: TextOverflow.ellipsis, style: widget.style),
          ),
        ),
      ),
    ]);
  }
}

/// Five bars that move like a voice. Still when [active] is false.
class VoiceWave extends StatefulWidget {
  final bool active;
  final Color color;
  final double height;
  final ValueListenable<double>? level;
  const VoiceWave({super.key, required this.active, required this.color, this.height = 26, this.level});

  @override
  State<VoiceWave> createState() => _VoiceWaveState();
}

class _VoiceWaveState extends State<VoiceWave> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void initState() {
    super.initState();
    if (widget.active) _c.repeat();
  }

  @override
  void didUpdateWidget(VoiceWave old) {
    super.didUpdateWidget(old);
    if (widget.active && !_c.isAnimating) _c.repeat();
    if (!widget.active && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          size: Size(widget.height * 1.15, widget.height),
          painter: _WavePainter(_c, widget.active, widget.color, widget.level),
        ),
      );
}

class _WavePainter extends CustomPainter {
  final Animation<double> t;
  final bool active;
  final Color color;
  final ValueListenable<double>? level;
  _WavePainter(this.t, this.active, this.color, this.level) : super(repaint: Listenable.merge([t, level]));

  static const _rest = [0.28, 0.55, 0.9, 0.55, 0.28];

  @override
  void paint(Canvas canvas, Size size) {
    final gap = size.width / 5;
    final p = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..strokeWidth = gap * 0.52;
    for (var i = 0; i < 5; i++) {
      var h = _rest[i];
      if (active) {
        final sway = 0.5 + 0.5 * math.sin(t.value * 2 * math.pi + i * 1.15);
        h = 0.22 + (0.38 + 0.4 * (level?.value ?? 0.35)) * sway * (0.55 + _rest[i]);
      }
      final x = gap * (i + 0.5), half = (size.height - p.strokeWidth) * h.clamp(0.05, 1.0) / 2;
      canvas.drawLine(Offset(x, size.height / 2 - half), Offset(x, size.height / 2 + half), p);
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.active != active || old.color != color;
}
