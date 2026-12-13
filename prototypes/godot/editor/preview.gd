## A plain screen for playing the edited battle. It plays a copy of the pack
## through the shared simulation, so nothing here can change the author's work.
extends HBoxContainer

const Battle := preload("res://sim/battle.gd")
const BoardView := preload("res://view/board_view.gd")
const JsonText := preload("res://io/json_text.gd")
const Recorder := preload("res://sim/recorder.gd")
const Skin := preload("res://view/skin.gd")
const Unit := preload("res://sim/unit.gd")

const REACHABLE := Color(0.2, 0.5, 1.0, 0.35)
const ATTACKABLE := Color(1.0, 0.2, 0.2, 0.45)

signal closed

var recorder: Recorder

var _pack: Dictionary
var _unit: Unit
# Where the chosen unit would act from. Nothing is committed until an action is.
var _to: Variant = null
var _shown_events := 0

@onready var _board: BoardView = %Board


func _ready() -> void:
	_board.pressed.connect(_on_tile_pressed)
	%Back.pressed.connect(closed.emit)
	%Reset.pressed.connect(restart)
	%Seed.text_submitted.connect(func(_text: String) -> void: restart())
	%EndTurn.pressed.connect(func() -> void: _act({"do": "end_phase"}))
	%SaveLog.pressed.connect(_ask_where_to_save_log)
	%LogDialog.file_selected.connect(save_log)


func start(pack: Dictionary, skin: Skin) -> void:
	_pack = pack.duplicate(true)
	_board.skin = skin
	_board.terrain = _pack.terrain
	_board.grid = _pack.grid
	%Notice.text = "\n".join(skin.messages(_pack))
	if _seed_typed() == null:
		%Seed.text = "1"
	restart()


## Start from the beginning with the seed in the box. A bad seed changes nothing.
func restart() -> void:
	var battle_seed: Variant = _seed_typed()
	if battle_seed == null:
		%Info.text = "The seed must be a whole number, such as 1."
		return
	recorder = Recorder.new(Battle.new(_pack, battle_seed))
	%Events.clear()
	_shown_events = 0
	_choose(null)


func save_log(path: String) -> void:
	if not path.get_extension():
		path += ".json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		%Info.text = "Cannot write %s." % path
		return
	file.store_string(JsonText.write(recorder.output()))
	%Info.text = "Saved the log as %s." % path.get_file()


func _ask_where_to_save_log() -> void:
	# The battle's own seed, because the box may have changed since it began.
	%LogDialog.current_file = "%s-seed-%d.json" % [str(_pack.id).validate_filename(), recorder.battle.events[0].seed]
	%LogDialog.popup_centered_ratio(0.7)


# The whole number in the seed box, or null. Refuses numbers too large to keep.
func _seed_typed() -> Variant:
	var text: String = %Seed.text.strip_edges()
	return text.to_int() if str(text.to_int()) == text else null


func _act(action: Dictionary) -> void:
	recorder.act(action)
	_choose(null)


func _choose(unit: Unit, to: Variant = null) -> void:
	_unit = unit
	_to = to
	_refresh()


func _on_tile_pressed(tile: Vector2i) -> void:
	var battle := recorder.battle
	if battle.result != null:
		return
	if _unit and _is_ready(_unit) and battle.reachable(_unit).has(tile):
		_choose(_unit, tile)
		return
	for unit in battle.units:
		if unit.is_alive() and unit.tile == tile:
			_choose(unit)
			return
	_choose(null)


func _is_ready(unit: Unit) -> bool:
	return unit.faction == recorder.battle.current_faction().id and not unit.acted


func _refresh() -> void:
	var battle := recorder.battle
	%EndTurn.disabled = battle.result != null
	if battle.result:
		%Phase.text = "%s for %s (%s)" % [str(battle.result.outcome).capitalize(), battle.result.alliance, str(battle.result.reason).replace("_", " ")]
		%Info.text = "The battle is over."
	else:
		%Phase.text = "Turn %d, %s phase" % [battle.turn, battle.current_faction().id]
		%Info.text = _advice()
	_show_board()
	_show_actions()
	_show_events()


