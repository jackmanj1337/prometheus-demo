## The editor window. It turns clicks into edits on a WorkingCopy and shows the
## result. The edits themselves, undo and saving are in working_copy.gd.
##
## Start it with editor.py. An optional argument names the pack to open.
extends PanelContainer

const BoardView := preload("res://view/board_view.gd")
const Field := preload("res://editor/field.gd")
const Format := preload("res://pack/format.gd")
const Preview := preload("res://editor/preview.gd")
const ProblemNote := preload("res://editor/problem_note.gd")
const Skin := preload("res://view/skin.gd")
const WorkingCopy := preload("res://editor/working_copy.gd")

const HINTS := {
	"select": "Click a unit to edit it. Drag it to move it. Delete removes it.",
	"place": "Click a tile to place a new unit there.",
	"objective": "Click the tile that must be seized.",
	"paint": "Click or drag on the map to paint.",
}
const PROBLEM_COLOUR := Color("ff7a70")

var copy := WorkingCopy.new()

## The frozen shared files. They open as examples and are never written to.
var _kit := ProjectSettings.globalize_path("res://").path_join("../../milestone-0").simplify_path()
var _skin: Skin
var _skin_paths: Array[String] = []
var _skin_index := 0
var _tool := "select"
# The terrain symbol the brush paints.
var _symbol := ""
var _selected := -1
# The seize rule the objective tool moves: [alliance, index]. Empty for the first.
var _objective: Array = []
# The tile a held unit would drop on, or null.
var _drop: Variant = null
var _stroke := 0
# What each form was last built for. A form is rebuilt only when this changes.
var _built := {}
# What to do once unsaved changes are dealt with.
var _next := Callable()

@onready var _board: BoardView = %Board


func _ready() -> void:
	get_window().min_size = Vector2i(1024, 640)
	get_tree().auto_accept_quit = false
	_connect_controls()
	for file: String in DirAccess.get_files_at(_kit.path_join("art")):
		if file.begins_with("skin-") and file.ends_with(".json"):
			# The list is alphabetical, but the default belongs first.
			_skin_paths.insert(0 if file == "skin-default.json" else _skin_paths.size(), _kit.path_join("art").path_join(file))
	choose_skin(_skin_paths[0])
	copy.changed.connect(_refresh)
	open_pack(_kit.path_join("reference-battle.json"))
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() == 1:
		open_pack(arguments[0])


func _connect_controls() -> void:
	%Open.pressed.connect(_ask_to_open)
	%Save.pressed.connect(_save)
	%SaveAs.pressed.connect(_ask_where_to_save)
	%Undo.pressed.connect(copy.undo)
	%Redo.pressed.connect(copy.redo)
	%Play.pressed.connect(play)
	%SelectTool.pressed.connect(_use_tool.bind("select"))
	%PlaceTool.pressed.connect(_use_tool.bind("place"))
	%ObjectiveTool.pressed.connect(_use_objective_tool.bind([]))
	%UnitPicker.item_selected.connect(_select)
	%Problems.item_selected.connect(_go_to_problem)
	%SkinPicker.item_selected.connect(_on_skin_picked)
	%OpenDialog.file_selected.connect(open_pack)
	%SaveDialog.file_selected.connect(save_pack)
	%SaveDialog.canceled.connect(_forget_next)
	%SkinDialog.file_selected.connect(choose_skin)
	%Unsaved.add_button("Discard changes", true, "discard")
	%Unsaved.confirmed.connect(_save)
	%Unsaved.canceled.connect(_forget_next)
	%Unsaved.custom_action.connect(_discard)
	_board.pressed.connect(_on_pressed)
	_board.dragged.connect(_on_dragged)
	_board.released.connect(_on_released)
	%Preview.closed.connect(_stop_playing)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_finish_typing()
		_guard(get_tree().quit)


