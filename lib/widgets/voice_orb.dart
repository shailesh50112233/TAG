import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// The breathing clay orb: idle it drifts gently, listening it pulses with
/// the microphone level.
class VoiceOrb extends StatefulWidget {
  final bool active;
  final double level;
  final double size;
  final VoidCallback? onTap;
  final IconData icon;

  const VoiceOrb({
    super.key,
    required this.active,
    this.level = 0,
    this.size = 120,
    this.onTap,
    this.icon = Icons.mic_rounded,
  });

  @override
  State<VoiceOrb> createState() => _VoiceOrbState();
}

class _VoiceOrbState extends State<VoiceOrb> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.active ? 'Stop listening' : 'Start listening',
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => CustomPaint(
            size: Size.square(widget.size * 1.6),
            painter: _OrbPainter(_c.value, widget.active, widget.level),
            child: SizedBox.square(
              dimension: widget.size * 1.6,
              child: Center(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Icon(widget.active ? Icons.graphic_eq_rounded : widget.icon,
                      key: ValueKey(widget.active), color: Colors.white, size: widget.size * 0.32),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OrbPainter extends CustomPainter {
  final double t;
  final bool active;
  final double level;
  _OrbPainter(this.t, this.active, this.level);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final base = size.width / 1.6 / 2;
    final phase = t * 2 * math.pi;

    // Ripples while listening.
    if (active) {
      for (var i = 0; i < 3; i++) {
        final p = (t * 1.5 + i / 3) % 1.0;
        final r = base * (1 + p * (0.45 + level * 0.25));
        canvas.drawCircle(
            c,
            r,
            Paint()
              ..color = TagColors.clay.withValues(alpha: (1 - p) * 0.28)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2);
      }
    }

    // Soft halo.
    canvas.drawCircle(
        c,
        base * (1.12 + (active ? level * 0.12 : 0.03 * math.sin(phase))),
        Paint()
          ..color = TagColors.clay.withValues(alpha: 0.16)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18));

    // Organic blob body.
    final path = Path();
    const pts = 64;
    for (var i = 0; i <= pts; i++) {
      final a = i / pts * 2 * math.pi;
      final wobble = (active ? 0.05 + level * 0.06 : 0.025) *
          (math.sin(a * 3 + phase) + 0.6 * math.sin(a * 5 - phase * 2));
      final r = base * (1 + wobble);
      final o = c + Offset(math.cos(a) * r, math.sin(a) * r);
      i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    path.close();
    canvas.drawPath(
        path,
        Paint()
          ..shader = RadialGradient(
            center: Alignment(-0.35 + 0.1 * math.sin(phase), -0.4),
            radius: 1.1,
            colors: const [Color(0xFFEFA582), TagColors.clay, TagColors.clayDeep],
            stops: const [0, 0.55, 1],
          ).createShader(Rect.fromCircle(center: c, radius: base)));
  }

  @override
  bool shouldRepaint(_OrbPainter old) => true;
}

/// Tag's wordmark: a serif "tag" beside a small clay dot.
class TagMark extends StatelessWidget {
  final double size;
  const TagMark({super.key, this.size = 28});

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: size * 0.42,
        height: size * 0.42,
        decoration: const BoxDecoration(color: TagColors.clay, shape: BoxShape.circle),
      ),
      SizedBox(width: size * 0.25),
      Text('tag',
          style: TextStyle(
              fontFamily: 'serif',
              fontSize: size,
              fontWeight: FontWeight.w500,
              letterSpacing: -0.5,
              color: Theme.of(context).colorScheme.onSurface)),
    ]);
  }
}
