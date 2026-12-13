## The terrain grid: what each tile is and what it costs to travel.
extends RefCounted

const STEPS: Array[Vector2i] = [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]
const NO_LIMIT := 0x7fffffff

var size: Vector2i
var _rows: Array
var _terrain: Dictionary


func _init(pack: Dictionary) -> void:
	_rows = pack.grid
	_terrain = pack.terrain
	size = Vector2i(_rows[0].length(), _rows.size())


static func distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


func contains(tile: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, size).has_point(tile)


func terrain_at(tile: Vector2i) -> Dictionary:
	return _terrain[_rows[tile.y][tile.x]]


## Lowest movement cost from `start` to every tile within `limit`. The start
## costs 0. Tiles in `blocked` cannot be entered.
func travel(start: Vector2i, limit := NO_LIMIT, blocked := {}) -> Dictionary:
	var costs := {start: 0}
	var by_cost := {0: [start]}
	while not by_cost.is_empty():
		var cost: int = by_cost.keys().min()
		var tiles: Array = by_cost[cost]
		by_cost.erase(cost)
		for tile: Vector2i in tiles:
			if costs[tile] < cost:
				continue
			for step in STEPS:
				var next := tile + step
				if not contains(next) or blocked.has(next):
					continue
				var entry: Variant = terrain_at(next).cost
				if entry == null:
					continue
				# A negative cost would let a unit gain movement for ever.
				var total: int = cost + maxi(0, entry)
				if total > limit:
					continue
				if total < costs.get(next, NO_LIMIT):
					costs[next] = total
					by_cost.get_or_add(total, []).append(next)
	return costs