func _input(event: InputEvent) -> void:
	if event is not InputEventKey or not event.pressed or not %Workspace.visible:
		return
	var button: Button = null
	match event.get_keycode_with_modifiers():
		KEY_MASK_CTRL | KEY_O:
			button = %Open
		KEY_MASK_CTRL | KEY_S:
			button = %Save
		KEY_MASK_CTRL | KEY_MASK_SHIFT | KEY_S:
			button = %SaveAs
		KEY_MASK_CTRL | KEY_Z:
			button = %Undo
		KEY_MASK_CTRL | KEY_Y, KEY_MASK_CTRL | KEY_MASK_SHIFT | KEY_Z:
			button = %Redo
		KEY_F5:
			button = %Play
		KEY_DELETE:
			if get_viewport().gui_get_focus_owner() is not LineEdit:
				_remove_selected()
				get_viewport().set_input_as_handled()
	if button:
		# Text still being typed becomes an edit first, so it is saved or undone too.
		_finish_typing()
		if not button.disabled:
			button.pressed.emit()
		get_viewport().set_input_as_handled()


func _finish_typing() -> void:
	get_viewport().gui_release_focus()


# --- Files and skins ---

## Open a pack. A refused one leaves the current pack and its history alone.
func open_pack(path: String) -> void:
	_drop = null
	var problem := copy.open(path)
	if problem:
		_tell("Cannot open %s.\n\n%s\n\nThe pack you had open is unchanged." % [path.get_file(), problem])
		return
	_built.clear()
	_objective = []
	_use_tool("select")
	_select(0)
	var advice := " It is a shared example, so Save asks for a new place." if _is_frozen(path) else ""
	_note("Opened %s.%s" % [path.get_file(), advice])


func save_pack(path: String) -> void:
	if not path.get_extension():
		path += ".json"
	var problem := "The shared example files must not change. Choose another folder."
	if not _is_frozen(path):
		problem = copy.save(path)
	if problem:
		_forget_next()
		_tell(problem)
		return
	_note("Saved %s." % path)
	_continue()


func _save() -> void:
	if _is_frozen(copy.path):
		_ask_where_to_save()
	else:
		save_pack(copy.path)


func _ask_where_to_save() -> void:
	%SaveDialog.current_file = copy.path.get_file()
	%SaveDialog.popup_centered_ratio(0.7)


func _ask_to_open() -> void:
	_guard(%OpenDialog.popup_centered_ratio.bind(0.7))


func _is_frozen(path: String) -> bool:
	return path.simplify_path().to_lower().begins_with(_kit.to_lower() + "/")


# Offer to save before doing something that would lose changes.
func _guard(next: Callable) -> void:
	_next = next
	if copy.has_unsaved_changes():
		%Unsaved.popup_centered()
	else:
		_continue()


func _discard(_action: String) -> void:
	%Unsaved.hide()
	_continue()


func _continue() -> void:
	var next := _next
	_forget_next()
	if next.is_valid():
		next.call()


func _forget_next() -> void:
	_next = Callable()


func choose_skin(path: String) -> void:
	var skin := Skin.new()
	var problem := skin.open(path)
	if problem:
		_tell(problem)
	else:
		if path not in _skin_paths:
			_skin_paths.append(path)
		_skin_index = _skin_paths.find(path)
		_skin = skin
		_board.skin = skin
		_built.clear()
	%SkinPicker.clear()
	for known in _skin_paths:
		%SkinPicker.add_item(known.get_file().trim_suffix(".json").trim_prefix("skin-").capitalize())
	%SkinPicker.add_item("Other…")
	%SkinPicker.select(_skin_index)
	if copy.pack:
		_refresh()


func _on_skin_picked(index: int) -> void:
	if index < _skin_paths.size():
		choose_skin(_skin_paths[index])
	else:
		%SkinPicker.select(_skin_index)
		%SkinDialog.popup_centered_ratio(0.7)


# --- Playing ---

## Play a copy of the pack, unless a problem blocks it.
func play() -> void:
	_finish_typing()
	var blockers := copy.play_blockers()
	if blockers:
		_tell("Fix these first:\n\n" + "\n".join(blockers))
		return
	%Workspace.hide()
	%Preview.show()
	%Preview.start(copy.pack, _skin)


func _stop_playing() -> void:
	%Preview.hide()
	%Workspace.show()


# --- The map ---

func _use_tool(tool: String, symbol := "") -> void:
	_tool = tool
	_symbol = symbol
	%SelectTool.button_pressed = tool == "select"
	%PlaceTool.button_pressed = tool == "place"
	%ObjectiveTool.button_pressed = tool == "objective"
	for button: Button in %Terrain.get_children():
		button.button_pressed = tool == "paint" and button.get_meta("symbol") == symbol
	%Hint.text = HINTS[tool]


