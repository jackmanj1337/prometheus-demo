## Draws a battlefield and reports which tile the pointer is on. It knows no
## rules: the editor and the battle screen tell it what to show, then call
## queue_redraw().
##
## The editor leaves a border one tile wide around the map. Anything placed off
## the map appears there, on the side it lies, so it can be seen and picked up.
extends Control

const BattleSkin := preload("res://view/skin.gd")

const OUTLINE := Color("111318")
const PROBLEM := Color("ff2d2d")
const OBJECTIVE := Color("ffd23c")
const SELECTION := Color.WHITE

signal pressed(tile: Vector2i)
## The pointer entered another tile while held down.
signal dragged(tile: Vector2i)
signal released(tile: Vector2i)

var skin: BattleSkin
var terrain := {}
var grid: Array = []
## Each has `tile`, `sprite` and `faction`. With `hp` and `max_hp` it shows a
## health bar, and with `faded` true it is dimmed. While it moves, `position` says
## where it is between tiles. `tint` multiplies its colours.
var units: Array[Dictionary] = []
var objectives: Array[Vector2i] = []
## Tile to colour.
var tints := {}
## Tiles to mark as holding a problem.
var problems: Array[Vector2i] = []
## A tile, or null.
var selected: Variant = null

## Tiles of border on each side.
var border := 1

var _last := Vector2i.MIN


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true


func size_in_tiles() -> Vector2i:
	return Vector2i(grid[0].length(), grid.size())


## True for a tile on the map itself.
func contains(tile: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, size_in_tiles()).has_point(tile)


## Where something at `tile` is drawn: itself, or the border if it is off the map.
func shown_at(tile: Vector2i) -> Vector2i:
	return tile.clamp(-Vector2i.ONE * border, size_in_tiles() + Vector2i.ONE * (border - 1))


func rect_of(tile: Vector2i) -> Rect2:
	var tiles := Vector2(size_in_tiles() + Vector2i.ONE * 2 * border)
	var fit := minf(size.x / tiles.x, size.y / tiles.y) / skin.tile_size
	# Whole steps keep the pixels square. On a small screen size matters more, so
	# half steps are allowed there. Below 1 there is no choice.
	if fit >= 1:
		fit = floorf(fit) if fit >= 3 else floorf(fit * 2) / 2
	var side := fit * skin.tile_size
	var corner := ((size - tiles * side) / 2).floor()
	return Rect2(corner + Vector2(tile + Vector2i.ONE * border) * side, Vector2.ONE * side)


func tile_at(point: Vector2) -> Vector2i:
	var first := rect_of(Vector2i.ZERO)
	return Vector2i(((point - first.position) / first.size).floor())


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_last = tile_at(event.position)
		if event.pressed:
			pressed.emit(_last)
		else:
			released.emit(_last)
		accept_event()
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var tile := tile_at(event.position)
		if tile != _last:
			_last = tile
			dragged.emit(tile)


func _draw() -> void:
	if skin == null or grid.is_empty():
		return
	for y in grid.size():
		for x: int in grid[y].length():
			draw_texture_rect(skin.terrain(terrain[grid[y][x]].id), rect_of(Vector2i(x, y)), false)
	for tile in objectives:
		draw_texture_rect(skin.objective(), rect_of(shown_at(tile)), false)
	for tile: Vector2i in tints:
		draw_rect(rect_of(tile).grow(-1), tints[tile])

	# Lower rows last, so that a tall sprite overlaps the tile above it.
	var order := units.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.tile.y < b.tile.y)
	order.map(_draw_ring)
	order.map(_draw_unit)
	# Borders go over the units, so an occupied objective still shows.
	for tile in objectives:
		_draw_border(tile, OBJECTIVE)
	if selected != null:
		_draw_border(selected, SELECTION)
	for tile in problems:
		_draw_border(tile, PROBLEM)
		_draw_badge(tile)
	_draw_marks()
	# Health goes over everything, because a player always needs it.
	for unit: Dictionary in order:
		if unit.has("hp"):
			_draw_health(unit)


## For screens that add their own marks under the health numbers.
func _draw_marks() -> void:
	pass


func _draw_border(tile: Vector2i, colour: Color) -> void:
	var area := rect_of(shown_at(tile))
	var width := maxf(2, area.size.x / 20)
	draw_rect(area.grow(-width), OUTLINE, false, width * 2)
	draw_rect(area.grow(-width), colour, false, width)


func _draw_badge(tile: Vector2i) -> void:
	var area := rect_of(shown_at(tile))
	var radius := area.size.x * 0.18
	var centre := area.position + Vector2(area.size.x - radius, radius)
	draw_circle(centre, radius, PROBLEM)
	_draw_text("!", centre, int(radius * 1.7))


func _area_of(unit: Dictionary) -> Rect2:
	var area := rect_of(shown_at(unit.tile))
	if unit.has("position"):
		area.position += (unit.position - Vector2(unit.tile)) * area.size
	return area


func _draw_ring(unit: Dictionary) -> void:
	var area := _area_of(unit)
	var pixel := area.size.x / 16
	draw_set_transform(area.position + area.size * Vector2(0.5, 0.84), 0, Vector2(1, 0.46))
	draw_circle(Vector2.ZERO, pixel * 8, OUTLINE)
	draw_circle(Vector2.ZERO, pixel * 7.3, _shade(unit, skin.team_colour(unit.faction)))
	draw_set_transform(Vector2.ZERO)


func _draw_unit(unit: Dictionary) -> void:
	var area := _area_of(unit)
	var texture := skin.sprite(unit.sprite)
	if skin.is_placeholder(texture):
		draw_texture_rect(texture, area.grow(-area.size.x / 6), false, _shade(unit, Color.WHITE))
		_draw_text("?", area.get_center(), int(area.size.x * 0.5))
		return
	var pixel := area.size.x / skin.tile_size
	var extent := Vector2(skin.frame) * pixel
	var corner := Vector2(area.get_center().x - extent.x / 2, area.end.y - skin.ground_line * pixel)
	draw_texture_rect_region(texture, Rect2(corner, extent), Rect2(Vector2.ZERO, skin.frame), _shade(unit, Color.WHITE))


func _draw_health(unit: Dictionary) -> void:
	var area := _area_of(unit)
	var bar := Rect2(area.position + area.size * Vector2(0.08, 0.88), area.size * Vector2(0.84, 0.1))
	var part := clampf(float(unit.hp) / maxi(1, unit.max_hp), 0, 1)
	draw_rect(bar.grow(1), OUTLINE)
	draw_rect(Rect2(bar.position, bar.size * Vector2(part, 1)), skin.team_colour(unit.faction).lightened(0.2))
	_draw_text(str(unit.hp), area.position + area.size * Vector2(0.24, 0.72), int(maxf(16, area.size.x * 0.28)))


func _draw_text(text: String, centre: Vector2, font_size: int, colour := Color.WHITE) -> void:
	var font := get_theme_default_font()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var start := centre + Vector2(-width, font.get_ascent(font_size) - font.get_descent(font_size)) / 2
	draw_string_outline(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color(OUTLINE, colour.a))
	draw_string(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)


func _shade(unit: Dictionary, colour: Color) -> Color:
	return (colour.darkened(0.45) if unit.get("faded", false) else colour) * unit.get("tint", Color.WHITE)
