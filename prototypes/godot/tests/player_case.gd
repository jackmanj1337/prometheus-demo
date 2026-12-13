## Shared by the tests that play in the real player app, with events from each kind
## of device.
extends "res://tests/test_case.gd"

const BattleScreen := preload("res://battle/battle_screen.gd")
const Choice := preload("res://battle/choice.gd")
const Hands := preload("res://tests/hands.gd")
const Playback := preload("res://battle/playback.gd")
const Player := preload("res://player/player.gd")
const Suspended := preload("res://player/suspended.gd")

const SIZES: Array[Vector2i] = [Vector2i(1280, 800), Vector2i(844, 390)]
const UPRIGHT := Vector2i(390, 844)
const MISSING_IMAGE := 2

var player: Player
var screen: BattleScreen
var hands: Hands
var tree: SceneTree = Engine.get_main_loop()
var _temporary := DirAccess.create_temp("prometheus")
var folder := _temporary.get_current_dir()
var _keeping := DirAccess.create_temp("prometheus")


# Before anything else, or a test could remove a battle that a person was playing.
func _init() -> void:
	Suspended.path = _keeping.get_current_dir().path_join("suspended.json")


## Open a new player app, with its battles shown at once.
func start(size := SIZES[0]) -> void:
	tidy()
	await open_app(size)


func open_app(size := SIZES[0]) -> void:
	tree.root.size = size
	player = (load("res://player/player.tscn") as PackedScene).instantiate()
	tree.root.add_child(player)
	screen = player.get_node("%Battle")
	screen.logs_folder = folder
	screen.speed = "Instant"
	hands = Hands.new(screen, self)
	hands.place = player
	await hands.settle()


func tidy() -> void:
	close_app()
	Suspended.forget()
	hands = null  # It refers back to this test, which would keep both alive.
	tree.root.size = SIZES[0]


## As if the program had been closed. What it wrote stays.
func close_app() -> void:
	if player:
		player.free()
	player = null


func node(name: String) -> Node:
	return player.get_node("%" + name)


## A part of the battle screen.
func part(name: String) -> Node:
	return screen.get_node("%" + name)


func battle() -> Battle:
	return screen.recorder.battle


func script_called(id: String) -> Dictionary:
	return read_kit("action-scripts.json").filter(func(s: Dictionary) -> bool: return s.id == id)[0]


## Pick a script's starting state on the first screen, and play.
func begin(id: String) -> void:
	for i: int in node("StartPicker").item_count:
		if node("StartPicker").get_item_text(i) == id.replace("_", " "):
			node("StartPicker").select(i)
			node("StartPicker").item_selected.emit(i)
	node("SeedPicker").text = str(script_called(id).seed)
	await hands.press("Play")


## The one log in the folder, which is then removed.
func saved_log() -> Variant:
	var files := DirAccess.get_files_at(folder)
	check(files.size(), 1, "logs saved")
	var value: Variant = JsonText.read_file(folder.path_join(files[0])).value
	DirAccess.remove_absolute(folder.path_join(files[0]))
	return value


## What every usable button says.
func titles() -> Array:
	var buttons := player.find_children("*", "Button", true, false)
	return buttons.filter(func(b: Button) -> bool: return b.is_visible_in_tree() and not b.disabled).map(func(b: Button) -> String: return b.text)
