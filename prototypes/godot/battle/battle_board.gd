## The battlefield as a player sees it: the shared map, plus a cursor that every
## input device moves, marks for targets, and words over the fighting.
extends "res://view/board_view.gd"

const Controls := preload("res://battle/controls.gd")

const CURSOR := Color("fff6c8")
const TARGET := Color("ff4040")
const REACH_DOT := Color(1, 1, 1, 0.75)
## Seconds before a held direction repeats, and between repeats.
const REPEAT_AFTER := 0.35
const REPEAT_EVERY := 0.11

## A tile was clicked, tapped or chosen with a button.
signal chosen(tile: Vector2i)
signal cursor_moved

var cursor := Vector2i.ZERO
## Where the picked unit could be attacking.
var targets: Array[Vector2i] = []
## Tiles the picked unit can reach.
var reachable: Array[Vector2i] = []
## Words over a tile: `text`, `tile`, `colour` and `progress`. Empty for none.
var words := {}
## Words across the map: `text`, `colour` and `progress`. Empty for none.
var banner := {}

var _held_tile: Variant = null
var _wait := 0.0


func _init() -> void:
	border = 0


func _notification(what: int) -> void:
	if what == NOTIFICATION_FOCUS_ENTER:
		# A direction still held from a menu should not move the cursor at once.
		_wait = REPEAT_AFTER


func _process(delta: float) -> void:
	if not has_focus():
		return
	for action: String in Controls.DIRECTIONS:
		if Input.is_action_pressed(action):
			_wait -= delta
			if _wait <= 0:
				_wait = REPEAT_EVERY
				_step(Controls.DIRECTIONS[action])
			return


func put_cursor(tile: Vector2i) -> void:
	tile = tile.clamp(Vector2i.ZERO, size_in_tiles() - Vector2i.ONE)
	if tile != cursor:
		cursor = tile
		cursor_moved.emit()
		queue_redraw()


func _step(direction: Vector2i) -> void:
	put_cursor(cursor + direction)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if contains(tile_at(event.position)):
			put_cursor(tile_at(event.position))
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# Choosing on release lets a finger slide off a tile it hit by mistake.
		var tile := tile_at(event.position)
		if event.pressed:
			_held_tile = tile if contains(tile) else null
			if _held_tile != null:
				put_cursor(tile)
		elif _held_tile != null:
			if tile == _held_tile:
				chosen.emit(tile)
			_held_tile = null
		accept_event()
	elif Controls.is_press(event, "ui_accept"):
		accept_event()
		chosen.emit(cursor)
	else:
		for action: String in Controls.DIRECTIONS:
			if event.is_action(action):
				# Otherwise Godot would move on to a button beside the map.
				accept_event()
				if Input.is_action_just_pressed_by_event(action, event):
					_wait = REPEAT_AFTER
					_step(Controls.DIRECTIONS[action])


func _draw() -> void:
	super()
	if skin == null or grid.is_empty():
		return
	for tile in reachable:
		var area := rect_of(tile)
		draw_circle(area.get_center(), area.size.x * 0.07, REACH_DOT)
	for tile in targets:
		_draw_corners(tile, TARGET, 0.0)
	if has_focus():
		_draw_corners(cursor, CURSOR, 0.06)
	if words:
		_draw_words()
	if banner:
		_draw_banner()


# Corner brackets, so that a target differs from a move by shape and not only colour.
func _draw_corners(tile: Vector2i, colour: Color, inset: float) -> void:
	var area := rect_of(tile)
	var width := maxf(2, area.size.x / 16)
	area = area.grow(-width - area.size.x * inset)
	var length := area.size.x * 0.28
	for right: float in [0, 1]:
		for low: float in [0, 1]:
			var corner := area.position + area.size * Vector2(right, low)
			var points := PackedVector2Array([corner + Vector2(0, length * (1 - 2 * low)), corner, corner + Vector2(length * (1 - 2 * right), 0)])
			draw_polyline(points, OUTLINE, width * 2)
			draw_polyline(points, colour, width)


func _draw_words() -> void:
	var area := rect_of(words.tile)
	var font_size := int(maxf(20, area.size.x * 0.42))
	var half := get_theme_default_font().get_string_size(words.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size) / 2 + Vector2(4, 0)
	var rise := area.size.y * 0.5 * minf(1, words.progress * 2.5)
	var centre := Vector2(area.get_center().x, area.end.y - area.size.y * 0.4 - rise)
	centre = centre.clamp(half, (size - half).max(half))
	_draw_text(words.text, centre, font_size, words.colour)


func _draw_banner() -> void:
	var font_size := int(clampf(size.y / 11, 24, 72))
	var height := font_size * 1.8
	var strip := Rect2(0, (size.y - height) / 2, size.x, height)
	var fade := clampf(minf(banner.progress, 1 - banner.progress) * 6, 0, 1)
	draw_rect(strip, Color(OUTLINE, 0.85 * fade))
	draw_rect(Rect2(strip.position, Vector2(size.x, 4)), Color(banner.colour, fade))
	draw_rect(Rect2(strip.position + Vector2(0, height - 4), Vector2(size.x, 4)), Color(banner.colour, fade))
	_draw_text(banner.text, strip.get_center(), font_size, Color(1, 1, 1, fade))
