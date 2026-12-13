## The player app: choose a pack, a seed and a skin, then play the battle.
##
## Start it with player.py. The battle itself is in battle/battle_screen.gd.
extends Control

const BattleScreen := preload("res://battle/battle_screen.gd")
const BattleSkin := preload("res://view/skin.gd")
const Controls := preload("res://battle/controls.gd")
const JsonText := preload("res://io/json_text.gd")
const Look := preload("res://view/look.gd")
const PackFile := preload("res://pack/pack_file.gd")
const SharedFiles := preload("res://io/shared_files.gd")

var pack: Dictionary

var _problems: Array = []
var _skins := SharedFiles.skins()
# Tests can begin from a script's starting state. The first is the pack's own.
var _starts: Array[Dictionary] = [{"id": "The beginning", "setup": {}}]

@onready var _battle: BattleScreen = %Battle


func _ready() -> void:
	Controls.install()
	get_window().min_size = Vector2i(640, 360)
	get_window().files_dropped.connect(_on_files_dropped)
	%Open.pressed.connect(%OpenDialog.popup_centered_ratio.bind(0.7))
	%OpenDialog.file_selected.connect(open_pack)
	%SkinDialog.file_selected.connect(choose_skin)
	%SkinPicker.item_selected.connect(_on_skin_picked)
	%StartPicker.item_selected.connect(_on_start_picked)
	%SeedPicker.submitted.connect(play)
	%Play.pressed.connect(play)
	_battle.closed.connect(_stop_playing)
	resized.connect(_fit)
	%SeedPicker.text = "1"
	_list_skins(0)
	_read_starts(SharedFiles.folder().path_join("action-scripts.json"))
	open_pack(SharedFiles.folder().path_join("reference-battle.json"))
	_read_arguments()
	_fit()
	%Play.grab_focus()


func _read_arguments() -> void:
	for argument in OS.get_cmdline_user_args():
		var value := argument.get_slice("=", 1)
		if argument.begins_with("--seed="):
			%SeedPicker.text = value
		elif argument.begins_with("--skin="):
			choose_skin(value)
		elif argument.begins_with("--logs="):
			_battle.logs_folder = value
		else:
			open_pack(argument)


func _input(event: InputEvent) -> void:
	# After a mouse or finger, keys need somewhere to begin.
	if %Setup.visible and Controls.device_of(event) in ["keyboard", "controller"] and get_viewport().gui_get_focus_owner() == null:
		%Play.grab_focus()


# --- Choosing ---

## Open a pack. A refused one leaves the pack that was open alone.
func open_pack(path: String) -> void:
	if _battle.visible:
		return
	var file := PackFile.read(path)
	if file.error:
		%Message.text = "Cannot open %s. %s%s" % [path.get_file(), file.error, " The pack you had open is unchanged." if pack else ""]
		return
	pack = file.pack
	_problems = file.problems
	%PackName.text = "%s (%s)" % [pack.name, path.get_file()]
	_check()


## Show why the pack cannot be played, if it cannot.
func _check() -> void:
	var blockers := PackFile.play_blockers(pack, _problems, _starts[%StartPicker.selected].setup)
	%Message.text = "Fix this in the editor first:\n" + "\n".join(blockers) if blockers else ""
	%Play.disabled = not blockers.is_empty()


func choose_skin(path: String) -> void:
	var problem := BattleSkin.new().open(path)
	if problem:
		%Message.text = problem
		_list_skins(0)
		return
	if path not in _skins:
		_skins.append(path)
	_list_skins(_skins.find(path))


func _list_skins(selected: int) -> void:
	%SkinPicker.clear()
	for path in _skins:
		%SkinPicker.add_item(SharedFiles.skin_name(path))
	%SkinPicker.add_item("Other…")
	%SkinPicker.select(selected)


func _on_skin_picked(index: int) -> void:
	if index == _skins.size():
		%SkinPicker.select(0)
		%SkinDialog.popup_centered_ratio(0.7)


func _read_starts(path: String) -> void:
	var scripts: Variant = JsonText.read_file(path).value
	if scripts is Array:
		for script: Dictionary in scripts:
			if script.has("setup"):
				_starts.append(script)
	for start in _starts:
		%StartPicker.add_item(start.id.replace("_", " "))


func _on_start_picked(index: int) -> void:
	if _starts[index].has("seed"):
		%SeedPicker.text = str(_starts[index].seed)
	_check()


# --- Playing ---

func play() -> void:
	if %Play.disabled:
		return
	var chosen: Variant = %SeedPicker.chosen()
	if chosen == null:
		%Message.text = "The seed must be a whole number, such as 1."
		return
	%Message.text = ""
	%Setup.hide()
	_battle.show()
	_battle.start(pack, _skins, %SkinPicker.selected, chosen, _starts[%StartPicker.selected].setup)


func _stop_playing() -> void:
	_battle.hide()
	%Setup.show()
	%SkinPicker.select(_battle.skin_index)
	%SeedPicker.text = str(_battle.battle_seed)
	%Play.grab_focus()


func _on_files_dropped(files: PackedStringArray) -> void:
	open_pack(files[0])


func _fit() -> void:
	var font_size := Look.font_size_for(size)
	if theme and theme.default_font_size == font_size:
		return
	theme = Look.theme(font_size)
	%Background.color = Look.BACKGROUND
	%Title.add_theme_font_size_override("font_size", int(font_size * 1.5))
	%Message.modulate = Look.WARNING
	%Play.add_theme_font_size_override("font_size", int(font_size * 1.3))
