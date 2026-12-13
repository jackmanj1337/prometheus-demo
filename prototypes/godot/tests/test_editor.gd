## Drives the real editor window with mouse and keyboard events.
extends "res://tests/test_case.gd"

const Editor := preload("res://editor/editor.gd")
const Field := preload("res://editor/field.gd")
const Format := preload("res://pack/format.gd")
const ScriptPlayer := preload("res://sim/script_player.gd")
const Validator := preload("res://pack/validator.gd")

var editor: Editor
var tree: SceneTree = Engine.get_main_loop()
# Deletes itself and its contents when the test ends.
var _temporary := DirAccess.create_temp("prometheus")
var folder := _temporary.get_current_dir()


func start() -> void:
	editor = (load("res://editor/editor.tscn") as PackedScene).instantiate()
	tree.root.add_child(editor)
	await settle()


func tidy() -> void:
	if editor:
		editor.free()


## Wait for containers to lay themselves out.
func settle() -> void:
	await tree.process_frame
	await tree.process_frame


func node(name: String) -> Node:
	return editor.get_node("%" + name)


func mouse(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = point
	event.global_position = point
	tree.root.push_input(event, true)


func move_mouse(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.position = point
	event.global_position = point
	tree.root.push_input(event, true)


func click(control: Control) -> void:
	check(control.is_visible_in_tree(), true, "%s can be seen" % control.name)
	var point := control.get_global_rect().get_center()
	mouse(point, true)
	mouse(point, false)
	await settle()


## Press on the first tile, pass over the others and let go on the last.
func drag(board: Control, tiles: Array[Vector2i]) -> void:
	var points := tiles.map(func(tile: Vector2i) -> Vector2: return board.global_position + board.rect_of(tile).get_center())
	mouse(points[0], true)
	for point: Vector2 in points.slice(1):
		move_mouse(point)
	mouse(points[-1], false)
	await settle()


func press(keycode: Key, ctrl := false) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.ctrl_pressed = ctrl
		event.pressed = down
		tree.root.push_input(event, true)
	await settle()


func field(at: String) -> Field:
	for item in tree.get_nodes_in_group("shows_pack"):
		if item is Field and item.at == at:
			return item
	failures.append("no field for " + at)
	return null


## Type over what a field holds, without pressing Enter.
func type_into(at: String, text: String) -> void:
	field(at).focus_input()
	var line: LineEdit = tree.root.gui_get_focus_owner()
	line.text = text


func button_called(parent: Node, text: String) -> Button:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == text:
			return button
	failures.append("no button called " + text)
	return null


## The last change made one step, which Ctrl+Z and Ctrl+Y reverse and repeat.
func check_undo_and_redo(before: Dictionary, label: String) -> void:
	var after := editor.copy.pack
	check(after != before, true, label + " changed the pack")
	await press(KEY_Z, true)
	check(editor.copy.pack, before, label + " undone")
	await press(KEY_Y, true)
	check(editor.copy.pack, after, label + " redone")


# --- E1 ---

func test_paint_by_dragging() -> void:
	await start()
	var before := editor.copy.pack
	await click(button_called(node("Terrain"), "Wall"))
	await drag(node("Board"), [Vector2i(3, 0), Vector2i(4, 0), Vector2i(5, 0)])
	check(editor.copy.pack.grid[0], "...###..", "painted")
	await check_undo_and_redo(before, "stroke")


func test_place_and_remove_a_unit() -> void:
	await start()
	var before := editor.copy.pack
	await click(node("PlaceTool"))
	await drag(node("Board"), [Vector2i(3, 6)])
	check(editor.copy.pack.units.size(), 7, "units")
	check(editor.copy.pack.units[6].tile, [3, 6], "tile")
	check(field("/units/6/id").at, "/units/6/id", "its form is open")
	await check_undo_and_redo(before, "placing")
	await click(node("SelectTool"))
	await drag(node("Board"), [Vector2i(3, 6)])
	await press(KEY_DELETE)
	check(editor.copy.pack, before, "deleted")


func test_move_a_unit_by_dragging() -> void:
	await start()
	var before := editor.copy.pack
	await drag(node("Board"), [Vector2i(4, 4), Vector2i(5, 4), Vector2i(5, 5)])
	check(editor.copy.pack.units[3].tile, [5, 5], "moved")
	await check_undo_and_redo(before, "move")
	before = editor.copy.pack
	await drag(node("Board"), [Vector2i(5, 5), Vector2i(8, 5)])
	check(editor.copy.pack, before, "dropping off the map does nothing")


func test_edit_properties() -> void:
	await start()
	await drag(node("Board"), [Vector2i(1, 6)])
	var before := editor.copy.pack
	type_into("/units/1/name", "Edge")
	await press(KEY_ENTER)
	check(editor.copy.pack.units[1].name, "Edge", "text")
	await check_undo_and_redo(before, "text")

	before = editor.copy.pack
	type_into("/units/1/hp", "31")
	await press(KEY_ENTER)
	check(editor.copy.pack.units[1].hp, 31, "whole number")
	await check_undo_and_redo(before, "number")

	before = editor.copy.pack
	await click(field("/units/1/can_seize").find_children("*", "CheckBox", true, false)[0])
	check(editor.copy.pack.units[1].can_seize, true, "flag")
	await check_undo_and_redo(before, "flag")


func test_text_belongs_to_the_unit_it_was_typed_for() -> void:
	await start()
	type_into("/units/0/name", "Chief")
	await drag(node("Board"), [Vector2i(1, 6)])
	check([editor.copy.pack.units[0].name, editor.copy.pack.units[1].name], ["Chief", "Blade"], "names")


func test_a_refused_property_goes_back() -> void:
	await start()
	type_into("/units/0/id", "blade")
	await press(KEY_ENTER)
	check(editor.copy.pack, reference_pack(), "pack")
	check(field("/units/0/id").find_children("*", "LineEdit", true, false)[0].text, "captain", "shown")
	check(node("Message").visible, true, "message")


func test_move_the_objective() -> void:
	await start()
	var before := editor.copy.pack
	await click(node("ObjectiveTool"))
	await drag(node("Board"), [Vector2i(7, 7)])
	check(editor.copy.pack.objectives.allies.victory, [{"type": "seize", "tile": [7, 7]}], "moved")
	await check_undo_and_redo(before, "objective")


# --- E2, A7 and L1 ---

## Play a script's actions by clicking, as an author would.
func play_by_hand(script: Dictionary) -> void:
	var preview := node("Preview")
	for action: Dictionary in script.actions:
		if action.do == "end_phase":
			await click(preview.get_node("%EndTurn"))
			continue
		var battle: Battle = preview.recorder.battle
		var unit := battle.unit_by_id(action.unit)
		await drag(preview.get_node("%Board"), [unit.tile])
		await drag(preview.get_node("%Board"), [Vector2i(action.to[0], action.to[1])])
		var title: String = action.do.capitalize()
		if action.do == "attack":
			title = "Attack " + battle.unit_by_id(action.target).data.name
		await click(button_called(preview.get_node("%Actions"), title))


func test_preview_logs_match_the_runner_in_every_skin() -> void:
	await start()
	var script: Dictionary = read_kit("action-scripts.json").filter(func(s: Dictionary) -> bool: return s.id == "FULL_win_from_start")[0]
	var expected: Dictionary = read_kit("expected/FULL_win_from_start.json")
	for skin in 3:
		node("SkinPicker").item_selected.emit(skin)
		node("Preview").get_node("%Seed").text = str(script.seed)
		await click(node("Play"))
		await play_by_hand(script)
		var file := folder.path_join("log.json")
		node("Preview").save_log(file)
		check(JsonText.read_file(file).value, expected, "log with skin %d" % skin)
		await click(node("Preview").get_node("%Back"))


func test_playing_never_changes_the_pack() -> void:
	await start()
	await drag(node("Board"), [Vector2i(4, 4), Vector2i(3, 5)])
	editor.save_pack(folder.path_join("before.json"))
	await press(KEY_F5)
	var preview := node("Preview")
	await drag(preview.get_node("%Board"), [Vector2i(0, 6)])
	await drag(preview.get_node("%Board"), [Vector2i(2, 5)])
	await click(button_called(preview.get_node("%Actions"), "Attack Lancer"))
	for i in 3:
		if preview.recorder.battle.result == null:
			await click(preview.get_node("%EndTurn"))
	check(preview.recorder.battle.events.size() > 10, true, "fought")
	await click(preview.get_node("%Reset"))
	check(preview.recorder.battle.events.size(), 2, "reset to the start")
	check(preview.recorder.battle.unit_by_id("lancer").hp, 18, "health restored")
	await click(preview.get_node("%Back"))
	check(editor.copy.has_unsaved_changes(), false, "nothing to save")
	editor.save_pack(folder.path_join("after.json"))
	check(FileAccess.get_file_as_string(folder.path_join("after.json")), FileAccess.get_file_as_string(folder.path_join("before.json")), "saved packs")


func test_cancel_and_bad_seed() -> void:
	await start()
	await press(KEY_F5)
	var preview := node("Preview")
	await drag(preview.get_node("%Board"), [Vector2i(0, 6)])
	await drag(preview.get_node("%Board"), [Vector2i(0, 4)])
	await click(button_called(preview.get_node("%Actions"), "Cancel move"))
	check(preview.recorder.battle.unit_by_id("captain").tile, Vector2i(0, 6), "nothing moved")
	check(preview.recorder.battle.events.size(), 2, "nothing logged")
	var recorder: Object = preview.recorder
	for bad: String in ["", "1.5", "x", "99999999999999999999"]:
		preview.get_node("%Seed").text = bad
		await click(preview.get_node("%Reset"))
		check(preview.recorder == recorder, true, "refuses seed \"%s\"" % bad)


# --- E3 and E4 ---

func test_save_close_and_reopen() -> void:
	await start()
	await drag(node("Board"), [Vector2i(4, 4), Vector2i(3, 5)])
	var file := folder.path_join("mine")
	node("SaveDialog").file_selected.emit(file)
	var saved := editor.copy.pack
	# Text still being typed when Ctrl+S is pressed is saved too.
	type_into("/units/3/name", "Pike")
	await press(KEY_S, true)
	check(editor.copy.has_unsaved_changes(), false, "saved")
	editor.free()
	await start()
	check(editor.copy.pack, reference_pack(), "a new window starts afresh")
	node("OpenDialog").file_selected.emit(file + ".json")
	check(editor.copy.pack.units[3].tile, [3, 5], "the move was kept")
	check(editor.copy.pack.units[3].name, "Pike", "the name was kept")
	check(editor.copy.pack != saved, true, "and is newer than the first save")


func test_shared_files_are_never_written() -> void:
	await start()
	var before := FileAccess.get_file_as_string(kit.path_join("reference-battle.json"))
	await drag(node("Board"), [Vector2i(4, 4), Vector2i(3, 5)])
	editor.save_pack(kit.path_join("reference-battle.json"))
	check(node("Message").visible, true, "refused")
	check(FileAccess.get_file_as_string(kit.path_join("reference-battle.json")), before, "file")


func test_unsaved_changes_are_offered() -> void:
	await start()
	await drag(node("Board"), [Vector2i(4, 4), Vector2i(3, 5)])
	await press(KEY_O, true)
	check(node("Unsaved").visible, true, "asks first")
	check(node("OpenDialog").visible, false, "waits")
	node("Unsaved").custom_action.emit("discard")
	check(node("OpenDialog").visible, true, "then continues")


func test_every_broken_pack() -> void:
	await start()
	var expected: Dictionary = read_kit("broken-packs/expected.json")
	for name: String in expected:
		var held := editor.copy.pack
		editor.open_pack(kit.path_join("broken-packs/" + name))
		await settle()
		var problem: Dictionary = expected[name].problems[0]
		var shown := "%s at %s" % [problem.code, problem.at]
		if not expected[name].opens_for_editing:
			check(editor.copy.pack, held, name + " leaves the open pack alone")
			check(node("Message").visible and shown in node("Message").dialog_text, true, name + " says why")
			node("Message").hide()
			continue
		check(shown in node("Problems").get_item_text(0), true, name + " is listed")
		check(node("Play").disabled, true, name + " blocks play")
		editor.play()
		check(node("Preview").visible, false, name + " cannot be played another way")
		node("Message").hide()
		node("Problems").item_selected.emit(0)
		await settle()
		var notes := tree.get_nodes_in_group("shows_pack").filter(func(item: Control) -> bool:
			return item is Label and item.at == problem.at and item.is_visible_in_tree())
		check(notes.map(func(note: Label) -> bool: return note.text.contains(Validator.MEANINGS[problem.code])), [true], name + " is explained beside its field")
		if problem.at.ends_with("/tile"):
			check(node("Board").problems.size(), 1, name + " is marked on the map")


func test_problems_can_be_fixed_where_they_show() -> void:
	await start()
	editor.open_pack(kit.path_join("broken-packs/missing_objective.json"))
	await click(node("ObjectiveTool"))
	await drag(node("Board"), [Vector2i(6, 1)])
	check(node("Play").disabled, false, "objective added")
	editor.open_pack(kit.path_join("broken-packs/unit_outside_map.json"))
	await settle()
	var outside: Vector2i = node("Board").shown_at(node("Board").problems[0])
	await drag(node("Board"), [outside, Vector2i(3, 7)])
	check(node("Play").disabled, false, "unit dragged back onto the map")
