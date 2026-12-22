import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Numeric keypad with dot indicators, used for PIN setup and fallback unlock.
class PinPad extends StatelessWidget {
  final String value;
  final int length;
  final ValueChanged<String> onChanged;
  final String? error;

  const PinPad({super.key, required this.value, required this.onChanged, this.length = 4, this.error});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget key(String label, {IconData? icon, VoidCallback? onTap}) => SizedBox(
          width: 76,
          height: 64,
          child: TextButton(
            style: TextButton.styleFrom(
                foregroundColor: scheme.onSurface,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
            onPressed: onTap ??
                () {
                  if (value.length < length) onChanged(value + label);
                },
            child: icon != null
                ? Icon(icon)
                : Text(label, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w400)),
          ),
        );

    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(length, (i) {
          final filled = i < value.length;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            margin: const EdgeInsets.symmetric(horizontal: 9),
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: filled ? (error != null ? TagColors.danger : TagColors.brand) : Colors.transparent,
              border: Border.all(color: error != null ? TagColors.danger : scheme.outline, width: 1.5),
            ),
          );
        }),
      ),
      SizedBox(
        height: 32,
        child: Center(
          child: Text(error ?? '',
              style: const TextStyle(color: TagColors.danger, fontSize: 13)),
        ),
      ),
      for (final row in const [
        ['1', '2', '3'],
        ['4', '5', '6'],
        ['7', '8', '9'],
      ])
        Row(mainAxisSize: MainAxisSize.min, children: [for (final d in row) key(d)]),
      Row(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(width: 76),
        key('0'),
        key('', icon: Icons.backspace_outlined, onTap: () {
          if (value.isNotEmpty) onChanged(value.substring(0, value.length - 1));
        }),
      ]),
    ]);
  }
}

class PinSetupScreen extends StatefulWidget {
  final ValueChanged<String> onDone;
  const PinSetupScreen({super.key, required this.onDone});

  @override
  State<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends State<PinSetupScreen> {
  String _pin = '', _first = '';
  String? _error;

  void _changed(String v) {
    setState(() {
      _pin = v;
      _error = null;
    });
    if (v.length < 4) return;
    if (_first.isEmpty) {
      if (RegExp(r'^(\d)\1{3}$').hasMatch(v) || v == '1234') {
        setState(() {
          _error = 'Too easy to guess — pick another';
          _pin = '';
        });
        return;
      }
      setState(() {
        _first = v;
        _pin = '';
      });
    } else if (v == _first) {
      widget.onDone(v);
    } else {
      setState(() {
        _error = 'PINs didn’t match';
        _first = '';
        _pin = '';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Backup PIN')),
      body: SafeArea(
        child: Center(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.verified_user_outlined, color: TagColors.brand, size: 36),
            const SizedBox(height: 16),
            Text(_first.isEmpty ? 'Voice trained. Now a backup PIN.' : 'Confirm your PIN',
                style: t.headlineSmall, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Text('Used if Tag can’t recognise your voice — say, in a noisy room.',
                  textAlign: TextAlign.center, style: t.bodyMedium),
            ),
            const SizedBox(height: 28),
            PinPad(value: _pin, onChanged: _changed, error: _error),
          ]),
        ),
      ),
    );
  }
}
