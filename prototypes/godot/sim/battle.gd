## One battle: its state, its rules and its event log. No graphics, no files.
##
## Create it from a pack and a seed, then call act() with each player action.
## Enemy phases run by themselves. The pack is never changed.
extends RefCounted

const Ai := preload("res://sim/ai.gd")
const Board := preload("res://sim/board.gd")
const Combat := preload("res://sim/combat.gd")
const Dice := preload("res://sim/dice.gd")
const Unit := preload("res://sim/unit.gd")

var board: Board
## Living and fallen units, in pack order.
var units: Array[Unit] = []
var turn := 1
## `alliance`, `outcome` and `reason`, or null while the battle continues.
var result: Variant = null
## The event list, in the form the specification's logs use.
var events: Array[Dictionary] = []
## Each unit's `id`, `tile` and `hp` before the first event, for showing the
## battle from its start. A computer faction may act before anyone sees it.
var opening: Array[Dictionary] = []

var _pack: Dictionary
var _dice: Dice
var _faction_index := 0
# Tiles each alliance has seized.
var _seized := {}


## Why this pack and setup cannot start, or "" if they can. Not full validation.
static func start_problem(pack: Dictionary, setup := {}) -> String:
	if not pack.factions.any(func(f: Dictionary) -> bool: return f.controller == "person"):
		return "no faction is controlled by a person"
	var unknown := setup.keys().filter(func(key: String) -> bool: return key not in ["turn", "remove", "units"])
	if unknown:
		return "unknown setup field %s" % unknown[0]
	var ids: Array = pack.units.map(func(unit: Dictionary) -> String: return unit.id)
	for id: Variant in setup.get("remove", []) + setup.get("units", {}).keys():
		if id not in ids:
			return "setup names unknown unit %s" % id
	for change: Dictionary in setup.get("units", {}).values():
		for key: String in change:
			if key not in ["tile", "hp", "mov"]:
				return "setup cannot change %s" % key
		if change.has("tile") and not Board.new(pack).contains(Vector2i(change.tile[0], change.tile[1])):
			return "setup puts a unit outside the map"
	return ""


## `setup` is a script's optional starting state. Check start_problem() first.
func _init(pack: Dictionary, battle_seed: int, setup := {}) -> void:
	_pack = pack
	board = Board.new(pack)
	_dice = Dice.new(battle_seed)
	turn = setup.get("turn", 1)

	var alliances := {}
	for faction: Dictionary in pack.factions:
		alliances[faction.id] = faction.alliance
	for data: Dictionary in pack.units:
		if data.id in setup.get("remove", []):
			continue
		var unit := Unit.new(data, alliances[data.faction], pack.weapons[data.weapon])
		var change: Dictionary = setup.get("units", {}).get(unit.id, {})
		if change.has("tile"):
			unit.tile = Vector2i(change.tile[0], change.tile[1])
		unit.hp = change.get("hp", unit.hp)
		unit.mov = change.get("mov", unit.mov)
		units.append(unit)
		opening.append({"id": unit.id, "tile": unit.tile, "hp": unit.hp})

	_log("battle_start", {"seed": battle_seed, "turn": turn})
	_play_until_person()


# --- Questions. None of these change the battle. ---

## The faction whose phase it is, as written in the pack.
func current_faction() -> Dictionary:
	return _pack.factions[_faction_index]


## The living unit with this ID, or null.
func unit_by_id(id: Variant) -> Unit:
	for unit in units:
		if unit.id == id and unit.is_alive():
			return unit
	return null


func hostiles_of(unit: Unit) -> Array[Unit]:
	return units.filter(func(other: Unit) -> bool:
		return other.is_alive() and other.is_hostile_to(unit))


## Every tile the unit may stop on, with its movement cost. Includes its own.
func reachable(unit: Unit) -> Dictionary:
	var hostile_tiles := {}
	for hostile in hostiles_of(unit):
		hostile_tiles[hostile.tile] = true
	var tiles := board.travel(unit.tile, unit.mov, hostile_tiles)
	for other in units:
		if other.is_alive() and other != unit and other.tile != unit.tile:
			tiles.erase(other.tile)
	return tiles


## The hostiles this unit could attack from `tile`, in pack order.
func targets_from(unit: Unit, tile: Vector2i) -> Array[Unit]:
	return hostiles_of(unit).filter(func(hostile: Unit) -> bool:
		return unit.reaches(Board.distance(tile, hostile.tile)))


func can_seize_at(unit: Unit, tile: Vector2i) -> bool:
	return unit.data.can_seize and tile in _seize_tiles(unit.alliance)


## The strikes to expect if `unit` attacks from `tile`. See Combat.exchange().
func forecast(unit: Unit, tile: Vector2i, target: Unit) -> Array[Dictionary]:
	return Combat.exchange(unit, tile, target, board, _pack.interactions)


## Why the action is illegal, or "" if it is legal.
func problem_with(action: Dictionary) -> String:
	if result != null:
		return "battle_over"
	if action.do == "end_phase":
		return ""
	var unit := unit_by_id(action.unit)
	if unit == null or unit.faction != current_faction().id:
		return "not_your_unit"
	if unit.acted:
		return "already_acted"
	if not reachable(unit).has(action.to):
		return "cannot_reach"
	if action.do == "attack" and unit_by_id(action.get("target")) not in targets_from(unit, action.to):
		return "invalid_target"
	if action.do == "seize" and not can_seize_at(unit, action.to):
		return "cannot_seize"
	return ""


