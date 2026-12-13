## Red text that appears beside the place to fix a problem. `at` is its location.
extends Label

const Validator := preload("res://pack/validator.gd")
const WorkingCopy := preload("res://editor/working_copy.gd")

var at: String
var _copy: WorkingCopy


func _init(copy: WorkingCopy, location: String) -> void:
	_copy = copy
	at = location
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_theme_color_override("font_color", Color("ff7a70"))
	add_to_group("shows_pack")


func _ready() -> void:
	refresh()


func refresh() -> void:
	var found := _copy.problems_at(at)
	visible = not found.is_empty()
	text = "\n".join(found.map(func(problem: Dictionary) -> String:
		return "⚠ " + Validator.MEANINGS[problem.code]))