func _use_objective_tool(objective: Array) -> void:
	_objective = objective
	_use_tool("objective")


func _on_pressed(tile: Vector2i) -> void:
	match _tool:
		"select":
			var index := _unit_shown_at(tile)
			if index >= 0:
				_drop = tile
				%Tabs.current_tab = 0
				_select(index)
			elif tile in _board.objectives.map(_board.shown_at):
				%Tabs.current_tab = 1
		"paint":
			_stroke += 1
			_paint(tile)
		"place":
			if _board.contains(tile):
				_place_unit(tile)
		"objective":
			if _board.contains(tile):
				_place_objective(tile)


func _on_dragged(tile: Vector2i) -> void:
	if _tool == "paint":
		_paint(tile)
	elif _drop != null:
		_drop = tile
		_show_board()


func _on_released(tile: Vector2i) -> void:
	if _drop == null:
		return
	_drop = null
	if _board.contains(tile):
		_report(copy.move_unit(_selected, tile))
	_show_board()


func _paint(tile: Vector2i) -> void:
	if _board.contains(tile):
		_report(copy.paint(tile, _symbol, "stroke %d" % _stroke))


func _place_unit(tile: Vector2i) -> void:
	var problem := copy.add_unit(tile, %ModelPicker.selected)
	if problem:
		_tell(problem)
	else:
		%Tabs.current_tab = 0
		_select(copy.pack.units.size() - 1)


func _place_objective(tile: Vector2i) -> void:
	var chosen := _objective
	if chosen.is_empty():
		var alliances := Format.person_alliances(copy.pack)
		if alliances.is_empty():
			_tell("No faction is controlled by a person, so nobody can seize an objective.")
			return
		chosen = [alliances[0], 0]
	if _rules(chosen[0], "victory").is_empty():
		_report(copy.add_rule(chosen[0], "victory", {"type": "seize", "tile": [tile.x, tile.y]}))
	else:
		_report(copy.move_objective(chosen[0], chosen[1], tile))


# The unit drawn at a tile, taking the top one of a pile. -1 if there is none.
func _unit_shown_at(tile: Vector2i) -> int:
	for i: int in range(copy.pack.units.size() - 1, -1, -1):
		if _board.shown_at(_tile_of(copy.pack.units[i].tile)) == tile:
			return i
	return -1


static func _tile_of(pair: Array) -> Vector2i:
	return Vector2i(pair[0], pair[1])


func _select(index: int) -> void:
	_selected = index
	_refresh()


func _remove_selected() -> void:
	if _selected >= 0:
		_report(copy.remove_unit(_selected))


# --- Showing the pack ---

func _refresh() -> void:
	_selected = mini(_selected, copy.pack.units.size() - 1)
	if _objective and _objective[1] >= _rules(_objective[0], "victory").size():
		_objective = []
	var unsaved := copy.has_unsaved_changes()
	%FileName.text = copy.path.get_file() + ("  (unsaved changes)" if unsaved else "")
	get_window().title = "%s%s - Prometheus editor" % ["*" if unsaved else "", copy.pack.name]
	%Undo.disabled = copy.undo_label().is_empty()
	%Undo.tooltip_text = "Undo: %s (Ctrl+Z)" % copy.undo_label()
	%Redo.disabled = copy.redo_label().is_empty()
	%Redo.tooltip_text = "Redo: %s (Ctrl+Y)" % copy.redo_label()
	_show_board()
	_show_problems()
	_show_units()
	_build_forms()
	get_tree().call_group("shows_pack", "refresh")


func _show_board() -> void:
	var marked: Array[Vector2i] = []
	_board.terrain = copy.pack.terrain
	_board.grid = copy.pack.grid
	_board.units.clear()
	for i: int in copy.pack.units.size():
		var unit: Dictionary = copy.pack.units[i]
		var held: bool = i == _selected and _drop != null
		_board.units.append({"tile": _drop if held else _tile_of(unit.tile), "sprite": unit.sprite, "faction": unit.faction})
		if not held and copy.problems_at(Format.location(["units", i, "tile"])):
			marked.append(_tile_of(unit.tile))
	_board.objectives = Preview.objective_tiles(copy.pack)
	for alliance: String in copy.pack.objectives:
		var rules := _rules(alliance, "victory")
		for i: int in rules.size():
			if copy.problems_at(Format.location(["objectives", alliance, "victory", i, "tile"])):
				marked.append(_tile_of(rules[i].tile))
	_board.problems = marked
	_board.selected = _board.units[_selected].tile if _selected >= 0 else null
	_board.queue_redraw()


