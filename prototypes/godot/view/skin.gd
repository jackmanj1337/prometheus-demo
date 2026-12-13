## A skin: the images and colours for the names a pack uses. Anything missing
## gets an obvious placeholder and a message, never an error.
extends RefCounted

const JsonText := preload("res://io/json_text.gd")

const MISSING_COLOUR := Color("ff00ff")

var tile_size := 16
var frame := Vector2i(32, 32)
var ground_line := 26

var _data: Dictionary
var _folder := ""
# File name to texture, or null when it cannot be shown.
var _images := {}
var _placeholder: Texture2D


## Returns "" or why the skin was refused. Check this before using the skin.
func open(path: String) -> String:
	var reader := JsonText.read_file(path)
	if reader.error:
		return reader.error
	var data: Variant = reader.value
	if data is not Dictionary or data.get("format_version") is not int or data.format_version != 1:
		return "%s is not a skin this program can read." % path.get_file()
	for field: String in ["terrain", "team_rings", "sprites", "unit_frame"]:
		if data.get(field) is not Dictionary:
			return "%s has no \"%s\" section." % [path.get_file(), field]
	var sizes := [data.get("tile_size"), data.unit_frame.get("width"), data.unit_frame.get("height"), data.unit_frame.get("ground_line")]
	if not sizes.all(func(size: Variant) -> bool: return size is int and size > 0):
		return "%s needs whole sizes above 0." % path.get_file()
	_data = data
	_folder = path.get_base_dir().simplify_path()
	tile_size = sizes[0]
	frame = Vector2i(sizes[1], sizes[2])
	ground_line = sizes[3]
	_placeholder = _draw_placeholder()
	return ""


func terrain(id: String) -> Texture2D:
	return _texture(_data.terrain.get(id))


func objective() -> Texture2D:
	return _texture(_data.get("objective"))


## The whole sheet. Its front view is the frame at the top left.
func sprite(id: String) -> Texture2D:
	return _texture(_data.sprites.get(id))


func is_placeholder(texture: Texture2D) -> bool:
	return texture == _placeholder


func team_colour(faction: String) -> Color:
	return Color.from_string(str(_data.team_rings.get(faction, "")), MISSING_COLOUR)


## One message for each thing this pack needs and the skin cannot show.
func messages(pack: Dictionary) -> Array[String]:
	var needed := {"the objective": _data.get("objective")}
	for type: Dictionary in pack.terrain.values():
		needed["terrain \"%s\"" % type.id] = _data.terrain.get(type.id)
	for unit: Dictionary in pack.units:
		needed["sprite \"%s\"" % unit.sprite] = _data.sprites.get(unit.sprite)
	var found: Array[String] = []
	for what: String in needed:
		if needed[what] == null:
			found.append("The skin has no image for %s." % what)
		elif is_placeholder(_texture(needed[what])):
			found.append("The image for %s is missing: %s." % [what, needed[what]])
	for faction: Dictionary in pack.factions:
		if not Color.html_is_valid(str(_data.team_rings.get(faction.id, ""))):
			found.append("The skin has no ring colour for faction \"%s\"." % faction.id)
	return found


func _texture(file: Variant) -> Texture2D:
	if file is not String:
		return _placeholder
	if not _images.has(file):
		_images[file] = _load(file)
	return _images[file] if _images[file] else _placeholder


# Skins are outside the project, so this reads the file instead of importing it.
func _load(file: String) -> Texture2D:
	var path := _folder.path_join(file).simplify_path()
	if not path.begins_with(_folder + "/") or not FileAccess.file_exists(path):
		return null
	var image := Image.load_from_file(path)
	return ImageTexture.create_from_image(image) if image and not image.is_empty() else null


func _draw_placeholder() -> Texture2D:
	var image := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	for y in 4:
		for x in 4:
			image.set_pixel(x, y, MISSING_COLOUR if (x + y) % 2 == 0 else Color.BLACK)
	return ImageTexture.create_from_image(image)
