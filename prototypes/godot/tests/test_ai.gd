## How a computer-controlled unit chooses, on small maps where the answer is plain.
extends "res://tests/test_case.gd"

const Ai := preload("res://sim/ai.gd")


# The choice of `id` on this map, with the reference units placed at `tiles`.
func _choice(grid: Array, tiles: Dictionary, id: String, mov := 4) -> Dictionary:
	var pack := reference_pack()
	pack.grid = grid
	for unit: Dictionary in pack.units:
		unit.mov = mov
	var battle := battle_with(tiles, 1, pack)
	return Ai.choose(battle, battle.unit_by_id(id))


func test_target_is_nearest_on_foot() -> void:
	# Blade is 2 away as the crow flies but costs 6 to walk to. Captain costs 4.
	var choice := _choice([".#......", ".#......", "........"],
			{"lancer": [0, 0], "blade": [2, 0], "captain": [2, 2]}, "lancer", 1)
	check(choice, wait("lancer", 0, 1), "walks towards the Captain")


func test_target_ignores_units_in_the_way() -> void:
	# Archer fills the only gap. Blade beyond it (cost 3) still beats Captain (cost 4).
	var choice := _choice(["........", "#.######", "........"],
			{"lancer": [1, 0], "archer": [1, 1], "blade": [2, 2], "captain": [5, 0]}, "lancer", 0)
	check(choice, wait("lancer", 1, 0), "stays put")
	choice = _choice(["........", "#.######", "........"],
			{"lancer": [1, 0], "archer": [1, 1], "blade": [2, 2], "captain": [5, 0]}, "lancer", 1)
	# From 1,0 Blade is 3 away, from 2,0 it is 2. Towards Captain would also be 2,0, so
	# the next case tells them apart.
	check(choice, wait("lancer", 2, 0), "nearest reachable tile to Blade")
	choice = _choice(["........", "#.######", "........"],
			{"lancer": [1, 0], "archer": [1, 1], "blade": [0, 2], "captain": [5, 0]}, "lancer", 1)
	check(choice, wait("lancer", 0, 0), "towards Blade, away from the Captain")


func test_walled_off_hostiles_are_ignored() -> void:
	var tiles := {"lancer": [3, 0], "blade": [1, 0], "captain": [7, 0]}
	check(_choice(["..#....."], tiles, "lancer", 1), wait("lancer", 4, 0), "walks to the Captain")


func test_grid_distance_when_all_are_walled_off() -> void:
	var tiles := {"lancer": [4, 0], "blade": [1, 0], "captain": [7, 0]}
	check(_choice(["..#...#."], tiles, "lancer", 1), wait("lancer", 5, 0), "a tie goes to the Captain, listed first")
	tiles = {"lancer": [4, 0], "blade": [0, 0], "captain": [7, 0]}
	check(_choice(["..#...#."], tiles, "lancer", 1), wait("lancer", 5, 0), "nearest by grid distance")


func test_ties_between_targets_go_to_the_first_listed() -> void:
	# Captain is listed before Blade.
	var tiles := {"lancer": [3, 0], "blade": [0, 0], "captain": [6, 0]}
	check(_choice(["........"], tiles, "lancer", 1), wait("lancer", 4, 0), "towards the Captain")


func test_tied_tiles_go_to_the_lowest_row_then_column() -> void:
	var grid := ["........", "........", "........", "........"]
	check(_choice(grid, {"lancer": [0, 0], "captain": [2, 2]}, "lancer"),
			attack("lancer", 2, 1, "captain"), "row 1 before row 2")
	check(_choice(grid, {"archer": [2, 3], "captain": [2, 0]}, "archer", 3),
			attack("archer", 1, 1, "captain"), "column 1 before column 3")


func test_attacks_the_nearest_in_range_from_the_chosen_tile() -> void:
	# The Mage's tome reaches 1 to 2. Lancer is the target and is nearer than Archer.
	var choice := _choice(["........"], {"mage": [2, 0], "archer": [0, 0], "lancer": [3, 0]}, "mage", 0)
	check(choice, attack("mage", 2, 0, "lancer"), "nearest first")


func test_waits_in_place_with_no_hostiles() -> void:
	check(_choice(["........"], {"lancer": [3, 0]}, "lancer"), wait("lancer", 3, 0), "waits")