func _advice() -> String:
	if _unit == null:
		return "Choose one of your units."
	var details := "%s: %d of %d HP, %s. " % [_unit.data.name, _unit.hp, _unit.data.hp, _unit.weapon.name]
	if not _is_ready(_unit):
		return details + ("Already acted." if _unit.faction == recorder.battle.current_faction().id else "Not your unit.")
	if _to == null:
		return details + "Choose a blue tile, or its own tile to stay."
	return details + "Choose an action."


func _show_board() -> void:
	var battle := recorder.battle
	_board.units.clear()
	for unit in battle.units:
		if unit.is_alive():
			_board.units.append({
				"tile": _to if unit == _unit and _to != null else unit.tile,
				"sprite": unit.data.sprite,
				"faction": unit.faction,
				"hp": unit.hp,
				"max_hp": unit.data.hp,
				"faded": unit.acted and unit.faction == battle.current_faction().id,
			})
	_board.objectives = objective_tiles(_pack)
	_board.tints = {}
	_board.selected = null
	if _unit and battle.result == null:
		_board.selected = _to if _to != null else _unit.tile
		if _is_ready(_unit):
			for tile: Vector2i in battle.reachable(_unit):
				_board.tints[tile] = REACHABLE
			if _to != null:
				for target in battle.targets_from(_unit, _to):
					_board.tints[target.tile] = ATTACKABLE
	_board.queue_redraw()


static func objective_tiles(pack: Dictionary) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for objectives: Dictionary in pack.objectives.values():
		for rule: Dictionary in objectives.victory:
			tiles.append(Vector2i(rule.tile[0], rule.tile[1]))
	return tiles


func _show_actions() -> void:
	for child in %Actions.get_children():
		%Actions.remove_child(child)
		child.queue_free()
	if _to == null or recorder.battle.result != null:
		return
	for target in recorder.battle.targets_from(_unit, _to):
		_add_button("Attack %s" % target.data.name, _act.bind({"unit": _unit.id, "to": _to, "do": "attack", "target": target.id}))
		var forecast := Label.new()
		forecast.text = "\n".join(recorder.battle.forecast(_unit, _to, target).map(func(strike: Dictionary) -> String:
			return "    %s: %d%% to hit, %d damage, %d%% critical" % [strike.attacker.data.name, strike.hit_chance, strike.damage, strike.crit_chance]))
		%Actions.add_child(forecast)
	if recorder.battle.can_seize_at(_unit, _to):
		_add_button("Seize", _act.bind({"unit": _unit.id, "to": _to, "do": "seize"}))
	_add_button("Wait", _act.bind({"unit": _unit.id, "to": _to, "do": "wait"}))
	_add_button("Cancel move", _choose.bind(_unit))


func _add_button(title: String, action: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.pressed.connect(action)
	%Actions.add_child(button)


func _show_events() -> void:
	var events := recorder.battle.events
	for event in events.slice(_shown_events):
		var line := _sentence(event)
		if line:
			%Events.add_text(line + "\n")
	_shown_events = events.size()


func _sentence(event: Dictionary) -> String:
	match event.event:
		"phase_start":
			return "\nTurn %d, %s phase" % [event.turn, event.faction]
		"action":
			var move := "stays" if event.from == event.to else "moves to %d,%d" % event.to
			var deed := ""
			match event.do:
				"attack":
					deed = "attacks %s" % _name(event.target)
				"wait":
					deed = "waits"
				"seize":
					deed = "seizes the objective"
			return "%s %s and %s." % [_name(event.unit), move, deed]
		"strike":
			if not event.hit:
				return "    %s misses %s." % [_name(event.attacker), _name(event.defender)]
			return "    %s hits %s%s: %d damage, %d HP left." % [_name(event.attacker), _name(event.defender),
				" critically" if event.crit else "", event.damage, event.hp_left]
		"defeated":
			return "    %s falls." % _name(event.unit)
		"battle_end":
			return "\n%s for %s." % [str(event.outcome).capitalize(), event.alliance]
	return ""


func _name(id: String) -> String:
	for unit in recorder.battle.units:
		if unit.id == id:
			return unit.data.name
	return id
