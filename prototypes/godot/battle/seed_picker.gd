## A box for the battle's seed, with number buttons so that a finger or a
## controller can fill it in without a keyboard.
extends VBoxContainer

const JsonText := preload("res://io/json_text.gd")

signal submitted

var text: String:
	get:
		return _box.text
	set(value):
		_box.text = value

var _box := LineEdit.new()


func _init() -> void:
	var row := HBoxContainer.new()
	add_child(row)
	var label := Label.new()
	label.text = "Seed"
	row.add_child(label)
	_box.size_flags_horizontal = SIZE_EXPAND_FILL
	_box.text_submitted.connect(func(_text: String) -> void: submitted.emit())
	row.add_child(_box)
	_add_button(row, "Random", func() -> void: text = str(randi_range(1, 999999)))
	var pad := GridContainer.new()
	pad.columns = 6
	add_child(pad)
	for key: String in ["1", "2", "3", "4", "5", "Erase", "6", "7", "8", "9", "0", "Clear"]:
		_add_button(pad, key, _press.bind(key))
	# Left to itself, Godot moves from the pad to the box above instead of along it.
	for i in range(1, pad.get_child_count()):
		var button: Button = pad.get_child(i)
		if i % pad.columns:
			button.focus_neighbor_left = button.get_path_to(pad.get_child(i - 1))
			pad.get_child(i - 1).focus_neighbor_right = pad.get_child(i - 1).get_path_to(button)


## The whole number in the box, or null. Read just as a script's seed would be.
func chosen() -> Variant:
	var typed: Variant = JsonText.read(text).value
	return typed if typed is int else null


func _press(key: String) -> void:
	match key:
		"Erase":
			text = text.left(-1)
		"Clear":
			text = ""
		_:
			text = key if text == "0" else text + key


func _add_button(parent: Node, title: String, action: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.size_flags_horizontal = SIZE_FILL if parent is HBoxContainer else SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)
