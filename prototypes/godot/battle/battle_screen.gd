## Plays one battle with a mouse, a finger, a controller or a keyboard. The
## player app and the editor's preview both use it.
##
## It asks the simulation what is legal and changes it only through the recorder.
## `choice` holds what the player has picked, `playback` what the player has seen.
## The menu and other pages over the battle are in battle_pages.gd.
extends Control

const Battle := preload("res://sim/battle.gd")
const BattleBoard := preload("res://battle/battle_board.gd")
const BattleSkin := preload("res://view/skin.gd")
const Browser := preload("res://io/browser.gd")
const Choice := preload("res://battle/choice.gd")
const Controls := preload("res://battle/controls.gd")
const Format := preload("res://pack/format.gd")
const JsonText := preload("res://io/json_text.gd")
const Look := preload("res://view/look.gd")
const Narrator := preload("res://battle/narrator.gd")
const Pages := preload("res://battle/battle_pages.gd")
const Playback := preload("res://battle/playback.gd")
const Recorder := preload("res://sim/recorder.gd")
const ScriptPlayer := preload("res://sim/script_player.gd")
const Unit := preload("res://sim/unit.gd")

const REACHABLE := Color(0.05, 0.3, 1.0, 0.58)
const DANGER := Color(1.0, 0.4, 0.0, 0.42)
const STRIKE_AT := Color(1.0, 0.1, 0.15, 0.45)
const SPEEDS := {"Slow": 0.5, "Normal": 1.0, "Fast": 2.5, "Instant": INF}

signal closed
## A battle began, or an action was committed.
signal progressed

var recorder: Recorder
var choice: Choice
var playback: Playback
var speed := "Normal"
var battle_seed := 1
## Where "Save log" puts files.
var logs_folder := OS.get_user_data_dir().path_join("logs")
## What the button that leaves the battle says.
var leave_label := "Leave battle"
## What leaving does to an unfinished battle.
var leave_warning := "The battle is not kept. Save the log first if you want it."
## Skin files the menu steps through, and which one is in use.
var skin_paths: Array[String] = []
var skin_index := 0
## One line for each event worth telling.
var story: Array[String] = []

var _pack: Dictionary
var _setup := {}
var _skin: BattleSkin
var _narrator: Narrator
var _pages: Pages
var _watching := false
# Asking whether to end the turn while units can still act.
var _ending := false
var _device := "mouse"
# The last phase the player has seen begin.
var _seen := {}

@onready var _board: BattleBoard = %Board


func _ready() -> void:
	Controls.install()
	_pages = Pages.new(self)
	_board.chosen.connect(_on_tile_chosen)
	_board.cursor_moved.connect(_show_card)
	%EndTurn.pressed.connect(_ask_to_end_turn)
	%Menu.pressed.connect(_pages.open.bind("menu"))
	%LogDialog.file_selected.connect(save_log)
	resized.connect(_fit)


## Start a battle, or return to one after some `actions`, in the form that scripts
## use. Check that the pack can be played first.
func start(pack: Dictionary, skins: Array[String], skin := 0, with_seed := battle_seed, setup := {}, actions := []) -> void:
	_pack = pack.duplicate(true)
	_setup = setup.duplicate(true)
	skin_paths = skins.duplicate()
	_narrator = Narrator.new(_pack)
	_board.terrain = _pack.terrain
	_board.grid = _pack.grid
	_board.objectives = Format.objective_tiles(_pack)
	use_skin(skin)
	restart(with_seed, actions)
	_fit()


## All it takes to return to this point. Give the parts to start().
func so_far() -> Dictionary:
	return {"pack": _pack, "setup": _setup, "seed": battle_seed, "actions": recorder.actions}


func restart(with_seed: int, actions := []) -> void:
	battle_seed = with_seed
	recorder = Recorder.new(Battle.new(_pack, battle_seed, _setup))
	choice = Choice.new(recorder.battle)
	playback = Playback.new(recorder.battle)
	playback.began.connect(_on_event_began)
	story.clear()
	%Recent.clear()
	_ending = false
	for i in actions.size():
		if i == actions.size() - 1:
			# Show the last one again, as a reminder of where things were.
			playback.advance(Playback.ALL)
		recorder.act(ScriptPlayer.to_action(actions[i]))
	if choice.ready_units():
		_board.put_cursor(choice.ready_units()[0].tile)
	progressed.emit()
	_watch()


