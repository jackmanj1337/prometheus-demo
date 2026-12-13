## Shared helpers. A test is any method whose name starts with "test_".
extends RefCounted

const Battle := preload("res://sim/battle.gd")
const JsonText := preload("res://io/json_text.gd")
const Unit := preload("res://sim/unit.gd")

var failures: Array[String] = []
## The shared milestone-0 folder.
var kit := ProjectSettings.globalize_path("res://").path_join("../../milestone-0").simplify_path()


## Runs after each test. Override it to clean up.
func tidy() -> void:
	pass


func check(actual: Variant, expected: Variant, label: String) -> void:
	if typeof(actual) != typeof(expected) or actual != expected:
		failures.append("%s: expected %s, got %s" % [label, expected, actual])


func read_kit(name: String) -> Variant:
	var reader := JsonText.read_file(kit.path_join(name))
	check(reader.error, "", name)
	return reader.value


func reference_pack() -> Dictionary:
	return read_kit("reference-battle.json")


## The reference battle with some units moved to `tiles`, and the rest removed.
func battle_with(tiles: Dictionary, battle_seed := 1, pack := reference_pack()) -> Battle:
	var setup := {"remove": [], "units": {}}
	for unit: Dictionary in pack.units:
		if tiles.has(unit.id):
			setup.units[unit.id] = {"tile": tiles[unit.id]}
		else:
			setup.remove.append(unit.id)
	return Battle.new(pack, battle_seed, setup)


func forecast(battle: Battle, attacker: String, defender: String) -> Array[Dictionary]:
	var unit := battle.unit_by_id(attacker)
	return battle.forecast(unit, unit.tile, battle.unit_by_id(defender))


## Strikes as [attacker, hit chance, damage, crit chance], easy to read in a test.
func summary(strikes: Array[Dictionary]) -> Array:
	return strikes.map(func(s: Dictionary) -> Array: return [s.attacker.id, s.hit_chance, s.damage, s.crit_chance])


func events(battle: Battle, kind: String) -> Array:
	return battle.events.filter(func(event: Dictionary) -> bool: return event.event == kind)


func wait(unit: String, x: int, y: int) -> Dictionary:
	return {"unit": unit, "to": Vector2i(x, y), "do": "wait"}


func attack(unit: String, x: int, y: int, target: String) -> Dictionary:
	return {"unit": unit, "to": Vector2i(x, y), "do": "attack", "target": target}


func seize(unit: String, x: int, y: int) -> Dictionary:
	return {"unit": unit, "to": Vector2i(x, y), "do": "seize"}


func end_phase() -> Dictionary:
	return {"do": "end_phase"}
