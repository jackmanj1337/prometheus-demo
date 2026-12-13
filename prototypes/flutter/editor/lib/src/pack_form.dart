import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prometheus_battle/battle.dart';

import 'edits.dart';
import 'labels.dart';
import 'working_copy.dart';

/// Finds the widget showing each location, so a problem can lead to it.
final class FormAnchors {
  final Map<String, GlobalKey> _keys = {};

  GlobalKey at(String location) =>
      _keys.putIfAbsent(location, () => GlobalKey(debugLabel: location));

  /// Scrolls to [location], or to the nearest thing that contains it.
  void reveal(String location) {
    for (var at = location; at.isNotEmpty;) {
      final context = _keys[at]?.currentContext;
      if (context != null) {
        Scrollable.ensureVisible(context, alignment: 0.3);
        return;
      }
      at = at.substring(0, at.lastIndexOf('/'));
    }
  }
}

/// A form for whatever the format defines at [at].
///
/// The fields, their types and their choices come from the same definitions
/// that validation uses, and each problem appears at the field to fix.
class PackForm extends StatelessWidget {
  const PackForm({
    required this.copy,
    required this.at,
    required this.anchors,
    required this.sprites,
    required this.onPickTile,
    super.key,
  });

  final WorkingCopy copy;
  final String at;
  final FormAnchors anchors;

  /// Sprite names the current skin has images for.
  final List<String> sprites;

  /// Asks for a tile on the map, for the `tile` inside the given location.
  final ValueChanged<String> onPickTile;

  @override
  Widget build(BuildContext context) {
    final shape = shapeAt(copy.json, at);
    final value = readAt(copy.json, at);
    return KeyedSubtree(
      key: anchors.at(at),
      child: switch (shape) {
        Fields(:final fields) => _group([
          for (final key in fields.keys)
            if (key != 'type') _child(key),
        ]),
        ListOf() => _group([
          for (var i = 0; i < (value! as List).length; i++) _card(context, i),
        ]),
        Named() => _group([
          for (final key in jsonObject(value).keys) _card(context, key),
        ]),
        null => const SizedBox.shrink(),
        _ => _PropertyField(
          // A new place gets new text boxes instead of reusing old text.
          key: ValueKey(at),
          form: this,
          shape: shape,
          value: value,
        ),
      },
    );
  }

  PackForm _child(Object key) => PackForm(
    copy: copy,
    at: pointerTo(at, key),
    anchors: anchors,
    sprites: sprites,
    onPickTile: onPickTile,
  );

  Widget _group(List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ...children,
      ProblemText(copy: copy, at: at),
    ],
  );

  Widget _card(BuildContext context, Object key) {
    final child = _child(key);
    final isRule = at.startsWith('/objectives/');
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _title(child.at, key),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                if (isRule)
                  IconButton(
                    tooltip: 'Remove rule',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => copy.change(
                      'Remove rule',
                      removeItem(copy.json, at, key as int),
                    ),
                    icon: const Icon(Icons.delete_outline, size: 18),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            child,
          ],
        ),
      ),
    );
  }

  String _title(String at, Object key) {
    final item = jsonObject(readAt(copy.json, at));
    return switch (item) {
      {'type': final String type} => labelOf(type),
      {'weapon': final String weapon, 'against': final String against} =>
        '$weapon against $against',
      {'name': final String name} => '$name ($key)',
      {'id': final String id} when key is String => '$id  "$key"',
      {'id': final String id} => id,
      _ => '$key',
    };
  }
}

/// The problems at exactly [at], if any.
class ProblemText extends StatelessWidget {
  const ProblemText({required this.copy, required this.at, super.key});

  final WorkingCopy copy;
  final String at;

  @override
  Widget build(BuildContext context) {
    final message = problemMessageAt(copy, at);
    return message == null ? const SizedBox.shrink() : ErrorLine(message);
  }
}

class ErrorLine extends StatelessWidget {
  const ErrorLine(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colour = Theme.of(context).colorScheme.error;
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 8),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 18, color: colour),
          const SizedBox(width: 6),
          Expanded(
            child: Text(message, style: TextStyle(color: colour)),
          ),
        ],
      ),
    );
  }
}

String? problemMessageAt(WorkingCopy copy, String at) {
  final messages = [
    for (final problem in copy.problems)
      if (problem.at == at) problem.code.message,
  ];
  return messages.isEmpty ? null : messages.join('\n');
}

class _PropertyField extends StatefulWidget {
  const _PropertyField({
    required this.form,
    required this.shape,
    required this.value,
    super.key,
  });

  final PackForm form;
  final Shape shape;
  final Object? value;

  @override
  State<_PropertyField> createState() => _PropertyFieldState();
}

class _PropertyFieldState extends State<_PropertyField> {
  /// Why the last typed value was not accepted.
  String? _refusal;

  WorkingCopy get _copy => widget.form.copy;
  String get _at => widget.form.at;
  String get _field => pointerParts(_at).last;
  String get _label => labelOf(_field);

  String? get _error => _refusal ?? problemMessageAt(_copy, _at);

  @override
  void didUpdateWidget(_PropertyField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _refusal = null;
  }

  void _set(Object? value, {Object? gesture}) {
    final problem = _copy.change(
      'Change $_label',
      setProperty(_copy.json, _at, value),
      gesture: gesture,
    );
    setState(() => _refusal = problem?.code.message);
  }

  void _refuse(String? reason) => setState(() => _refusal = reason);

