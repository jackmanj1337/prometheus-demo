import 'package:flutter/foundation.dart';
import 'package:prometheus_battle/battle.dart';

/// The editable version of a pack, with its undo history.
///
/// It always opens, but may have problems that block play. An edit that would
/// stop it from opening is refused.
final class WorkingCopy extends ChangeNotifier {
  /// Throws a [FormatException] when [json] cannot open.
  factory WorkingCopy(Json json) {
    final check = checkPack(json);
    if (!check.opens) throw FormatException('${check.problems.single}');
    return WorkingCopy._(json, check);
  }

  WorkingCopy._(this._json, this._check) : _savedText = encodePack(_json);

  Json _json;
  PackCheck _check;
  String _savedText;
  final List<({String label, Json json})> _undo = [];
  final List<({String label, Json json})> _redo = [];
  Object? _gesture;

  /// The pack's content. Never change it in place. Use [change].
  Json get json => _json;
  Pack get pack => _check.pack!;
  List<PackProblem> get problems => _check.problems;

  /// Why play is blocked for a reason validation has no code for, or null.
  String? get refusal => Battle.refusalFor(pack);
  bool get isPlayable => _check.isPlayable && refusal == null;

  /// What [undo] and [redo] would act on, or null when there is nothing.
  String? get undoLabel => _undo.lastOrNull?.label;
  String? get redoLabel => _redo.lastOrNull?.label;

  /// The text to save.
  String get text => encodePack(_json);
  bool get isSaved => text == _savedText;

  void markSaved() {
    _savedText = text;
    _gesture = null;
    notifyListeners();
  }

  /// Replaces the content as one undo step, or returns why it was refused.
  ///
  /// Changes that share a [gesture], such as one brush stroke or one visit to
  /// a text box, become a single step.
  PackProblem? change(String label, Json next, {Object? gesture}) {
    final check = checkPack(next);
    if (!check.opens) return check.problems.single;
    final nextText = encodePack(next);
    if (nextText == text) return null;

    final continues = gesture != null && gesture == _gesture;
    if (!continues) _undo.add((label: label, json: _json));
    _gesture = gesture;
    _redo.clear();
    // Dragging something back to where it started leaves nothing to undo.
    if (continues && encodePack(_undo.last.json) == nextText) {
      _undo.removeLast();
      _gesture = null;
    }
    _show(next, check);
    return null;
  }

  void undo() => _step(_undo, _redo);
  void redo() => _step(_redo, _undo);

  void _step(
    List<({String label, Json json})> from,
    List<({String label, Json json})> to,
  ) {
    if (from.isEmpty) return;
    final step = from.removeLast();
    to.add((label: step.label, json: _json));
    _gesture = null;
    _show(step.json, checkPack(step.json));
  }

  void _show(Json json, PackCheck check) {
    _json = json;
    _check = check;
    notifyListeners();
  }
}
