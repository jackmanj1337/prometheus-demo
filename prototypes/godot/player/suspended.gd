## Keeps the battle being played, so that closing the app or losing power does
## not end it. It holds the pack, the start and the actions. Playing the actions
## again gives the same battle, because the dice depend on nothing else.
extends RefCounted

const JsonText := preload("res://io/json_text.gd")
const ScriptPlayer := preload("res://sim/script_player.gd")
const Validator := preload("res://pack/validator.gd")

const FORMAT_VERSION := 1

## Tests use another file.
static var path := "user://suspended.json"


## `battle` is what the battle screen's so_far() gives.
static func keep(battle: Dictionary) -> void:
	var text := JsonText.write(battle.merged({"format_version": FORMAT_VERSION}))
	# Written beside the old one and then swapped, so a crash cannot lose both.
	var file := FileAccess.open(path + ".new", FileAccess.WRITE)
	if file == null or not file.store_string(text):
		return
	file.close()
	DirAccess.rename_absolute(path + ".new", path)


static func forget() -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


## The battle as it was kept, or an empty Dictionary if there is none that this
## version can play to the same point.
static func read() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var kept: Variant = JsonText.read_file(path).value
	if kept is not Dictionary or kept.get("format_version") is not int or kept.format_version != FORMAT_VERSION:
		return {}
	if kept.get("setup") is not Dictionary or not Validator.check(kept.get("pack")).opens:
		return {}
	kept.id = "suspended"
	if ScriptPlayer.problem_with(kept.pack, kept) or ScriptPlayer.play(kept.pack, kept).rejected:
		return {}
	return kept
