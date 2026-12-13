## The shared look of the battle screen and the player app: one theme, sized to
## the window so that text stays readable and buttons stay easy to hit.
extends RefCounted

const BACKGROUND := Color("16181f")
const CARD := Color("232733")
const BUTTON := Color("34405c")
const BUTTON_HOVER := Color("435480")
const BUTTON_PRESSED := Color("27304a")
const FOCUS := Color("ffd23c")
const QUIET := Color("b9c0d0")
const WARNING := Color("ffb14a")
const BAD := Color("ff8d84")

## The least height of a button, about a fingertip.
const TOUCH := 44


static func font_size_for(window: Vector2) -> int:
	return clampi(int(minf(window.x / 68, window.y / 25)), 15, 40)


## Below this height some details move out of the way.
static func is_small(window: Vector2) -> bool:
	return window.y < 560


static func theme(font_size: int) -> Theme:
	var made := Theme.new()
	made.default_font_size = font_size
	var across := font_size * 0.6
	var down := maxf(font_size * 0.35, (TOUCH - font_size * 1.4) / 2)
	var colours := {"normal": BUTTON, "hover": BUTTON_HOVER, "pressed": BUTTON_PRESSED, "hover_pressed": BUTTON_PRESSED, "disabled": CARD}
	for type: String in ["Button", "OptionButton"]:
		for state: String in colours:
			made.set_stylebox(state, type, _box(colours[state], across, down))
		made.set_stylebox("focus", type, _outline())
		made.set_color("font_disabled_color", type, Color(QUIET, 0.45))
	made.set_stylebox("normal", "LineEdit", _box(Color("0d0f14"), across, down))
	made.set_stylebox("focus", "LineEdit", _outline())
	made.set_stylebox("panel", "PanelContainer", _box(CARD, across, across * 0.6))
	made.set_constant("v_separation", "PopupMenu", int(down * 2))
	made.set_constant("line_spacing", "Label", 0)
	for type: String in ["HBoxContainer", "VBoxContainer", "BoxContainer"]:
		made.set_constant("separation", type, int(font_size * 0.35))
	for side: String in ["h_separation", "v_separation"]:
		made.set_constant(side, "GridContainer", int(font_size * 0.4))
	return made


static func _box(colour: Color, across: float, down: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.set_corner_radius_all(5)
	box.content_margin_left = across
	box.content_margin_right = across
	box.content_margin_top = down
	box.content_margin_bottom = down
	return box


static func _outline() -> StyleBoxFlat:
	var box := _box(FOCUS, 0, 0)
	box.draw_center = false
	box.set_border_width_all(3)
	box.border_color = FOCUS
	return box