# --- Commands ---

## Commit one action: `do` is "attack", "wait", "seize" or "end_phase". All but
## the last need `unit` and `to` (a Vector2i), and an attack needs `target`.
## Returns "" or the reason it was refused. A refused action changes nothing.
func act(action: Dictionary) -> String:
	var problem := problem_with(action)
	if problem.is_empty():
		if action.do == "end_phase":
			_end_phase()
			_play_until_person()
		else:
			_commit(action)
	return problem


# Start phases, and play the computer's, until a person must choose.
func _play_until_person() -> void:
	while result == null:
		for unit in units:
			unit.acted = false
		_log("phase_start", {"turn": turn, "faction": current_faction().id})
		if current_faction().controller == "person":
			return
		for unit in units:
			if unit.is_alive() and unit.faction == current_faction().id:
				_commit(Ai.choose(self, unit))
				if result != null:
					return
		_end_phase()


func _end_phase() -> void:
	var faction: String = current_faction().id
	_dice.begin("end_phase|%s" % faction)
	_dice.commit()
	_log("phase_end", {"turn": turn, "faction": faction})
	_faction_index += 1
	if _faction_index == _pack.factions.size():
		_faction_index = 0
		turn += 1
	_check_objectives()


func _commit(action: Dictionary) -> void:
	var unit := unit_by_id(action.unit)
	var from := unit.tile
	var to: Vector2i = action.to
	var target: Unit = unit_by_id(action.target) if action.do == "attack" else null
	unit.tile = to
	unit.acted = true
	_log("action", {
		"unit": unit.id,
		"from": [from.x, from.y],
		"to": [to.x, to.y],
		"do": action.do,
		"target": target.id if target else null,
	})
	_dice.begin("%s|%d,%d|%d,%d|%s|%s" % [unit.id, from.x, from.y, to.x, to.y, action.do, target.id if target else "-"])
	if target:
		_fight(unit, target)
	elif action.do == "seize":
		_seized.get_or_add(unit.alliance, {})[to] = true
		_log("seized", {"unit": unit.id, "tile": [to.x, to.y]})
	_dice.commit()
	if action.do != "wait":
		_check_objectives()


func _fight(attacker: Unit, defender: Unit) -> void:
	for strike in forecast(attacker, attacker.tile, defender):
		var struck: Unit = strike.defender
		var rolls := [_dice.draw(), _dice.draw()]
		var hit := Combat.hits(rolls[0], rolls[1], strike.hit_chance)
		var crit_roll: Variant = _dice.draw() if hit else null
		var crit: bool = hit and crit_roll < strike.crit_chance
		var damage: int = strike.damage if hit else 0
		if crit:
			damage *= Combat.CRITICAL_MULTIPLIER
		struck.hp = maxi(0, struck.hp - damage)
		_log("strike", {
			"attacker": strike.attacker.id,
			"defender": struck.id,
			"hit_chance": strike.hit_chance,
			"hit_rolls": rolls,
			"hit": hit,
			"crit_chance": strike.crit_chance,
			"crit_roll": crit_roll,
			"crit": crit,
			"damage": damage,
			"hp_left": struck.hp,
		})
		if not struck.is_alive():
			_log("defeated", {"unit": struck.id})
			return


# Any defeat rule is enough and is checked first. Every victory rule must be met.
func _check_objectives() -> void:
	# Faction order, because the order of fields in the pack file has no meaning.
	var alliances := []
	for faction: Dictionary in _pack.factions:
		if _pack.objectives.has(faction.alliance) and faction.alliance not in alliances:
			alliances.append(faction.alliance)
	for alliance: String in alliances:
		for rule: Dictionary in _pack.objectives[alliance].defeat:
			if _is_lost(rule):
				_finish(alliance, "defeat", rule.type)
				return
	for alliance: String in alliances:
		var goals := _seize_tiles(alliance)
		if goals and goals.all(func(tile: Vector2i) -> bool: return _seized.get(alliance, {}).has(tile)):
			_finish(alliance, "victory", "seize")
			return


func _is_lost(rule: Dictionary) -> bool:
	if rule.type == "turn_limit":
		return turn > rule.turns
	# A protected unit that a setup removed never fell, so it loses nothing.
	return units.any(func(unit: Unit) -> bool: return unit.id == rule.unit and not unit.is_alive())


func _seize_tiles(alliance: String) -> Array:
	var rules: Array = _pack.objectives.get(alliance, {}).get("victory", [])
	return rules.map(func(rule: Dictionary) -> Vector2i: return Vector2i(rule.tile[0], rule.tile[1]))


func _finish(alliance: String, outcome: String, reason: String) -> void:
	result = {"alliance": alliance, "outcome": outcome, "reason": reason}
	_log("battle_end", {"turn": turn, "alliance": alliance, "outcome": outcome, "reason": reason})


func _log(event: String, fields: Dictionary) -> void:
	var entry := {"event": event}
	entry.merge(fields)
	events.append(entry)
