## Whole battles with many seeds: the same inputs always give the same log.
extends "res://tests/test_case.gd"

const Ai := preload("res://sim/ai.gd")
const ScriptPlayer := preload("res://sim/script_player.gd")

const BATTLES := 40


# The computer's chooser also plays the person's side, to reach varied endings.
func _auto_battle(pack: Dictionary, battle_seed: int) -> Battle:
	var battle := Battle.new(pack, battle_seed)
	# The turn limit is 8. The second condition keeps a broken one from looping for ever.
	while battle.result == null and battle.turn < 20:
		for unit in battle.units:
			if battle.result == null and unit.is_alive() and unit.faction == battle.current_faction().id:
				check(battle.act(Ai.choose(battle, unit)), "", "every chosen action is legal")
		_check_positions(battle)
		if battle.result == null:
			battle.act(end_phase())
	return battle


func _check_positions(battle: Battle) -> void:
	var taken := {}
	for unit in battle.units:
		if unit.is_alive():
			check(taken.has(unit.tile), false, "one unit on a tile")
			check(battle.board.terrain_at(unit.tile).cost != null, true, "nobody in a wall")
			taken[unit.tile] = true


func test_same_seed_same_log() -> void:
	var pack := reference_pack()
	var untouched := pack.duplicate(true)
	var logs := {}
	for battle_seed: int in BATTLES:
		var first := _auto_battle(pack, battle_seed)
		check(_auto_battle(pack, battle_seed).events, first.events, "seed %d" % battle_seed)
		check(events(first, "battle_end").size(), 1, "one ending")
		check(first.events[-1].event, "battle_end", "nothing after the end")
		logs[first.events.slice(1).hash()] = true
	check(pack, untouched, "the pack is never changed")
	check(logs.size() > BATTLES / 2, true, "seeds make a difference")


func test_scripts_repeat_in_any_order() -> void:
	var pack := reference_pack()
	var scripts: Array = read_kit("action-scripts.json")
	var first := {}
	for script: Dictionary in scripts:
		first[script.id] = ScriptPlayer.play(pack, script)
	scripts.reverse()
	for script: Dictionary in scripts:
		check(ScriptPlayer.play(pack, script), first[script.id], script.id)


func test_bad_scripts_are_refused() -> void:
	var pack := reference_pack()
	var good := {"id": "x", "seed": 1, "actions": [{"do": "end_phase"}]}
	check(ScriptPlayer.problem_with(pack, good), "", "good script")
	for change: Dictionary in [{"id": "../x"}, {"seed": 1.0}, {"actions": null}, {"actions": [{"do": "dance"}]}, {"actions": [{"do": "wait", "unit": "mage"}]}]:
		check(ScriptPlayer.problem_with(pack, good.merged(change, true)).is_empty(), false, "refuses %s" % change)