  InputDecoration _decoration({String? label, Widget? suffix}) =>
      InputDecoration(
        labelText: label ?? _label,
        // The two boxes of a pair share one message below them.
        errorText: widget.shape is NumberPair ? null : _error,
        errorMaxLines: 3,
        suffixIcon: suffix,
        isDense: true,
        border: const OutlineInputBorder(),
      );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 8),
    child: switch (widget.shape) {
      // The specification asks for these to stay as they are.
      PlainText() when const {'status', 'pack_version'}.contains(_field) =>
        InputDecorator(
          decoration: _decoration(label: '$_label (kept as it is)'),
          child: Text(widget.value! as String),
        ),
      PlainText() when _field == 'sprite' => _choices({
        ...widget.form.sprites,
        widget.value! as String,
      }),
      PlainText() => _textBox(
        text: widget.value! as String,
        onText: (text, gesture) => _set(text, gesture: gesture),
      ),
      Flag() => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: Text(_label),
        value: widget.value! as bool,
        onChanged: _set,
      ),
      WholeNumber(:final least, :final orNull) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (orNull)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Impassable'),
              value: widget.value == null,
              onChanged: (isNull) => _set(isNull ? null : 1),
            ),
          if (widget.value case final int number)
            _numberBox(number, least, _label, (n, g) => _set(n, gesture: g)),
        ],
      ),
      NumberPair() => _pair(widget.shape as NumberPair),
      Choice(:final options) => _choices({...options}),
      Reference(:final kind) => _choices({
        ...namesOf(_copy.json, kind),
        widget.value! as String,
      }),
      _ => const SizedBox.shrink(),
    },
  );

  Widget _textBox({
    required String text,
    required void Function(String text, Object gesture) onText,
    String? label,
    Widget? suffix,
    bool isNumber = false,
  }) => _CommittedTextField(
    text: text,
    decoration: _decoration(label: label, suffix: suffix),
    isNumber: isNumber,
    onText: onText,
    onLeave: () => _refuse(null),
  );

  Widget _numberBox(
    int number,
    int? least,
    String label,
    void Function(int number, Object gesture) onNumber, {
    Widget? suffix,
  }) => _textBox(
    text: '$number',
    label: label,
    suffix: suffix,
    isNumber: true,
    onText: (text, gesture) {
      final number = int.tryParse(text.trim());
      if (number == null) {
        _refuse('Enter a whole number.');
      } else if (least != null && number < least) {
        _refuse('The lowest value is $least.');
      } else {
        onNumber(number, gesture);
      }
    },
  );

  Widget _pair(NumberPair shape) {
    final [first as int, second as int] = widget.value! as List<Object?>;
    final isTile = _field == 'tile';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _numberBox(
                first,
                shape.least,
                '$_label: ${shape.first.toLowerCase()}',
                (n, g) => _set([n, second], gesture: g),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _numberBox(
                second,
                shape.least,
                '$_label: ${shape.second.toLowerCase()}',
                (n, g) => _set([first, n], gesture: g),
              ),
            ),
          ],
        ),
        if (_error case final error?) ErrorLine(error),
        if (isTile)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => widget.form.onPickTile(
                _at.substring(0, _at.lastIndexOf('/')),
              ),
              icon: const Icon(Icons.ads_click, size: 18),
              label: const Text('Pick on map'),
            ),
          ),
      ],
    );
  }

  Widget _choices(Set<String> options) => DropdownButtonFormField<String>(
    // The field keeps its own value, so a change from outside needs a new one.
    key: ValueKey(widget.value),
    initialValue: widget.value! as String,
    isExpanded: true,
    decoration: _decoration(),
    items: [
      for (final option in options)
        DropdownMenuItem(
          value: option,
          child: Text(
            widget.shape is Choice ? labelOf(option) : option,
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ],
    onChanged: _set,
  );
}

/// A text box that reports every change, so nothing typed is lost when the
/// author saves or plays without leaving it. One visit is one undo step.
class _CommittedTextField extends StatefulWidget {
  const _CommittedTextField({
    required this.text,
    required this.decoration,
    required this.isNumber,
    required this.onText,
    required this.onLeave,
  });

  final String text;
  final InputDecoration decoration;
  final bool isNumber;
  final void Function(String text, Object gesture) onText;
  final VoidCallback onLeave;

  @override
  State<_CommittedTextField> createState() => _CommittedTextFieldState();
}

class _CommittedTextFieldState extends State<_CommittedTextField> {
  late final _controller = TextEditingController(text: widget.text);
  final _focus = FocusNode();
  Object _visit = Object();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
  }

  @override
  void didUpdateWidget(_CommittedTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Undo and other fields can change the value, but `07` may stay `07`
    // while it is being typed.
    if (oldWidget.text != widget.text && !_means(widget.text)) {
      _controller.text = widget.text;
    }
  }

  bool _means(String text) => widget.isNumber
      ? int.tryParse(_controller.text.trim()) == int.parse(text)
      : _controller.text == text;

  void _focusChanged() {
    if (_focus.hasFocus) {
      _visit = Object();
    } else {
      // Anything that was refused goes back to the real value.
      _controller.text = widget.text;
      widget.onLeave();
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _controller,
    focusNode: _focus,
    decoration: widget.decoration,
    inputFormatters: [
      if (widget.isNumber) FilteringTextInputFormatter.allow(RegExp(r'[-\d]')),
    ],
    onChanged: (text) => widget.onText(text, _visit),
  );
}
