extends "res://tests/test_case.gd"

const Dice := preload("res://sim/dice.gd")


func test_shared_vectors() -> void:
	var vectors: Dictionary = read_kit("dice-vectors.json")
	var dice := Dice.new(vectors.seed)
	check(dice.history, vectors.history_start, "starting history")
	dice.begin(vectors.record)
	var draws := []
	for _i: int in vectors.draws.size():
		draws.append(dice.draw())
	check(draws, vectors.draws, "draws")
	dice.commit()
	check(dice.history, vectors.history_after, "history after the action")


func test_draws_repeat_until_committed() -> void:
	var dice := Dice.new(3)
	dice.begin("a")
	var first := [dice.draw(), dice.draw(), dice.draw()]
	dice.begin("a")
	check([dice.draw(), dice.draw(), dice.draw()], first, "same record, same draws")