func save_log(path: String) -> void:
	if not path.get_extension():
		path += ".json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_say("Cannot write %s" % path)
		return
	file.store_string(JsonText.write(recorder.output()))
	_say("Saved the log as %s" % path)


## Save into the logs folder under a new name, so that nothing is replaced.
func save_log_quickly() -> void:
	if Browser.is_here():
		Browser.offer(_log_name() + ".json", JsonText.write(recorder.output()))
		_say("Downloaded the log as %s.json" % _log_name())
		return
	DirAccess.make_dir_recursive_absolute(logs_folder)
	var name_start := logs_folder.path_join(_log_name())
	var path := name_start + ".json"
	var number := 2
	while FileAccess.file_exists(path):
		path = "%s-%d.json" % [name_start, number]
		number += 1
	save_log(path)


func ask_where_to_save_log() -> void:
	%LogDialog.current_file = _log_name() + ".json"
	%LogDialog.popup_centered_ratio(0.7)


func _log_name() -> String:
	return "%s-seed-%d" % [str(_pack.id).validate_filename(), battle_seed]


func _say(text: String) -> void:
	if _pages.page:
		%Status.text = text
	else:
		%Message.text = text


func use_skin(index: int) -> void:
	var skin := BattleSkin.new()
	var problem := skin.open(skin_paths[index])
	if problem:
		_say(problem)
		return
	skin_index = index
	_skin = skin
	_board.skin = skin
	var missing := skin.messages(_pack)
	%Notice.text = "\n".join(missing) if missing else ""
	_board.queue_redraw()


## The events are still being shown, so nothing can be chosen yet.
func is_watching() -> bool:
	return _watching


## The battle has ended, and the player has seen how.
func is_over() -> bool:
	return recorder.battle.result != null and not _watching


func _own_objectives() -> Dictionary:
	for faction: Dictionary in _pack.factions:
		if faction.controller == "person":
			return _pack.objectives.get(faction.alliance, {})
	return {}


# --- Watching what happened ---

func _watch() -> void:
	_watching = true
	refresh()


func _process(delta: float) -> void:
	if not _watching or not is_visible_in_tree():
		return
	var rate: float = SPEEDS[speed]
	playback.advance(Playback.ALL if is_inf(rate) else delta * rate)
	if playback.is_playing():
		_show_board()
		return
	_watching = false
	var waiting := choice.ready_units()
	# A mouse already points at something. Other devices need a useful start.
	if waiting and _device != "mouse" and waiting.all(func(unit: Unit) -> bool: return unit.tile != _board.cursor):
		_board.put_cursor(waiting[0].tile)
	refresh()


func _on_event_began(event: Dictionary) -> void:
	if event.event == "phase_start":
		_seen = event
		_show_header()
	var line := _narrator.sentence(event)
	if line:
		%Message.text = line
		story.append(line if event.event in ["phase_start", "battle_end"] else "    " + line)
		%Recent.add_text(story[-1] + "\n")


# --- Input ---

func _input(event: InputEvent) -> void:
	if recorder == null or not is_visible_in_tree():
		return
	var device := Controls.device_of(event)
	if device and device != _device:
		_device = device
		_show_hint()
	if device in ["keyboard", "controller"] and get_viewport().gui_get_focus_owner() == null:
		_place_focus()
	if not _pages.page and _takes(event):
		get_viewport().set_input_as_handled()


