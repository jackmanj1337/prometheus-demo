## Plays actions on a battle and keeps what the shared log form needs. The runner
## and the apps all use this, so their logs cannot differ.
extends RefCounted

const Battle := preload("res://sim/battle.gd")

var battle: Battle
var _rejected: Array[Dictionary] = []
var _count := 0


func _init(new_battle: Battle) -> void:
	battle = new_battle


## Like Battle.act(): returns "" or the reason the action was refused.
func act(action: Dictionary) -> String:
	var reason := battle.act(action)
	if reason:
		_rejected.append({"action": _count, "reason": reason})
	_count += 1
	return reason


## The finished or unfinished log, in the form of `expected/`.
func output() -> Dictionary:
	return {"rejected": _rejected, "result": battle.result, "log": battle.events}
