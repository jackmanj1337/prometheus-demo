## Decides one computer-controlled unit's action. Reads the battle, never changes it.
extends RefCounted

const Board := preload("res://sim/board.gd")
const Unit := preload("res://sim/unit.gd")


## `battle` is a Battle. It is untyped because Battle also refers to this file.
static func choose(battle: RefCounted, unit: Unit) -> Dictionary:
	var target := _target(battle, unit)
	if target == null:
		return {"unit": unit.id, "to": unit.tile, "do": "wait"}

	var tiles: Array = battle.reachable(unit).keys()
	var attack_tiles := tiles.filter(func(tile: Vector2i) -> bool:
		return not battle.targets_from(unit, tile).is_empty())
	var to := _closest(attack_tiles if attack_tiles else tiles, target.tile)

	var victim: Unit = null
	for hostile: Unit in battle.targets_from(unit, to):
		if victim == null or Board.distance(to, hostile.tile) < Board.distance(to, victim.tile):
			victim = hostile
	if victim == null:
		return {"unit": unit.id, "to": to, "do": "wait"}
	return {"unit": unit.id, "to": to, "do": "attack", "target": victim.id}


## The hostile that is cheapest to walk to, ignoring every unit in the way.
## Hostiles behind walls count only when all are, and then by grid distance.
static func _target(battle: RefCounted, unit: Unit) -> Unit:
	var hostiles: Array[Unit] = battle.hostiles_of(unit)
	var costs: Dictionary = battle.board.travel(unit.tile)
	var cut_off := not hostiles.any(func(hostile: Unit) -> bool: return costs.has(hostile.tile))
	var best: Unit = null
	var best_cost := 0
	for hostile in hostiles:
		if not cut_off and not costs.has(hostile.tile):
			continue
		var cost: int = Board.distance(unit.tile, hostile.tile) if cut_off else costs[hostile.tile]
		if best == null or cost < best_cost:
			best = hostile
			best_cost = cost
	return best


## The tile nearest `goal` by grid distance, then the lowest row, then column.
static func _closest(tiles: Array, goal: Vector2i) -> Vector2i:
	var best: Vector2i = tiles[0]
	for tile: Vector2i in tiles:
		if _rank(tile, goal) < _rank(best, goal):
			best = tile
	return best


static func _rank(tile: Vector2i, goal: Vector2i) -> Vector3i:
	return Vector3i(Board.distance(tile, goal), tile.y, tile.x)