# True if the event was meant for the battle as a whole, not for a tile or button.
func _takes(event: InputEvent) -> bool:
	var click: int = event.button_index if event is InputEventMouseButton and event.pressed else MOUSE_BUTTON_NONE
	if _watching:
		if click != MOUSE_BUTTON_LEFT and not Controls.is_press(event, "ui_accept") and not Controls.is_press(event, "ui_cancel"):
			return false
		playback.hurry()
	elif click == MOUSE_BUTTON_RIGHT or Controls.is_press(event, "ui_cancel"):
		_back()
	elif Controls.is_press(event, "battle_end_turn"):
		_ask_to_end_turn()
	elif Controls.is_press(event, "battle_menu"):
		_pages.open("menu")
	elif Controls.is_press(event, "battle_next"):
		_visit_unit(1)
	elif Controls.is_press(event, "battle_previous"):
		_visit_unit(-1)
	else:
		return false
	return true


# For the pages over the battle. A box being typed in gets its keys first.
func _unhandled_input(event: InputEvent) -> void:
	if recorder and _pages.page and is_visible_in_tree() and (Controls.is_press(event, "ui_cancel") or Controls.is_press(event, "battle_menu")):
		get_viewport().set_input_as_handled()
		_pages.back()


func _on_tile_chosen(tile: Vector2i) -> void:
	if _watching or recorder.battle.result != null:
		return
	_ending = false
	choice.press(tile)
	refresh()


func _back() -> void:
	if _ending:
		_ending = false
	elif choice.back() and choice.stage() == Choice.Stage.TILE:
		_board.put_cursor(choice.unit.tile)
	refresh()


func _visit_unit(step: int) -> void:
	var waiting := choice.ready_units()
	if waiting.is_empty():
		return
	var here := waiting.find(choice.unit if choice.unit else _unit_at(_board.cursor))
	choice.clear()
	_ending = false
	_board.put_cursor(waiting[posmod(here + step, waiting.size()) if here >= 0 else 0].tile)
	refresh()


func _ask_to_end_turn() -> void:
	if recorder.battle.result != null:
		return
	choice.clear()
	_ending = not choice.ready_units().is_empty()
	if _ending:
		refresh()
	else:
		_act({"do": "end_phase"})


func _pick_target(id: String) -> void:
	choice.pick_target(id)
	refresh()


func _act(action: Dictionary) -> void:
	_ending = false
	if action.do != "end_phase":
		playback.skip_move_of(action.unit)
	recorder.act(action)
	progressed.emit()
	choice.clear()
	_watch()


# --- Showing the state ---

func refresh() -> void:
	_show_header()
	_show_board()
	_show_card()
	_show_choices()
	_show_hint()
	_place_focus()


func _show_header() -> void:
	var limit := 0
	for rule: Dictionary in _own_objectives().get("defeat", []):
		if rule.type == "turn_limit":
			limit = rule.turns if limit == 0 else mini(limit, rule.turns)
	var turn: int = _seen.get("turn", recorder.battle.turn)
	var faction: String = _seen.get("faction", recorder.battle.current_faction().id)
	%Turn.text = "Turn %d of %d" % [turn, limit] if limit else "Turn %d" % turn
	%Phase.text = "Battle over" if is_over() else "%s phase" % faction.capitalize()
	%Phase.modulate = Look.QUIET if is_over() else _name_colour(faction)
	%Goal.text = _narrator.goals(_own_objectives())


func _name_colour(faction: String) -> Color:
	return _skin.team_colour(faction).lightened(0.5)


func _show_board() -> void:
	var event := playback.event
	_board.units.clear()
	for unit in recorder.battle.units:
		var shown: Dictionary = playback.shown[unit.id]
		var entry := {
			"tile": shown.tile,
			"position": playback.position_of(unit.id),
			"sprite": unit.data.sprite,
			"faction": unit.faction,
			"hp": shown.hp,
			"max_hp": unit.data.hp,
			"faded": shown.acted and unit.faction == _seen.get("faction") and unit.id not in [event.get("unit"), event.get("attacker")],
		}
		if unit == choice.unit and choice.to != null:
			entry.tile = choice.to
			entry.position = Vector2(choice.to)
		if event.get("event") == "strike" and unit.id in [event.attacker, event.defender]:
			_pose_strike(unit, entry)
		elif event.get("event") == "defeated" and event.unit == unit.id:
			entry.tint = Color(1, 1, 1, 1 - playback.progress)
			entry.erase("hp")
		elif shown.hp <= 0:
			continue
		_board.units.append(entry)
	_show_marks()
	_board.words = _words_for(event)
	_board.banner = _banner_for(event)
	_board.queue_redraw()