func _show_problems() -> void:
	%Problems.clear()
	var blockers := copy.play_blockers()
	for i: int in blockers.size():
		var item: int = %Problems.add_item("⚠ " + blockers[i])
		%Problems.set_item_metadata(item, copy.problems[i].at if i < copy.problems.size() else "")
		%Problems.set_item_custom_fg_color(item, PROBLEM_COLOUR)
	for message in _skin.messages(copy.pack):
		%Problems.set_item_metadata(%Problems.add_item(message + " A placeholder is shown."), "")
	%Problems.visible = %Problems.item_count > 0
	%Verdict.text = "Ready to play."
	if blockers:
		%Verdict.text = "Play is blocked by %d problem%s. Click one to go to it." % [blockers.size(), "" if blockers.size() == 1 else "s"]
	%Play.disabled = not blockers.is_empty()
	%Play.tooltip_text = "Fix the problems listed below first." if blockers else "F5"


func _show_units() -> void:
	var model: int = maxi(0, %ModelPicker.selected)
	%UnitPicker.clear()
	%ModelPicker.clear()
	for i: int in copy.pack.units.size():
		var unit: Dictionary = copy.pack.units[i]
		var troubled := copy.problems.any(func(problem: Dictionary) -> bool: return problem.at.begins_with("/units/%d/" % i))
		%UnitPicker.add_item("%s%s (%s)" % ["⚠ " if troubled else "", unit.name, unit.faction])
		%ModelPicker.add_item(unit.name)
	%UnitPicker.select(_selected)
	%ModelPicker.select(mini(model, copy.pack.units.size() - 1))


# Each form is rebuilt only when its shape changes. Otherwise its fields refresh
# themselves, so the author keeps their place.
func _build_forms() -> void:
	if _needs_building(%UnitForm, _selected):
		_build_unit_form()
	var rules := []
	for alliance in _shown_alliances():
		for list: String in ["victory", "defeat"]:
			rules.append([alliance, list, _rules(alliance, list).map(func(rule: Dictionary) -> String: return rule.type)])
	if _needs_building(%ObjectiveForm, rules):
		_build_objective_form()
	if _needs_building(%RulesForm, [copy.pack.weapons.keys(), copy.pack.terrain.keys()]):
		_build_rules_form()
	if _needs_building(%Terrain, copy.pack.terrain.values().map(func(type: Dictionary) -> String: return type.id)):
		_build_terrain_buttons()


func _needs_building(form: Control, shape: Variant) -> bool:
	if _built.has(form) and _built[form] == shape:
		return false
	_built[form] = shape
	for child in form.get_children():
		form.remove_child(child)
		child.queue_free()
	return true


func _build_unit_form() -> void:
	if _selected < 0:
		_add_label(%UnitForm, "There are no units yet. Use \"Place new unit\".")
		return
	_add_fields(%UnitForm, ["units", _selected], Format.UNIT.fields)
	_add_button(%UnitForm, "Remove this unit", _remove_selected)


func _build_objective_form() -> void:
	for alliance in _shown_alliances():
		_add_label(%ObjectiveForm, "Alliance \"%s\"" % alliance, 20)
		for list: String in ["victory", "defeat"]:
			_build_rule_list(%ObjectiveForm, alliance, list)
		%ObjectiveForm.add_child(HSeparator.new())


func _build_rule_list(form: Container, alliance: String, list: String) -> void:
	_add_label(form, "Wins when all of these are met" if list == "victory" else "Loses when any of these happens")
	form.add_child(ProblemNote.new(copy, Format.location(["objectives", alliance, list])))
	var rules := _rules(alliance, list)
	for i: int in rules.size():
		_build_rule(form, alliance, list, i)
	if list == "victory":
		_add_button(form, "Add seize rule", _add_rule.bind(alliance, list, {"type": "seize", "tile": [0, 0]}))
	else:
		var protected: String = copy.pack.units[0].id if copy.pack.units else ""
		_add_button(form, "Add protected unit", _add_rule.bind(alliance, list, {"type": "protect", "unit": protected}))
		_add_button(form, "Add turn limit", _add_rule.bind(alliance, list, {"type": "turn_limit", "turns": 8}))


