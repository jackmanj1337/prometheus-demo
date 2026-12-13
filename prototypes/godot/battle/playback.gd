## Shows a battle's events one at a time. The simulation settles a whole enemy
## phase at once, so this keeps its own idea of where everyone is and how much
## health they have, and catches up at a speed a person can follow.
extends RefCounted

const Battle := preload("res://sim/battle.gd")

## How long each event shows, in seconds.
const SECONDS := {
	"battle_start": 0.0,
	"phase_start": 1.1,
	"action": 0.5,
	"strike": 1.1,
	"defeated": 1.0,
	"seized": 1.0,
	"phase_end": 0.0,
	"battle_end": 1.8,
}
const SECONDS_PER_TILE := 0.13
const ALL := INF

signal began(event: Dictionary)

## Unit ID to its `tile`, `hp` and `acted`. Fallen units stay, with 0 health.
var shown := {}
## The event showing now, or an empty one.
var event := {}
## How far through it, from 0 to 1.
var progress := 0.0
## The tiles of the move showing now, or none.
var path: Array[Vector2i] = []

var _battle: Battle
var _factions := {}
var _next := 0
var _elapsed := 0.0
# A player's own unit has already been shown on its new tile.
var _moved_already := ""


func _init(battle: Battle) -> void:
	_battle = battle
	for unit in battle.opening:
		shown[unit.id] = {"tile": unit.tile, "hp": unit.hp, "acted": false}
	for unit in battle.units:
		_factions[unit.id] = unit.alliance


func is_playing() -> bool:
	return not event.is_empty() or _next < _battle.events.size()


func skip_move_of(unit: String) -> void:
	_moved_already = unit


## Move on by some seconds. ALL shows everything that is left at once.
func advance(seconds: float) -> void:
	while is_playing():
		if event.is_empty():
			_begin(_battle.events[_next])
			_next += 1
		var left := _length() - _elapsed
		if seconds < left:
			_elapsed += seconds
			progress = _elapsed / _length()
			return
		seconds -= left
		_finish()


## Finish the event showing now, for a player who has seen enough of it.
func hurry() -> void:
	if not event.is_empty():
		_finish()


## Where a unit is now, in tiles. Between two tiles while it walks.
func position_of(id: String) -> Vector2:
	if event.get("event") != "action" or event.unit != id or path.size() < 2:
		return shown[id].tile
	var walked := minf(_elapsed / SECONDS_PER_TILE, path.size() - 1)
	var index := mini(int(walked), path.size() - 2)
	return Vector2(path[index]).lerp(Vector2(path[index + 1]), walked - index)


func _length() -> float:
	return SECONDS[event.event] + maxi(0, path.size() - 1) * SECONDS_PER_TILE


func _begin(next: Dictionary) -> void:
	event = next
	progress = 0
	_elapsed = 0
	path = []
	match event.event:
		"phase_start":
			for unit: Dictionary in shown.values():
				unit.acted = false
		"action":
			if event.unit != _moved_already:
				path = _battle.board.route(_tile(event.from), _tile(event.to), _hostile_tiles(event.unit))
			_moved_already = ""
			shown[event.unit].tile = _tile(event.to)
			shown[event.unit].acted = true
		"strike":
			shown[event.defender].hp = event.hp_left
	began.emit(event)


func _finish() -> void:
	event = {}
	progress = 0
	_elapsed = 0
	path = []


func _hostile_tiles(id: String) -> Dictionary:
	var tiles := {}
	for other: String in shown:
		if shown[other].hp > 0 and _factions[other] != _factions[id]:
			tiles[shown[other].tile] = true
	return tiles


static func _tile(pair: Array) -> Vector2i:
	return Vector2i(pair[0], pair[1])