# The striker leans towards its target, and a struck unit flashes.
func _pose_strike(unit: Unit, entry: Dictionary) -> void:
	var event := playback.event
	if unit.id == event.attacker:
		var towards := Vector2(playback.shown[event.defender].tile - entry.tile).normalized()
		entry.position += towards * 0.35 * sin(PI * minf(1, playback.progress * 3))
	elif event.hit and playback.progress < 0.5 and int(playback.progress * 12) % 2 == 0:
		entry.tint = Color(1, 0.35, 0.35)


func _show_marks() -> void:
	var event := playback.event
	_board.tints = {}
	_board.reachable.clear()
	_board.targets.clear()
	_board.selected = null
	match event.get("event"):
		"action":
			if event.target:
				_board.targets.append(playback.shown[event.target].tile)
		"strike":
			_board.targets.append(playback.shown[event.defender].tile)
	if choice.unit == null or _watching or recorder.battle.result != null:
		return
	_board.selected = choice.to if choice.to != null else choice.unit.tile
	if choice.stage() == Choice.Stage.UNIT:
		for tile in choice.danger():
			_board.tints[tile] = DANGER
		return
	for tile: Vector2i in recorder.battle.reachable(choice.unit):
		_board.tints[tile] = REACHABLE
		if _unit_at(tile) == null:
			_board.reachable.append(tile)
	var marked := choice.possible_targets() if choice.to == null else choice.targets()
	if choice.target:
		marked = [choice.target]
	for target in marked:
		_board.targets.append(target.tile)
		_board.tints[target.tile] = STRIKE_AT


func _words_for(event: Dictionary) -> Dictionary:
	var words := {"progress": playback.progress, "colour": Color.WHITE}
	match event.get("event"):
		"strike":
			words.tile = playback.shown[event.defender].tile
			words.text = "MISS"
			if event.hit:
				words.text = "%s-%d" % ["CRITICAL " if event.crit else "", event.damage]
				words.colour = Look.FOCUS if event.crit else Look.BAD
		"defeated":
			words.tile = playback.shown[event.unit].tile
			words.text = "DEFEATED"
		"seized":
			words.tile = playback.shown[event.unit].tile
			words.text = "SEIZED"
			words.colour = Look.FOCUS
		_:
			return {}
	return words


func _banner_for(event: Dictionary) -> Dictionary:
	match event.get("event"):
		"phase_start":
			return {
				"text": "%s phase" % str(event.faction).capitalize(),
				"colour": _skin.team_colour(event.faction),
				"progress": playback.progress,
			}
		"battle_end":
			var colour := Look.FOCUS if event.outcome == "victory" else Look.BAD
			return {"text": str(event.outcome).to_upper(), "colour": colour, "progress": playback.progress}
	return {}


# The living unit that shows on this tile, or null.
func _unit_at(tile: Vector2i) -> Unit:
	for unit in recorder.battle.units:
		if unit.is_alive() and tile == (choice.to if unit == choice.unit and choice.to != null else unit.tile):
			return unit
	return null


func _show_card() -> void:
	var stage := choice.stage()
	%Card.visible = not _watching and not is_over() and not _ending and stage != Choice.Stage.FORECAST
	if not %Card.visible:
		return
	var unit := _unit_at(_board.cursor)
	if unit == null or stage == Choice.Stage.ACTION:
		unit = choice.unit
	%Name.text = unit.data.name if unit else "Nobody here"
	%Name.modulate = _name_colour(unit.faction) if unit else Look.QUIET
	%Health.text = "%d of %d HP" % [unit.hp, unit.data.hp] if unit else ""
	%Details.text = _details_of(unit) if unit else "\n"
	%Details.visible = stage != Choice.Stage.ACTION or not Look.is_small(size)
	var tile: Vector2i = choice.to if stage == Choice.Stage.ACTION else _board.cursor
	%Ground.text = _ground_at(tile)


