## The pages that open over a battle: the menu, the story so far, the controls,
## restarting and leaving. They use the nodes under Overlay in battle_screen.tscn.
extends RefCounted

const Browser := preload("res://io/browser.gd")
const Controls := preload("res://battle/controls.gd")
const SharedFiles := preload("res://io/shared_files.gd")

const TITLES := {
	"menu": "Menu",
	"log": "What happened",
	"controls": "Controls",
	"restart": "Play from the start",
	"leave": "Leave this battle?",
}

## The page that is open, or "".
var page := ""

# A BattleScreen. Untyped because it also refers to this file.
var _screen: Control


func _init(screen: Control) -> void:
	_screen = screen
	_at("SeedPage").submitted.connect(_start_again)


func open(name: String) -> void:
	if _screen.is_watching():
		return
	page = name
	_at("Title").text = TITLES[page]
	_at("Status").text = ""
	_at("MenuPage").visible = page == "menu"
	_at("SeedPage").visible = page == "restart"
	_at("TextPage").visible = page in ["log", "controls"]
	_screen.empty(_at("MenuPage"))
	_screen.empty(_at("PageActions"))
	match page:
		"menu":
			_fill_menu()
		"log":
			_at("TextPage").text = "\n".join(_screen.story)
			_at("TextPage").scroll_to_line.call_deferred(_screen.story.size() - 1)
		"controls":
			_at("TextPage").text = "\n\n".join(Controls.HINTS.keys().map(func(device: String) -> String:
				return "%s: %s" % [device.capitalize(), Controls.HINTS[device]]))
		"restart":
			_at("SeedPage").text = str(_screen.battle_seed)
			_screen.add_button(_at("PageActions"), "Start again", _start_again)
		"leave":
			_at("Status").text = "The battle is over." if _screen.is_over() else _screen.leave_warning
			_screen.add_button(_at("PageActions"), _screen.leave_label, _leave)
	if page != "menu":
		_screen.add_button(_at("PageActions"), "Back", back)
	_at("Overlay").show()
	_screen.refresh()


func back() -> void:
	if page == "menu" or _screen.is_over():
		close()
	else:
		open("menu")


func close() -> void:
	page = ""
	_at("Overlay").hide()
	_screen.refresh()


func place_focus() -> void:
	if _at("TextPage").visible:
		# So that up and down scroll it.
		_at("TextPage").grab_focus()
	else:
		_screen.focus_first_button([_at("MenuPage"), _at("PageActions")] as Array[Control])


func _fill_menu() -> void:
	var skin := SharedFiles.skin_name(_screen.skin_paths[_screen.skin_index])
	var buttons := {
		"Continue": close,
		"What happened": open.bind("log"),
		"Save log": _screen.save_log_quickly,
		"Save log as…": _screen.ask_where_to_save_log,
		"Skin: " + skin: _next_skin,
		"Speed: " + _screen.speed: _next_speed,
		"Controls": open.bind("controls"),
		"Restart…": open.bind("restart"),
		_screen.leave_label: open.bind("leave"),
	}
	if Browser.is_here():
		buttons.erase("Save log as…")  # A browser decides where downloads go.
	for title: String in buttons:
		_screen.add_button(_at("MenuPage"), title, buttons[title])


func _next_skin() -> void:
	_screen.use_skin((_screen.skin_index + 1) % _screen.skin_paths.size())
	_show_setting("Skin")


func _next_speed() -> void:
	var names: Array = _screen.SPEEDS.keys()
	_screen.speed = names[(names.find(_screen.speed) + 1) % names.size()]
	_show_setting("Speed")


# The buttons say what is set, so they are made again.
func _show_setting(name: String) -> void:
	open("menu")
	for button: Button in _at("MenuPage").get_children():
		if button.text.begins_with(name + ":"):
			button.grab_focus()


# A bad seed changes nothing.
func _start_again() -> void:
	var chosen: Variant = _at("SeedPage").chosen()
	if chosen == null:
		_at("Status").text = "The seed must be a whole number, such as 1."
		return
	close()
	_screen.restart(chosen)


func _leave() -> void:
	close()
	_screen.closed.emit()


func _at(name: String) -> Node:
	return _screen.get_node("%" + name)
