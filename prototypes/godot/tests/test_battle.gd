## Movement, phases, objectives and refusals.
extends "res://tests/test_case.gd"


func test_forest_costs_two_and_walls_block() -> void:
	var battle := battle_with({"captain": [3, 4]})
	var tiles := battle.reachable(battle.unit_by_id("captain"))
	check(tiles[Vector2i(3, 4)], 0, "own tile")
	check(tiles[Vector2i(4, 5)], 3, "forest")
	check(tiles.has(Vector2i(3, 3)), false, "wall")
	check(tiles.has(Vector2i(3, 2)), false, "too far round the wall")


func test_units_pass_allies_but_not_enemies() -> void:
	# Along the bottom row: Mage at 0,7 with Blade or Lancer next to it at 1,7 and 0,6.
	var pack := reference_pack()
	pack.units[2].mov = 2
	var allies := battle_with({"mage": [0, 7], "blade": [1, 7], "captain": [0, 6]}, 1, pack)
	var tiles := allies.reachable(allies.unit_by_id("mage"))
	check(tiles.has(Vector2i(2, 7)), true, "passes an ally")
	check(tiles.has(Vector2i(1, 7)), false, "cannot stop on an ally")
	var enemies := battle_with({"mage": [0, 7], "lancer": [1, 7], "archer": [0, 6]}, 1, pack)
	check(enemies.reachable(enemies.unit_by_id("mage")), {Vector2i(0, 7): 0}, "boxed in by enemies")


func test_refusal_order() -> void:
	var battle := battle_with({"captain": [0, 4], "blade": [0, 5], "lancer": [7, 7]})
	check(battle.act(attack("lancer", 0, 0, "nobody")), "not_your_unit", "enemy unit")
	check(battle.act(attack("nobody", 0, 0, "lancer")), "not_your_unit", "unknown unit")
	check(battle.act(attack("captain", 7, 0, "nobody")), "cannot_reach", "before the target")
	check(battle.act(attack("captain", 0, 4, "blade")), "invalid_target", "ally")
	check(battle.act(attack("captain", 0, 4, "lancer")), "invalid_target", "out of range")
	check(battle.act({"unit": "captain", "to": Vector2i(0, 4), "do": "attack"}), "invalid_target", "no target")
	check(battle.act(seize("captain", 0, 4)), "cannot_seize", "not an objective")
	check(battle.act(wait("captain", 0, 5)), "cannot_reach", "occupied")
	check(events(battle, "action").size(), 0, "nothing happened")
	check(battle.act(wait("captain", 0, 4)), "", "a refused unit can still act")
	check(battle.act(attack("captain", 7, 0, "nobody")), "already_acted", "before the distance")


func test_refusal_does_not_change_the_dice() -> void:
	var plain := battle_with({"captain": [0, 4], "lancer": [0, 3]}, 5)
	var refused := battle_with({"captain": [0, 4], "lancer": [0, 3]}, 5)
	refused.act(seize("captain", 0, 4))
	for battle: Battle in [plain, refused]:
		battle.act(attack("captain", 0, 4, "lancer"))
	check(refused.events, plain.events, "same fight")


func test_nothing_follows_the_end() -> void:
	var battle := battle_with({"captain": [5, 1], "lancer": [0, 0]})
	check(battle.act(seize("captain", 6, 1)), "", "seize")
	check(battle.result, {"alliance": "allies", "outcome": "victory", "reason": "seize"}, "result")
	var count := battle.events.size()
	check(battle.act(end_phase()), "battle_over", "end phase")
	check(battle.act(wait("lancer", 0, 0)), "battle_over", "before every other reason")
	check(battle.events.size(), count, "no more events")


func test_every_seize_rule_is_needed() -> void:
	var pack := reference_pack()
	pack.objectives.allies.victory.append({"type": "seize", "tile": [5, 1]})
	var battle := battle_with({"captain": [5, 1]}, 1, pack)
	battle.act(seize("captain", 6, 1))
	check(battle.result, null, "one of two")
	battle.act(end_phase())
	battle.act(seize("captain", 5, 1))
	check(battle.result.outcome, "victory", "both")


