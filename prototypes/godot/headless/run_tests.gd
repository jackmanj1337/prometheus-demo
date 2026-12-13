## Runs every tests/test_*.gd. Use check.py.
extends SceneTree

const ErrorCounter := preload("res://headless/error_counter.gd")


func _initialize() -> void:
	quit(1)  # Stands if an error stops this function early.
	var errors := ErrorCounter.new()
	OS.add_logger(errors)
	var passed := 0
	var failed := 0
	for file: String in DirAccess.get_files_at("res://tests"):
		if not file.begins_with("test_") or not file.ends_with(".gd") or file == "test_case.gd":
			continue
		var script: GDScript = load("res://tests/" + file)
		for method: Dictionary in script.get_script_method_list():
			if not method.name.begins_with("test_"):
				continue
			var case: RefCounted = script.new()
			var errors_before := errors.count
			case.call(method.name)
			if errors.count > errors_before:
				case.failures.append("a script error stopped it")
			if case.failures:
				failed += 1
				print("FAIL %s %s\n     %s" % [file, method.name, "\n     ".join(case.failures)])
			else:
				passed += 1
	print("%d tests passed, %d failed." % [passed, failed])
	if passed > 0 and failed == 0 and errors.count == 0:
		quit(0)
