## A pretend player. It uses one device at a time and only what the battle screen
## shows, through the same input path as real events. It never calls the screen.
extends RefCounted

const BattleScreen := preload("res://battle/battle_screen.gd")
const TestCase := preload("res://tests/test_case.gd")

const DEVICES: Array[String] = ["mouse", "touch", "controller", "keyboard"]
const DIRECTIONS := {
	Vector2i.LEFT: [JOY_BUTTON_DPAD_LEFT, KEY_LEFT],
	Vector2i.RIGHT: [JOY_BUTTON_DPAD_RIGHT, KEY_RIGHT],
	Vector2i.UP: [JOY_BUTTON_DPAD_UP, KEY_UP],
	Vector2i.DOWN: [JOY_BUTTON_DPAD_DOWN, KEY_DOWN],
}
const ACCEPT := [JOY_BUTTON_A, KEY_ENTER]
const BACK := [JOY_BUTTON_B, KEY_ESCAPE]
## Buttons that keys and controllers reach by a shortcut instead.
const SHORTCUTS := {"End turn": [JOY_BUTTON_X, KEY_E], "Menu": [JOY_BUTTON_START, KEY_M]}

var device := "mouse"
## Change device before every press.
var keeps_switching := false
## Before each attack, look at the forecast and take the move back once.
var hesitates := false
## Where to look for buttons. Usually the battle screen.
var place: Control

var _screen: BattleScreen
var _test: TestCase
var _tree: SceneTree = Engine.get_main_loop()


func _init(screen: BattleScreen, test: TestCase) -> void:
	_screen = screen
	_test = test
	place = screen


# --- Playing ---

func play(script: Dictionary) -> void:
	for entry: Dictionary in script.actions:
		var action := entry.duplicate()
		if action.has("to"):
			action.to = Vector2i(action.to[0], action.to[1])
		await act(action)


## Carry out one action as a player would.
func act(action: Dictionary) -> void:
	if action.do == "end_phase":
		await press("End turn")
		if find("End turn now"):
			await press("End turn now")
		return
	if _test.failures:
		return  # The battle has gone another way, so the rest means nothing.
	var start: Vector2i = _screen.recorder.battle.unit_by_id(action.unit).tile
	await choose(start)
	await choose(action.to)
	if action.do != "attack":
		await press({"wait": "Wait here", "seize": "Seize"}[action.do])
		return
	var attack: String = "Attack %s…" % _screen.recorder.battle.unit_by_id(action.target).data.name
	if hesitates:
		var events := _screen.recorder.battle.events.size()
		await press(attack)
		_test.check(_screen.get_node("%Forecast").is_visible_in_tree(), true, "the forecast shows")
		await press("Back")
		await press("Cancel move")
		_test.check(_screen.recorder.battle.unit_by_id(action.unit).tile, start, "the move was taken back")
		_test.check(_screen.recorder.battle.events.size(), events, "nothing was logged")
		await choose(action.to)
	await press(attack)
	await press("Attack!")


## Click, tap or otherwise choose a tile.
func choose(tile: Vector2i) -> void:
	_switch()
	var board: Control = _screen.get_node("%Board")
	if device in ["mouse", "touch"]:
		await _point(board.global_position + board.rect_of(tile).get_center())
		return
	for step in 100:
		var way: Vector2i = tile - board.cursor
		if way == Vector2i.ZERO:
			await key(ACCEPT)
			return
		await key(DIRECTIONS[Vector2i(signi(way.x), 0) if way.x else Vector2i(0, signi(way.y))])
	_test.failures.append("the cursor never reached %s" % tile)


func press(title: String) -> void:
	_switch()
	await settle()
	var button := find(title)
	if button == null:
		_test.failures.append("no button called %s" % title)
		return
	if device in ["mouse", "touch"]:
		await _point(button.get_global_rect().get_center())
		return
	if SHORTCUTS.has(title):
		await key(SHORTCUTS[title])
		return
	for step in 20:
		var held := _tree.root.gui_get_focus_owner()
		if held == button:
			await key(ACCEPT)
			return
		var way := Vector2.RIGHT
		if held:
			way = button.get_global_rect().get_center() - held.get_global_rect().get_center()
		# The next row first, then along it.
		var next := Vector2i(0, signi(int(way.y))) if absf(way.y) > 5 else Vector2i(1 if way.x > 0 else -1, 0)
		await key(DIRECTIONS[next])
	_test.failures.append("the %s could not reach %s" % [device, title])


## Go back without a button. A finger has no way to, and uses the buttons.
func back() -> void:
	_switch()
	if device == "mouse":
		var board: Control = _screen.get_node("%Board")
		await _point(board.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	else:
		await key(BACK)


## A button the player can see and use, or null.
func find(title: String) -> Button:
	var overlay: Control = _screen.get_node("%Overlay")
	for button: Button in place.find_children("*", "Button", true, false):
		var covered := overlay.is_visible_in_tree() and not overlay.is_ancestor_of(button)
		if button.text == title and button.is_visible_in_tree() and not button.disabled and not covered:
			return button
	return null


func _switch() -> void:
	if keeps_switching:
		device = DEVICES[(DEVICES.find(device) + 1) % DEVICES.size()]


# --- Events ---

func settle() -> void:
	for i in 3:
		await _tree.process_frame


## Press and release a button: [controller button, key].
func key(codes: Array) -> void:
	for down: bool in [true, false]:
		if device == "controller":
			var button := InputEventJoypadButton.new()
			button.button_index = codes[0]
			button.pressed = down
			Input.parse_input_event(button)
		else:
			var typed := InputEventKey.new()
			typed.keycode = codes[1]
			typed.pressed = down
			Input.parse_input_event(typed)
		await _tree.process_frame
	await settle()


func _point(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for down: bool in [true, false]:
		point(at, down, button)
		await _tree.process_frame
	await settle()


func point(at: Vector2, down: bool, button := MOUSE_BUTTON_LEFT) -> void:
	if device == "touch":
		var touch := InputEventScreenTouch.new()
		touch.position = at
		touch.pressed = down
		Input.parse_input_event(touch)
		return
	var click := InputEventMouseButton.new()
	click.button_index = button
	click.position = at
	click.global_position = at
	click.pressed = down
	Input.parse_input_event(click)
