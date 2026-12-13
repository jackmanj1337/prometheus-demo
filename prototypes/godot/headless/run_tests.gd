## Runs every tests/test_*.gd. Use check.py. The TESTS variable limits it
## to files whose names contain one of its words. It is not an argument, because
## the apps under test would take that as a pack to open.
extends SceneTree

const ErrorCounter := preload("res://headless/error_counter.gd")


# A script error can stop a waiting test without ending it.
const LONGEST_TEST_SECONDS := 30.0

var _test := ""
var _waited := 0.0


func _initialize() -> void:
	root.size = Vector2i(1280, 800)
	# Without a display Godot rests this long between frames, and tests wait for many.
	OS.low_processor_usage_mode_sleep_usec = 1
	_run()


func _process(delta: float) -> bool:
	_waited += delta
	if _waited > LONGEST_TEST_SECONDS:
		print("FAIL %s did not finish." % _test)
		quit(1)
	return false


func _run() -> void:
	var errors := ErrorCounter.new()
	OS.add_logger(errors)
	var passed := 0
	var failed := 0
	for file: String in DirAccess.get_files_at("res://tests"):
		if not file.begins_with("test_") or not file.ends_with(".gd") or file == "test_case.gd":
			continue
		var wanted := Array(OS.get_environment("TESTS").split(" ", false))
		if wanted and not wanted.any(func(part: String) -> bool: return part in file):
			continue
		var script: GDScript = load("res://tests/" + file)
		for method: Dictionary in script.get_script_method_list():
			if not method.name.begins_with("test_"):
				continue
			var case: RefCounted = script.new()
			var errors_before := errors.count
			_test = "%s %s" % [file, method.name]
			_waited = 0
			await case.call(method.name)
			await case.tidy()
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
	else:
		quit(1)
