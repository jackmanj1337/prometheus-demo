## Makes what every package needs besides the program: icons, drawn from the
## shared art, and the licences of everything inside. build.py runs this with
## the shared art folder and an output folder.
extends SceneTree

const ICON_SIZES: Array[int] = [180, 192, 512]
const GROUND := Color("2c4a7c")


func _initialize() -> void:
	quit(1)
	var arguments := OS.get_cmdline_user_args()
	var art := arguments[0]
	var output := arguments[1]
	var sheet := Image.load_from_file(art.path_join("units/knight__cyan.png"))
	for size in ICON_SIZES:
		if _icon(sheet, size).save_png(output.path_join("icon-%d.png" % size)) != OK:
			return
	var file := FileAccess.open(output.path_join("LICENCES.txt"), FileAccess.WRITE)
	if file == null:
		return
	file.store_string(_licences())
	quit(0)


# The Captain facing the player. Phones round off the corners, so the figure
# stays in the middle and the colour reaches every edge.
func _icon(sheet: Image, size: int) -> Image:
	var icon := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	icon.fill(GROUND)
	var figure := sheet.get_region(Rect2i(6, 9, 20, 20))
	var width := int(size * 0.8)
	figure.resize(width, width, Image.INTERPOLATE_NEAREST)
	icon.blend_rect(figure, Rect2i(0, 0, width, width), Vector2i.ONE * int((size - width) / 2.0))
	return icon


func _licences() -> String:
	var text := """This program was made with Godot Engine, whose licence and parts are listed below.
Its own code is under the MIT licence in this project's repository.
The art is MiniWorld Sprites by Shade (Kurt Gabriel Sotelo), with octoshrimpy, under CC0 1.0.

GODOT ENGINE %s

%s
PARTS OF GODOT ENGINE
""" % [Engine.get_version_info().string, Engine.get_license_text()]
	for component: Dictionary in Engine.get_copyright_info():
		text += "\n%s\n" % component.name
		for part: Dictionary in component.parts:
			text += "    © %s\n    Licence: %s\n" % ["\n    © ".join(part.copyright), part.license]
	var licences := Engine.get_license_info()
	for id: String in licences:
		text += "\n\n%s\n\n%s\n" % [id, licences[id]]
	return text
