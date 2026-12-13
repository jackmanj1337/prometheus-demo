## What the player has picked so far: a unit, then a tile, then a target. Nothing
## here changes the battle. It only leads to an action the rules allow.
extends RefCounted

const Battle := preload("res://sim/battle.gd")
const Board := preload("res://sim/board.gd")
const Unit := preload("res://sim/unit.gd")

enum Stage {
	## No unit that can act is picked. `unit` may be one the player is looking at.
	UNIT,
	TILE,
	ACTION,
	## A target is picked and its forecast shows.
	FORECAST,
}

var battle: Battle
var unit: Unit
## Where the unit would act from, or null.
var to: Variant = null
var target: Unit


func _init(for_battle: Battle) -> void:
	battle = for_battle


func stage() -> Stage:
	if unit == null or not is_ready(unit):
		return Stage.UNIT
	if to == null:
		return Stage.TILE
	return Stage.ACTION if target == null else Stage.FORECAST


func is_ready(who: Unit) -> bool:
	return battle.result == null and who.is_alive() and not who.acted and who.faction == battle.current_faction().id


func ready_units() -> Array[Unit]:
	return battle.units.filter(is_ready)


func clear() -> void:
	unit = null
	to = null
	target = null


## The tile was clicked, tapped or chosen with a button.
func press(tile: Vector2i) -> void:
	var here := _unit_at(tile)
	if stage() >= Stage.ACTION and here in targets():
		target = here
		return
	if stage() >= Stage.TILE:
		if battle.reachable(unit).has(tile):
			to = tile
			target = null
			return
		# The unit must move first, so keep it picked.
		if stage() == Stage.TILE and here in possible_targets():
			return
	clear()
	unit = here


func pick_target(id: String) -> void:
	target = battle.unit_by_id(id)


## Take back the latest pick. Returns false if there was none.
func back() -> bool:
	if target:
		target = null
	elif to != null:
		to = null
	elif unit:
		unit = null
	else:
		return false
	return true


## Who the unit could attack from the picked tile.
func targets() -> Array[Unit]:
	return battle.targets_from(unit, to) if stage() >= Stage.ACTION else [] as Array[Unit]


## Who the unit could attack after some legal move.
func possible_targets() -> Array[Unit]:
	var found: Array[Unit] = []
	if unit:
		for tile: Vector2i in battle.reachable(unit):
			for hostile in battle.targets_from(unit, tile):
				if hostile not in found:
					found.append(hostile)
	return found


## Every tile the unit could strike after some legal move.
func danger() -> Array[Vector2i]:
	var found := {}
	var furthest: int = unit.weapon.range[1]
	for from: Vector2i in battle.reachable(unit):
		for y in range(-furthest, furthest + 1):
			for x in range(-furthest, furthest + 1):
				var tile := from + Vector2i(x, y)
				if battle.board.contains(tile) and unit.reaches(Board.distance(from, tile)):
					found[tile] = true
	return Array(found.keys(), TYPE_VECTOR2I, "", null)


func can_seize() -> bool:
	return stage() == Stage.ACTION and battle.can_seize_at(unit, to)


func wait_action() -> Dictionary:
	return {"unit": unit.id, "to": to, "do": "wait"}


func seize_action() -> Dictionary:
	return {"unit": unit.id, "to": to, "do": "seize"}


func attack_action() -> Dictionary:
	return {"unit": unit.id, "to": to, "do": "attack", "target": target.id}


func _unit_at(tile: Vector2i) -> Unit:
	for who in battle.units:
		# The picked unit already shows on its new tile, so its old one looks empty.
		if who.is_alive() and who.tile == tile and not (who == unit and to != null):
			return who
	return null
