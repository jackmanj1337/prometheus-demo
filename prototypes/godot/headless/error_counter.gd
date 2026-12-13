## Counts engine and script errors. Godot carries on after a script error and
## would otherwise still exit with 0.
extends Logger

var count := 0


func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
		_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
	if error_type != ERROR_TYPE_WARNING:
		count += 1
