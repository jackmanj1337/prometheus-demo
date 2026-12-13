## One editable value of the pack, built from its description in Format. Shows
## the problems found there. Each change is one undo step.
extends VBoxContainer

const Format := preload("res://pack/format.gd")
const ProblemNote := preload("res://editor/problem_note.gd")
const WorkingCopy := preload("res://editor/working_copy.gd")

const TITLES := {
	"id": "ID", "hp": "HP", "str": "Strength", "mag": "Magic", "def": "Defence", "res": "Resistance",
	"skl": "Skill", "spd": "Speed", "luk": "Luck", "mov": "Movement", "defense": "Defence", "crit": "Critical",
}

signal refused(message: String)

var path: Array
var at: String

var _copy: WorkingCopy
var _spec: Dictionary
var _inputs: Array[Control] = []
var _refreshing := false


func _init(copy: WorkingCopy, value_path: Array, spec: Dictionary) -> void:
	_copy = copy
	path = value_path
	at = Format.location(path)
	_spec = spec
	size_flags_horizontal = SIZE_EXPAND_FILL
	add_to_group("shows_pack")


func _ready() -> void:
	var row := HBoxContainer.new()
	add_child(row)
	var label := Label.new()
	label.text = TITLES.get(path[-1], str(path[-1]).capitalize())
	label.custom_minimum_size.x = 84
	row.add_child(label)
	match _spec.is:
		"text":
			_add_text(row)
		"number":
			if _spec.has("or_null"):
				_add_flag(row, _spec.or_null, func(on: bool) -> void: _submit(null if on else 1))
			_add_number(row, "", func(value: int) -> void: _submit(value))
		"pair":
			for i: int in 2:
				_add_number(row, _spec.names[i], func(value: int) -> void:
					var pair: Array = _copy.value_at(path).duplicate()
					pair[i] = value
					_submit(pair))
		"flag":
			_add_flag(row, "", _submit)
		"choice", "reference":
			_add_choice(row)
	add_child(ProblemNote.new(_copy, at))
	refresh()


## Show the pack's current value without submitting it again.
func refresh() -> void:
	var value: Variant = _copy.value_at(path)
	if _inputs.is_empty() or (value == null and not _spec.has("or_null")):
		return
	_refreshing = true
	match _spec.is:
		"text":
			if _inputs[0].text != value:
				_inputs[0].text = value
		"number":
			if _spec.has("or_null"):
				_inputs[0].button_pressed = value == null
				_inputs[1].visible = value != null
			if value != null:
				_show_number(_inputs[-1], value)
		"pair":
			for i: int in 2:
				_show_number(_inputs[i], value[i])
		"flag":
			_inputs[0].button_pressed = value
			# In words too, because an empty box is faint.
			_inputs[0].text = "Yes" if value else "No"
		"choice", "reference":
			_show_choice(_inputs[0], value)
	_refreshing = false


func focus_input() -> void:
	var input := _inputs[0]
	(input.get_line_edit() if input is SpinBox else input).grab_focus()


func _submit(value: Variant) -> void:
	if _refreshing or not is_inside_tree():
		return
	var is_unit_id: bool = path.size() == 3 and path[0] == "units" and path[2] == "id"
	var problem := _copy.rename_unit(path[1], value) if is_unit_id else _copy.set_value(path, value)
	if problem:
		refresh()
		refused.emit(problem)


func _add_text(row: Container) -> void:
	var input := LineEdit.new()
	input.size_flags_horizontal = SIZE_EXPAND_FILL
	input.text_submitted.connect(_submit)
	input.focus_exited.connect(func() -> void: _submit(input.text))
	_add_input(row, input)


func _add_number(row: Container, hint: String, submit: Callable) -> void:
	var input := SpinBox.new()
	input.size_flags_horizontal = SIZE_EXPAND_FILL
	input.rounded = true
	input.min_value = _spec.get("least", -999)
	input.max_value = 999
	input.allow_greater = true
	input.tooltip_text = hint
	input.value_changed.connect(func(value: float) -> void: submit.call(int(value)))
	_add_input(row, input)


func _add_flag(row: Container, title: String, submit: Callable) -> void:
	var input := CheckBox.new()
	input.text = title
	input.toggled.connect(submit)
	_add_input(row, input)


func _add_choice(row: Container) -> void:
	var input := OptionButton.new()
	input.size_flags_horizontal = SIZE_EXPAND_FILL
	input.clip_text = true
	input.item_selected.connect(func(index: int) -> void: _submit(input.get_item_metadata(index)))
	_add_input(row, input)


func _add_input(row: Container, input: Control) -> void:
	row.add_child(input)
	_inputs.append(input)


# A file may hold a number the editor would not offer. Show it as it is.
func _show_number(input: SpinBox, value: int) -> void:
	input.allow_lesser = value < input.min_value
	input.value = value


func _show_choice(input: OptionButton, value: String) -> void:
	input.clear()
	var options: Array = _spec.of if _spec.is == "choice" else Format.names(_copy.pack, _spec.to)
	for option: String in options:
		input.add_item(TITLES.get(option, option) if _spec.is == "choice" else option)
		input.set_item_metadata(-1, option)
	if value not in options:
		input.add_item("%s (missing)" % value)
		input.set_item_metadata(-1, value)
	input.select(options.find(value) if value in options else input.item_count - 1)
