## Prints one pack's problems as JSON. Use check_pack.py.
extends SceneTree

const JsonText := preload("res://io/json_text.gd")
const Validator := preload("res://pack/validator.gd")


func _initialize() -> void:
	quit(2)  # Stands if an error stops this function early.
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() != 1:
		printerr("Needs: <pack.json>")
		return
	var reader := JsonText.read_file(arguments[0])
	var output := {"opens_for_editing": false, "problems": []}
	if reader.error:
		output.message = reader.error
	else:
		var report := Validator.check(reader.value)
		output = {"opens_for_editing": report.opens, "problems": report.problems}
	print(JsonText.write(output).strip_edges())
	quit(0 if output.opens_for_editing and output.problems.is_empty() else 1)
