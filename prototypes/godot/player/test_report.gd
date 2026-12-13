## Tells a test that drives a browser what is on the screen, because a page shows
## it only a picture. The address needs ?report. Positions are in page pixels.
extends Node

const Browser := preload("res://io/browser.gd")
const JsonText := preload("res://io/json_text.gd")
const ScriptPlayer := preload("res://sim/script_player.gd")
const SharedFiles := preload("res://io/shared_files.gd")

var player: Control


## Every shared script's log, by script ID, as the headless runner would write it.
static func script_logs() -> Dictionary:
	var pack: Dictionary = JsonText.read_file(SharedFiles.folder().path_join("reference-battle.json")).value
	var logs := {}
	for script: Dictionary in JsonText.read_file(SharedFiles.folder().path_join("action-scripts.json")).value:
		logs[script.id] = ScriptPlayer.play(pack, script)
	return logs


func _ready() -> void:
	Browser.publish("prometheusLogs", JsonText.write(script_logs()))


func _process(_delta: float) -> void:
	var screen: Control = player.get_node("%Battle")
	var board: Control = screen.get_node("%Board")
	var report := {"buttons": {}, "texts": [], "tiles": {}, "frame": Engine.get_process_frames()}
	for control: Control in player.find_children("*", "Control", true, false):
		if not control.is_visible_in_tree() or not (control is Label or control is Button) or not control.text:
			continue
		if control is Button:
			report.buttons[control.text] = _middle(control.get_global_rect())
		else:
			report.texts.append(control.text)
	if screen.recorder and screen.visible:
		report.watching = screen.is_watching()
		report.output = screen.recorder.output()
		for y: int in board.grid.size():
			for x: int in board.grid[y].length():
				var tile := Vector2i(x, y)
				report.tiles["%d,%d" % [x, y]] = _middle(Rect2(board.global_position + board.rect_of(tile).position, board.rect_of(tile).size))
		report.cursor = [board.cursor.x, board.cursor.y]
	Browser.publish("prometheusReport", JsonText.write(report))


func _middle(area: Rect2) -> Array:
	return [area.get_center().x, area.get_center().y]
