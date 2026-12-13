## The specification's worked combat checks, then rules they do not reach.
## Numbers come from the specification's table or were worked out by hand.
extends "res://tests/test_case.gd"

const Combat := preload("res://sim/combat.gd")


func test_captain_attacks_lancer() -> void:
	var battle := battle_with({"captain": [0, 4], "lancer": [0, 5]})
	check(summary(forecast(battle, "captain", "lancer")),
			[["captain", 86, 7, 2], ["lancer", 72, 6, 0]], "strikes")


func test_captain_attacks_keep_guard() -> void:
	var battle := battle_with({"captain": [6, 2], "keep_guard": [6, 1]})
	check(summary(forecast(battle, "captain", "keep_guard")),
			[["captain", 93, 4, 3], ["keep_guard", 69, 7, 0], ["captain", 93, 4, 3]], "strikes")


func test_keep_guard_in_forest() -> void:
	var battle := battle_with({"captain": [1, 2], "keep_guard": [1, 1]})
	check(summary(forecast(battle, "captain", "keep_guard"))[0], ["captain", 78, 3, 3], "first strike")


func test_mage_attacks_keep_guard_at_range_two() -> void:
	var battle := battle_with({"mage": [6, 3], "keep_guard": [6, 1]})
	check(summary(forecast(battle, "mage", "keep_guard")), [["mage", 97, 9, 3]], "no counter")


func test_lancer_attacks_blade() -> void:
	var battle := battle_with({"lancer": [0, 5], "blade": [0, 4]})
	check(summary(forecast(battle, "lancer", "blade")),
			[["lancer", 82, 9, 0], ["blade", 86, 4, 7]], "strikes")


func test_hit_boundary() -> void:
	check(Combat.hits(71, 72, 72), true, "71 and 72 against 72")
	check(Combat.hits(71, 73, 72), false, "71 and 73 against 72")
	check(Combat.hits(0, 0, 0), false, "nothing hits a chance of 0")
	check(Combat.hits(99, 99, 100), true, "everything hits a chance of 100")


func test_defender_can_earn_the_follow_up() -> void:
	# Captain's Battle Speed leads Keep Guard's by 5.
	var battle := battle_with({"captain": [6, 2], "keep_guard": [6, 1]})
	check(forecast(battle, "keep_guard", "captain").map(func(s: Dictionary) -> String: return s.attacker.id),
			["keep_guard", "captain", "captain"], "order")


func test_no_follow_up_without_reach() -> void:
	# Blade leads the Archer by 8 - 5 = 3, so speed it up. The sword cannot reach 2 tiles.
	var pack := reference_pack()
	pack.units[1].spd = 20
	var battle := battle_with({"blade": [0, 4], "archer": [0, 2]}, 1, pack)
	check(forecast(battle, "archer", "blade").size(), 1, "archer's strike alone")


func test_bow_cannot_counter_when_adjacent() -> void:
	var battle := battle_with({"captain": [0, 4], "archer": [0, 3]})
	check(summary(forecast(battle, "captain", "archer")), [["captain", 86, 8, 2]], "no counter")


func test_heavy_weapon_slows_a_weak_unit() -> void:
	var battle := battle_with({"mage": [0, 4], "captain": [0, 3]})
	check(battle.unit_by_id("mage").battle_speed(), 5, "6 - max(0, 2 - 1)")
	check(battle.unit_by_id("captain").battle_speed(), 7, "strength above weight gives nothing extra")
	var lancer := battle_with({"lancer": [0, 4], "mage": [0, 3]})
	check(summary(forecast(lancer, "lancer", "mage"))[0], ["lancer", 77, 9, 0], "a slowed unit also dodges less")


func test_chances_clamp_and_damage_stops_at_zero() -> void:
	var pack := reference_pack()
	pack.weapons.lance.hit = 500
	pack.weapons.lance.crit = 500
	pack.weapons.sword.hit = -500
	pack.weapons.sword.might = 0
	pack.units[1].luk = 90
	pack.units[3].def = 50
	var battle := battle_with({"lancer": [0, 5], "blade": [0, 4]}, 1, pack)
	var strikes := summary(forecast(battle, "lancer", "blade"))
	check(strikes[0].slice(1), [100, 9, 100], "high chances")
	check(strikes[1].slice(1, 3), [0, 0], "low chance and damage")


func test_forecast_matches_the_fight() -> void:
	var battle := battle_with({"captain": [4, 6], "keep_guard": [4, 4]}, 1)
	var captain := battle.unit_by_id("captain")
	var before := battle.events.duplicate(true)
	# From the forest at 4,5 the counter is weaker: hit 69 - 15, damage 7 - 1.
	var expected := battle.forecast(captain, Vector2i(4, 5), battle.unit_by_id("keep_guard"))
	check(summary(expected)[1], ["keep_guard", 54, 6, 0], "counter into forest")
	check([battle.events, captain.tile], [before, Vector2i(4, 6)], "a forecast changes nothing")
	check(battle.act(attack("captain", 4, 5, "keep_guard")), "", "attack")
	var fought := events(battle, "strike")
	check(fought.size(), 3, "strikes")
	for i: int in fought.size():
		check([fought[i].attacker, fought[i].hit_chance, fought[i].crit_chance],
				[expected[i].attacker.id, expected[i].hit_chance, expected[i].crit_chance], "strike %d" % i)
