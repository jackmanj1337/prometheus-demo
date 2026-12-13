## Headless runner. Use run.py, which turns paths into the absolute ones needed here.
extends SceneTree

const ErrorCounter := preload("res://headless/error_counter.gd")
const JsonText := preload("res://io/json_text.gd")
const ScriptPlayer := preload("res://sim/script_player.gd")


func _initialize() -> void:
	quit(1)  # Stands if an error stops this function early.
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() != 3:
		printerr("Needs: <pack.json> <scripts.json> <output folder>")
		return
	var errors := ErrorCounter.new()
	OS.add_logger(errors)

	var pack: Variant = _read(arguments[0])
	var scripts: Variant = _read(arguments[1])
	if pack is not Dictionary or scripts is not Array:
		printerr("The pack must be an object and the scripts a list.")
		return
	if pack.get("format_version") is not int or pack.format_version != 1:
		printerr("unknown_version at /format_version")
		return
	DirAccess.make_dir_recursive_absolute(arguments[2])

	var written := 0
	for script: Variant in scripts:
		var problem := ScriptPlayer.problem_with(pack, script)
		var errors_before := errors.count
		if problem.is_empty():
			var output := ScriptPlayer.play(pack, script)
			if errors.count > errors_before:
				problem = "the simulation reported an error"
			else:
				problem = _write(arguments[2].path_join(script.id + ".json"), output)
		if problem:
			printerr("Script %s: %s" % [script.get("id") if script is Dictionary else script, problem])
		else:
			written += 1
	print("%d of %d scripts ran." % [written, scripts.size()])
	if written == scripts.size() and errors.count == 0:
		quit(0)


func _read(path: String) -> Variant:
	var reader := JsonText.read_file(path)
	if reader.error:
		printerr("%s: %s" % [path, reader.error])
	return reader.value


func _write(path: String, data: Dictionary) -> String:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "cannot write %s" % path
	file.store_string(JsonText.write(data))
	return ""