func _ground_at(tile: Vector2i) -> String:
	var ground := recorder.battle.board.terrain_at(tile)
	var text := str(ground.id).capitalize()
	if tile in _board.objectives:
		text += ", objective"
	if ground.cost == null:
		return text + ": nobody can enter"
	return text + ": %d to enter, %+d dodge, %+d defence" % [ground.cost, ground.dodge, ground.defense]


func _details_of(unit: Unit) -> String:
	var near: int = unit.weapon.range[0]
	var far: int = unit.weapon.range[1]
	var traits := "%s, range %s, moves %d" % [unit.weapon.name, str(near) if near == far else "%d to %d" % [near, far], unit.mov]
	if unit.data.can_seize:
		traits += ", can seize"
	var stats := ["str", "mag", "def", "res", "skl", "spd", "luk"].map(func(stat: String) -> String: return "%s %d" % [stat.to_upper(), unit.data[stat]])
	return traits + "\n" + "  ".join(stats)


# The panel offers only what the rules allow now. On a small screen, whatever is
# not needed for the current choice makes room.
func _show_choices() -> void:
	empty(%Targets)
	empty(%Actions)
	var stage := choice.stage()
	var small := Look.is_small(size)
	var roomy: bool = not small and not %Layout.vertical
	var asking := not _watching and (_ending or is_over() or stage >= Choice.Stage.ACTION)
	%Forecast.visible = not _watching and stage == Choice.Stage.FORECAST
	%Footer.visible = not small or not asking
	%EndTurn.disabled = _watching or recorder.battle.result != null
	%Menu.disabled = _watching
	%Goal.visible = not small or not asking
	%Notice.visible = %Notice.text != "" and not _watching and (roomy or not asking and stage == Choice.Stage.UNIT)
	if _watching:
		pass
	elif is_over():
		%Message.text = _narrator.ending(recorder.battle.result)
		add_button(%Actions, "Save log", save_log_quickly)
		add_button(%Actions, "Play again", _pages.open.bind("restart"))
		add_button(%Actions, leave_label, closed.emit)
	elif _ending:
		%Message.text = "%s can still act. End the turn anyway?" % _list(choice.ready_units())
		add_button(%Actions, "End turn now", _act.bind({"do": "end_phase"}))
		add_button(%Actions, "Keep playing", _back)
	else:
		%Message.text = _advice()
		if stage == Choice.Stage.ACTION:
			for target in choice.targets():
				add_button(%Targets, "Attack %s…" % target.data.name, _pick_target.bind(target.id))
			if choice.can_seize():
				add_button(%Targets, "Seize", _act.bind(choice.action("seize")))
			add_button(%Actions, "Wait here", _act.bind(choice.action("wait")))
			add_button(%Actions, "Cancel move", _back)
		elif stage == Choice.Stage.FORECAST:
			_show_forecast()
			add_button(%Actions, "Attack!", _act.bind(choice.action("attack")))
			add_button(%Actions, "Back", _back)
	%Scroll.visible = %Targets.get_child_count() > 0
	%Recent.visible = not %Scroll.visible
	%Recent.modulate.a = 0.0 if small and not _watching else 1.0


func _advice() -> String:
	var unit := choice.unit
	match choice.stage():
		Choice.Stage.TILE:
			var corners := " Red corners: it could attack." if choice.possible_targets() else ""
			return "Choose a blue tile for %s, or its own to stay.%s" % [unit.data.name, corners]
		Choice.Stage.ACTION:
			return "Choose what %s does here. You can still cancel the move." % unit.data.name
		Choice.Stage.FORECAST:
			return "Attack %s?" % choice.target.data.name
	if unit and unit.faction == recorder.battle.current_faction().id:
		return "%s has already acted." % unit.data.name
	if unit:
		return "Orange tiles: %s could strike there." % unit.data.name
	var waiting := choice.ready_units()
	return "Choose a unit. %s can act." % _list(waiting) if waiting else "Everyone has acted. End the turn."


func _list(units: Array[Unit]) -> String:
	var names: Array = units.map(func(unit: Unit) -> String: return unit.data.name)
	if names.size() < 2:
		return "".join(names)
	return "%s and %s" % [", ".join(names.slice(0, -1)), names[-1]]