func _build_rule(form: Container, alliance: String, list: String, index: int) -> void:
	var at := ["objectives", alliance, list, index]
	var type: String = _rules(alliance, list)[index].type
	var spec: Dictionary = Format.VICTORY_RULE if list == "victory" else Format.DEFEAT_RULE
	var panel := PanelContainer.new()
	var box := VBoxContainer.new()
	form.add_child(panel)
	panel.add_child(box)
	_add_label(box, {"seize": "Seize this tile", "protect": "This unit falls", "turn_limit": "Turns run out"}[type])
	box.add_child(ProblemNote.new(copy, Format.location(at)))
	_add_fields(box, at, spec.of[type])
	if type == "seize":
		_add_button(box, "Choose on map", _use_objective_tool.bind([alliance, index]))
	_add_button(box, "Remove rule", func() -> void: _report(copy.remove_rule(alliance, list, index)))


func _add_rule(alliance: String, list: String, rule: Dictionary) -> void:
	_report(copy.add_rule(alliance, list, rule))


func _build_rules_form() -> void:
	_add_label(%RulesForm, "Battle", 20)
	_add_fields(%RulesForm, [], {"name": Format.TEXT})
	for section: String in ["weapons", "terrain"]:
		for key: String in copy.pack[section]:
			%RulesForm.add_child(HSeparator.new())
			_add_label(%RulesForm, "%s \"%s\"" % [section.trim_suffix("s").capitalize(), key], 20)
			_add_fields(%RulesForm, [section, key], Format.PACK.fields[section].of.fields)


func _build_terrain_buttons() -> void:
	for symbol: String in copy.pack.terrain:
		# Only a single character can appear on the map.
		if symbol.length() != 1:
			continue
		var type: String = copy.pack.terrain[symbol].id
		var button := _add_button(%Terrain, type.capitalize(), _use_tool.bind("paint", symbol))
		button.set_meta("symbol", symbol)
		button.toggle_mode = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.icon = _skin.terrain(type)
		button.expand_icon = true
		button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		button.custom_minimum_size.y = 36
	_use_tool(_tool, _symbol)


# The person's alliances, then any others with objectives.
func _shown_alliances() -> Array:
	var shown := Format.person_alliances(copy.pack)
	for alliance: String in copy.pack.objectives:
		if alliance not in shown:
			shown.append(alliance)
	return shown


func _rules(alliance: String, list: String) -> Array:
	return copy.pack.objectives.get(alliance, {}).get(list, [])


# Plain numbers go two to a row to keep the form short.
func _add_fields(form: Container, at: Array, fields: Dictionary) -> void:
	var pairs: GridContainer = null
	for key: String in fields:
		var field := Field.new(copy, at + [key], fields[key])
		field.refused.connect(_tell)
		if fields[key].is == "number" and not fields[key].has("or_null"):
			if pairs == null:
				pairs = GridContainer.new()
				pairs.columns = 2
				form.add_child(pairs)
			pairs.add_child(field)
		else:
			pairs = null
			form.add_child(field)


func _add_label(form: Container, text: String, font_size := 16) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	form.add_child(label)


func _add_button(form: Container, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	form.add_child(button)
	return button


# --- Messages ---

# Open the form that holds a problem and put the cursor there.
func _go_to_problem(item: int) -> void:
	var at: String = %Problems.get_item_metadata(item)
	if at.begins_with("/units/"):
		%Tabs.current_tab = 0
		_select(at.get_slice("/", 2).to_int())
	elif at.begins_with("/objectives/"):
		%Tabs.current_tab = 1
	for node in get_tree().get_nodes_in_group("shows_pack"):
		if node is Field and node.at == at:
			node.focus_input()


func _report(problem: String) -> void:
	if problem:
		_tell(problem)


func _tell(text: String) -> void:
	_note(text.replace("\n\n", " "))
	%Message.dialog_text = text
	%Message.popup_centered()


func _note(text: String) -> void:
	%Status.text = text
