import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'pad.dart';

/// Opens the battle menu.
class OpenMenuIntent extends Intent {
  const OpenMenuIntent();
}

/// Points at the next or previous unit that can act.
class NextUnitIntent extends Intent {
  const NextUnitIntent({this.backwards = false});
  final bool backwards;
}

/// Makes a controller work in everything below it.
///
/// Presses become the same intents as the arrow, Enter and Escape keys and go
/// to whatever has the focus. Every screen that works from the keyboard
/// therefore works from a controller, dialogs included.
class ControlScope extends StatefulWidget {
  const ControlScope({required this.pads, required this.child, super.key});

  final PadSource pads;
  final Widget child;

  static const _interval = Duration(milliseconds: 16);

  static const _intents = <PadButton, Intent>{
    PadButton.up: DirectionalFocusIntent(
      TraversalDirection.up,
      ignoreTextFields: false,
    ),
    PadButton.down: DirectionalFocusIntent(
      TraversalDirection.down,
      ignoreTextFields: false,
    ),
    PadButton.left: DirectionalFocusIntent(
      TraversalDirection.left,
      ignoreTextFields: false,
    ),
    PadButton.right: DirectionalFocusIntent(
      TraversalDirection.right,
      ignoreTextFields: false,
    ),
    PadButton.accept: ActivateIntent(),
    PadButton.cancel: DismissIntent(),
    PadButton.menu: OpenMenuIntent(),
    PadButton.previous: NextUnitIntent(backwards: true),
    PadButton.next: NextUnitIntent(),
  };

  @override
  State<ControlScope> createState() => _ControlScopeState();
}

class _ControlScopeState extends State<ControlScope> {
  final _presses = PadPresses();
  late final Timer _timer = Timer.periodic(
    ControlScope._interval,
    (_) => _read(),
  );
  bool _wasActive = true;

  @override
  void initState() {
    super.initState();
    _timer;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic;
    _timer.cancel();
    widget.pads.dispose();
    super.dispose();
  }

  void _onPointer(PointerEvent event) =>
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic;

  void _read() {
    final pressed = _presses.update(widget.pads.read());
    // Controllers are read even while another window is in front.
    final state = WidgetsBinding.instance.lifecycleState;
    final isActive = state == null || state == AppLifecycleState.resumed;
    final wasActive = _wasActive;
    _wasActive = isActive;
    if (!isActive || !wasActive) return;
    pressed.forEach(_send);
  }

  void _send(PadButton button) {
    final focus = FocusManager.instance;
    // Otherwise the focus stays invisible after a touch.
    focus.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    final context = (focus.primaryFocus ?? focus.rootScope).context;
    if (context == null) return;
    if (button == PadButton.accept) {
      final editing = context.findAncestorStateOfType<EditableTextState>();
      if (editing != null) return editing.performAction(TextInputAction.done);
    }
    Actions.maybeInvoke(context, ControlScope._intents[button]!);
  }

  @override
  Widget build(BuildContext context) => Shortcuts(
    shortcuts: const {
      SingleActivator(LogicalKeyboardKey.keyM): OpenMenuIntent(),
      SingleActivator(LogicalKeyboardKey.keyE): NextUnitIntent(),
      SingleActivator(LogicalKeyboardKey.keyQ): NextUnitIntent(backwards: true),
    },
    child: widget.child,
  );
}