func _show_forecast() -> void:
	empty(%Numbers)
	var pair: Array[Unit] = [choice.unit, choice.target]
	var strikes := recorder.battle.forecast(choice.unit, choice.to, choice.target)
	var columns := pair.map(func(unit: Unit) -> Array:
		var own := strikes.filter(func(strike: Dictionary) -> bool: return strike.attacker == unit)
		var health := "%d of %d" % [unit.hp, unit.data.hp]
		if own.is_empty():
			return [unit.data.name, health, "–", "–", "–"]
		var times := " × %d" % own.size() if own.size() > 1 else ""
		return [unit.data.name, health, str(own[0].damage) + times, "%d%%" % own[0].hit_chance, "%d%%" % own[0].crit_chance])
	for row in 5:
		_add_number(["", "Health", "Damage", "Hit", "Critical"][row], Look.QUIET)
		for side in 2:
			_add_number(columns[side][row], _name_colour(pair[side].faction) if row == 0 else Color.WHITE)
	%Order.text = "Order: %s." % ", ".join(strikes.map(func(strike: Dictionary) -> String: return strike.attacker.data.name))
	if strikes.all(func(strike: Dictionary) -> bool: return strike.attacker == choice.unit):
		%Order.text += " %s cannot strike back." % choice.target.data.name


func _add_number(text: String, colour: Color) -> void:
	var label := Label.new()
	label.text = text
	label.modulate = colour
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	%Numbers.add_child(label)


func _show_hint() -> void:
	%Hint.text = "Press or tap to hurry." if _watching else Controls.HINTS[_device]
	%Hint.visible = not Look.is_small(size) or %Footer.visible


func empty(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


func add_button(parent: Node, title: String, action: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	# Deferred, because most actions replace the buttons, including this one.
	button.pressed.connect(action, CONNECT_DEFERRED)
	parent.add_child(button)


# Keys and controllers act on whatever has the focus, so it must always be on the
# thing the player should use next: the map, or the first button.
func _place_focus() -> void:
	if not is_visible_in_tree():
		return
	%Layout.focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED if _pages.page else FOCUS_BEHAVIOR_INHERITED
	var on_map := not _watching and not _ending and not is_over() and choice.stage() <= Choice.Stage.TILE
	_board.focus_mode = FOCUS_ALL if on_map else FOCUS_NONE
	if _pages.page:
		_pages.place_focus()
	elif on_map:
		_board.grab_focus()
	elif not _watching:
		focus_first_button([%Targets, %Actions])


func focus_first_button(places: Array[Control]) -> void:
	for place in places:
		if place.is_visible_in_tree() and place.get_child_count() > 0:
			(place.get_child(0) as Control).grab_focus()
			return


# --- Size ---

func _fit() -> void:
	if recorder == null or size.x <= 0 or size.y <= 0:
		return
	var font_size := Look.font_size_for(size)
	if theme == null or theme.default_font_size != font_size:
		theme = Look.theme(font_size)
		%Background.color = Look.BACKGROUND
		for label: Label in [%Turn, %Phase, %Title]:
			label.add_theme_font_size_override("font_size", int(font_size * 1.3))
		for label: Label in [%Name, %Health, %Message]:
			label.add_theme_font_size_override("font_size", int(font_size * 1.15))
		for label: Label in [%Goal, %Hint, %Ground, %Details]:
			label.modulate = Look.QUIET
		%Notice.modulate = Look.WARNING
	# The map takes the space it can fill, and the panel takes the rest.
	var tiles := Vector2(_board.size_in_tiles())
	%Layout.vertical = size.y > size.x
	if %Layout.vertical:
		_board.custom_minimum_size = Vector2(0, minf(size.x * tiles.y / tiles.x, size.y * 0.55))
	else:
		_board.custom_minimum_size = Vector2(minf(size.y * tiles.x / tiles.y, size.x * 0.64), 0)
	%Panel.custom_minimum_size.x = minf(size.x * 0.95, font_size * 34)
	%TextPage.custom_minimum_size.y = size.y * 0.55
	refresh()
