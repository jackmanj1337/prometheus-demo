## Plays one action script and returns the log in the form of `expected/`.
extends RefCounted

const Battle := preload("res://sim/battle.gd")


## Why this script cannot be played, or "" if it can.
static func problem_with(pack: Dictionary, script: Variant) -> String:
	if script is not Dictionary:
		return "a script must be an object"
	if script.get("id") is not String or not script.id.is_valid_filename():
		return "the id cannot be used as a file name"
	if script.get("seed") is not int:
		return "the seed must be a whole number"
	if script.get("actions") is not Array:
		return "the actions must be a list"
	for action: Variant in script.actions:
		if action is not Dictionary or action.get("do") not in ["attack", "wait", "seize", "end_phase"]:
			return "unknown action %s" % action
		if action.do != "end_phase" and (action.get("unit") is not String or not _is_tile(action.get("to"))):
			return "an action needs a unit and a tile: %s" % action
	return Battle.start_problem(pack, script.get("setup", {}))


## Check problem_with() first.
static func play(pack: Dictionary, script: Dictionary) -> Dictionary:
	var battle := Battle.new(pack, script.seed, script.get("setup", {}))
	var rejected := []
	for i: int in script.actions.size():
		var action: Dictionary = script.actions[i].duplicate()
		if action.has("to"):
			action.to = Vector2i(action.to[0], action.to[1])
		var reason := battle.act(action)
		if reason:
			rejected.append({"action": i, "reason": reason})
	return {"rejected": rejected, "result": battle.result, "log": battle.events}


static func _is_tile(value: Variant) -> bool:
	return value is Array and value.size() == 2 and value.all(func(n: Variant) -> bool: return n is int)
