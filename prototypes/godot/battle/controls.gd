## Which keys and buttons do what, and which kind of device is in use.
##
## Godot's own ui_* actions already cover arrows, the D-pad and the left stick.
## This adds the rest, so that menus and the map answer to the same actions.
extends RefCounted

const KEYS := {
	"ui_accept": [],
	"ui_cancel": [KEY_BACKSPACE],
	"battle_end_turn": [KEY_E],
	"battle_next": [KEY_TAB],
	"battle_previous": [KEY_MASK_SHIFT | KEY_TAB],
	"battle_menu": [KEY_M],
}
const BUTTONS := {
	"ui_accept": JOY_BUTTON_A,
	"ui_cancel": JOY_BUTTON_B,
	"battle_end_turn": JOY_BUTTON_X,
	"battle_next": JOY_BUTTON_RIGHT_SHOULDER,
	"battle_previous": JOY_BUTTON_LEFT_SHOULDER,
	"battle_menu": JOY_BUTTON_START,
}
const DIRECTIONS := {
	"ui_left": Vector2i.LEFT,
	"ui_right": Vector2i.RIGHT,
	"ui_up": Vector2i.UP,
	"ui_down": Vector2i.DOWN,
}
const HINTS := {
	"mouse": "Click to choose. Right-click to go back.",
	"touch": "Tap to choose. Tap away from the blue tiles to go back.",
	"keyboard": "Arrows move. Enter choose. Esc back. E end turn. Tab next unit. M menu.",
	"controller": "A choose.  B back.  X end turn.  LB RB units.  START menu.",
}
const STICK_DEADZONE := 0.5


## Safe to call more than once.
static func install() -> void:
	for action: String in KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, STICK_DEADZONE)
		var events: Array[InputEvent] = []
		for key: int in KEYS[action]:
			var pressed := InputEventKey.new()
			pressed.keycode = (key & KEY_CODE_MASK) as Key
			pressed.shift_pressed = key & KEY_MASK_SHIFT != 0
			events.append(pressed)
		var button := InputEventJoypadButton.new()
		button.button_index = BUTTONS[action]
		button.device = -1  # Any controller.
		events.append(button)
		for event in events:
			if not InputMap.action_has_event(action, event):
				InputMap.action_add_event(action, event)


## "mouse", "touch", "keyboard", "controller", or "" if the event says nothing.
static func device_of(event: InputEvent) -> String:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		return "touch"
	if event is InputEventMouse:
		# Godot repeats every touch as a mouse event, so that buttons notice it.
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return "touch"
		var still := event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.is_zero_approx()
		return "" if still else "mouse"
	if event is InputEventKey:
		return "keyboard"
	if event is InputEventJoypadButton:
		return "controller"
	if event is InputEventJoypadMotion and absf(event.axis_value) >= STICK_DEADZONE:
		return "controller"
	return ""


static func is_press(event: InputEvent, action: String) -> bool:
	return event.is_action_pressed(action, false, true)
