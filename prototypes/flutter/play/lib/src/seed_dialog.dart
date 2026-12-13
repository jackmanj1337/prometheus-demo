import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'compact_dialog.dart';

/// Asks for a seed. The digits can be typed, touched or chosen with a
/// controller. Returns null when cancelled.
Future<int?> showSeedDialog(
  BuildContext context, {
  required int seed,
  required String action,
}) => showDialog<int>(
  context: context,
  builder: (_) => _SeedDialog(seed: seed, action: action),
);

class _SeedDialog extends StatefulWidget {
  const _SeedDialog({required this.seed, required this.action});

  final int seed;
  final String action;

  @override
  State<_SeedDialog> createState() => _SeedDialogState();
}

class _SeedDialogState extends State<_SeedDialog> {
  /// A browser rounds larger numbers, which would change the dice.
  static const _largestSeed = 999999999999999;

  late final _text = TextEditingController(text: '${widget.seed}');
  String? _error;

  /// The first digit replaces the old seed, as typing over a selection would.
  bool _isFresh = true;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _show(String text) => setState(() {
    _text.text = text;
    _isFresh = false;
    _error = null;
  });

  void _finish() {
    final seed = int.tryParse(_text.text.trim());
    if (seed == null || seed.abs() > _largestSeed) {
      setState(() => _error = 'Enter a whole number of at most 15 digits');
    } else {
      Navigator.pop(context, seed);
    }
  }

  @override
  Widget build(BuildContext context) => CompactDialog(
    title: 'Seed',
    actions: [
      TextButton(
        style: touchable,
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        style: touchable,
        autofocus: true,
        onPressed: _finish,
        child: Text(widget.action),
      ),
    ],
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const ValueKey('seed'),
            controller: _text,
            onChanged: (_) => setState(() {
              _isFresh = false;
              _error = null;
            }),
            onSubmitted: (_) => _finish(),
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[-\d]')),
            ],
            decoration: InputDecoration(
              labelText: 'The same seed repeats the same dice',
              errorText: _error,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          for (final row in const ['12345←', '67890C'])
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                spacing: 6,
                children: [
                  for (final key in row.split('')) Expanded(child: _key(key)),
                ],
              ),
            ),
        ],
      ),
    ),
  );

  Widget _key(String key) => OutlinedButton(
    style: touchable.copyWith(
      minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 18)),
    ),
    onPressed: () {
      final text = _text.text;
      _show(switch (key) {
        'C' => '',
        '←' => text.isEmpty ? '' : text.substring(0, text.length - 1),
        _ => _isFresh ? key : '$text$key',
      });
    },
    child: switch (key) {
      // Roboto has no arrow, and a browser would fetch another font for it.
      '←' => const Icon(
        Icons.backspace_outlined,
        semanticLabel: 'Delete the last digit',
      ),
      'C' => const Text('C', semanticsLabel: 'Clear'),
      _ => Text(key),
    },
  );
}