func test_no_victory_rule_means_no_victory() -> void:
	var pack := reference_pack()
	pack.objectives.allies.victory.clear()
	var battle := battle_with({"captain": [0, 4], "lancer": [0, 3]}, 1, pack)
	battle.act(attack("captain", 0, 4, "lancer"))
	check(battle.result, null, "still playing")


func test_turns_and_phases() -> void:
	var battle := battle_with({"captain": [0, 0]})
	battle.act(wait("captain", 0, 0))
	battle.act(end_phase())
	check(battle.turn, 2, "turn rises after the last faction")
	check(battle.events.slice(3).map(func(e: Dictionary) -> Array: return [e.event, e.turn, e.faction]), [
		["phase_end", 1, "player"], ["phase_start", 1, "enemy"], ["phase_end", 1, "enemy"], ["phase_start", 2, "player"],
	], "phases")
	check(battle.act(wait("captain", 1, 0)), "", "ready again")
	for _i: int in 7:
		battle.act(end_phase())
	check(battle.result, {"alliance": "allies", "outcome": "defeat", "reason": "turn_limit"}, "result")
	check([battle.events[-1].event, battle.events[-1].turn, battle.events[-2].event], ["battle_end", 9, "phase_end"], "ending")


func test_exchange_stops_when_a_unit_falls() -> void:
	var pack := reference_pack()
	pack.weapons.lance.hit = 500
	pack.units[0].hp = 1
	var battle := battle_with({"captain": [6, 2], "keep_guard": [6, 1]}, 1, pack)
	battle.act(attack("captain", 6, 2, "keep_guard"))
	check(battle.events.slice(2).map(func(e: Dictionary) -> String: return e.event),
			["action", "strike", "strike", "defeated", "battle_end"], "no follow-up after the counter kills")
	check(battle.events[-1].reason, "protect", "reason")


func test_losing_an_unprotected_unit_is_not_defeat() -> void:
	var pack := reference_pack()
	pack.weapons.lance.hit = 500
	pack.units[1].hp = 1
	var battle := battle_with({"captain": [0, 0], "blade": [0, 4], "lancer": [0, 3]}, 1, pack)
	battle.act(end_phase())
	check(events(battle, "defeated"), [{"event": "defeated", "unit": "blade"}], "blade falls")
	check(battle.result, null, "still playing")
	check(battle.act(wait("blade", 0, 4)), "not_your_unit", "a fallen unit cannot act")


func test_factions_in_one_alliance_are_friends() -> void:
	var pack := reference_pack()
	pack.factions.insert(1, {"id": "guests", "alliance": "allies", "controller": "person"})
	pack.units[1].faction = "guests"
	var battle := battle_with({"captain": [0, 4], "blade": [0, 5], "lancer": [7, 7]}, 1, pack)
	check(battle.act(wait("blade", 0, 5)), "not_your_unit", "not this faction's phase")
	check(battle.act(attack("captain", 0, 4, "blade")), "invalid_target", "not hostile")
	battle.act(end_phase())
	check([battle.current_faction().id, battle.turn], ["guests", 1], "next faction, same turn")
	check(battle.act(wait("blade", 0, 5)), "", "now it can act")


func test_setup_problems() -> void:
	var pack := reference_pack()
	check(Battle.start_problem(pack, {"turn": 2, "units": {"blade": {"hp": 1, "mov": 0}}}), "", "valid")
	for setup: Dictionary in [{"turns": 1}, {"remove": ["nobody"]}, {"units": {"blade": {"str": 9}}}, {"units": {"blade": {"tile": [8, 0]}}}]:
		check(Battle.start_problem(pack, setup).is_empty(), false, "refuses %s" % setup)
	pack.factions[0].controller = "ai"
	check(Battle.start_problem(pack).is_empty(), false, "nobody to play")
