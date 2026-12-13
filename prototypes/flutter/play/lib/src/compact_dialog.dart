import 'package:material_ui/material_ui.dart';

/// A dialog that also fits a phone held sideways.
class CompactDialog extends StatelessWidget {
  const CompactDialog({
    required this.title,
    required this.child,
    this.actions = const [],
    this.width = 480,
    super.key,
  });

  final String title;

  /// Given whatever height is left. It should scroll if it can grow.
  final Widget child;
  final List<Widget> actions;
  final double width;

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.all(12),
    constraints: BoxConstraints(maxWidth: width),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 10),
          Flexible(child: child),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: actions,
            ),
          ],
        ],
      ),
    ),
  );
}

/// Large enough to touch, whatever the theme's density.
final ButtonStyle touchable = ButtonStyle(
  minimumSize: const WidgetStatePropertyAll(Size(64, 46)),
  visualDensity: VisualDensity.standard,
);

/// Shows [lines], newest last, and scrolls them with a controller too.
Future<void> showLines(
  BuildContext context, {
  required String title,
  required List<String> lines,
}) async {
  final scroll = ScrollController();
  await showDialog<void>(
    context: context,
    builder: (context) => Actions(
      actions: {
        DirectionalFocusIntent: CallbackAction<DirectionalFocusIntent>(
          onInvoke: (intent) {
            // The list is reversed, so up means further along.
            final step = switch (intent.direction) {
              TraversalDirection.up => 72.0,
              TraversalDirection.down => -72.0,
              _ => 0.0,
            };
            final position = scroll.position;
            return scroll.jumpTo(
              (position.pixels + step).clamp(0, position.maxScrollExtent),
            );
          },
        ),
      },
      child: CompactDialog(
        title: title,
        actions: [
          FilledButton(
            style: touchable,
            autofocus: true,
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
        child: EventLines(lines, controller: scroll),
      ),
    ),
  );
  scroll.dispose();
}

/// A list that stays at its newest line.
class EventLines extends StatelessWidget {
  const EventLines(this.lines, {this.controller, super.key});

  final List<String> lines;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) => ListView.builder(
    controller: controller,
    reverse: true,
    itemCount: lines.length,
    itemBuilder: (_, index) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Text(
        lines[lines.length - 1 - index],
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    ),
  );
}
