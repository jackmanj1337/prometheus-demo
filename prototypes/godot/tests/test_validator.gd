extends "res://tests/test_case.gd"

const Format := preload("res://pack/format.gd")
const Validator := preload("res://pack/validator.gd")


## Problems as "code at", after `change` alters the reference battle.
func problems_after(change: Callable) -> Array:
	var pack := reference_pack()
	change.call(pack)
	return problems_in(pack)


func problems_in(pack: Variant) -> Array:
	var report := Validator.check(pack)
	return [report.opens] + report.problems.map(func(p: Dictionary) -> String: return "%s %s" % [p.code, p.at])


func test_every_broken_pack_gives_its_expected_problem() -> void:
	var expected: Dictionary = read_kit("broken-packs/expected.json")
	check(expected.size(), 14, "samples")
	for name: String in expected:
		var report := Validator.check(read_kit("broken-packs/" + name))
		check(report.opens, expected[name].opens_for_editing, name + " opens")
		check(report.problems, expected[name].problems, name + " problems")


func test_reference_battle_is_sound() -> void:
	check(problems_in(reference_pack()), [true], "no problems")


func test_version_comes_first() -> void:
	check(problems_in([]), [false, "wrong_type "], "not an object")
	check(problems_in({}), [false, "unknown_version /format_version"], "no version")
	for version: Variant in [2, 1.0, "1", true, null]:
		check(problems_after(func(p: Dictionary) -> void:
			p.format_version = version
			p.erase("units")), [false, "unknown_version /format_version"], "version %s" % [version])


func test_every_field_is_required_and_typed() -> void:
	_damage_fields(reference_pack(), [])


# Remove, then mistype, every field below `path`, and add one to every object.
func _damage_fields(sound: Dictionary, path: Array) -> void:
	var here: Variant = _at(sound, path)
	var is_map := path in [["terrain"], ["weapons"], ["objectives"]]
	if here is Dictionary and not is_map:
		var extra := sound.duplicate(true)
		_at(extra, path)["extra"] = 1
		check(problems_in(extra), [false, "unknown_field " + Format.location(path + ["extra"])], "extra field")
	for key: Variant in here if here is Dictionary else range(here.size()):
		var at := Format.location(path + [key])
		if at == "/format_version":
			continue
		if here is Dictionary and not is_map:
			var shorter := sound.duplicate(true)
			_at(shorter, path).erase(key)
			check(problems_in(shorter), [false, "missing_field " + at], "without " + at)
		var mistyped := sound.duplicate(true)
		_at(mistyped, path)[key] = 6.0
		# A pair is one value, so its location is the pair.
		var pair: bool = here is Array and here[0] is int
		check(problems_in(mistyped), [false, "wrong_type " + (Format.location(path) if pair else at)], "mistyped " + at)
		if here[key] is Dictionary or here[key] is Array:
			_damage_fields(sound, path + [key])


func _at(pack: Dictionary, path: Array) -> Variant:
	var here: Variant = pack
	for part: Variant in path:
		here = here[part]
	return here


func test_grid() -> void:
	check(problems_after(func(p: Dictionary) -> void: p.grid = []), [false, "uneven_grid /grid"], "no rows")
	check(problems_after(func(p: Dictionary) -> void: p.grid[0] = ""), [false, "uneven_grid /grid/0"], "empty row")
	check(problems_after(func(p: Dictionary) -> void: p.grid[2] = "...?...."), [false, "unknown_reference /grid/2"], "symbol")


func test_names() -> void:
	var cases := {
		"/units/3/faction": ["units", 3, "faction"],
		"/interactions/1/against": ["interactions", 1, "against"],
		"/weapons/bow/attack": ["weapons", "bow", "attack"],
		"/weapons/bow/defense": ["weapons", "bow", "defense"],
		"/factions/0/controller": ["factions", 0, "controller"],
		"/objectives/allies/victory/0/type": ["objectives", "allies", "victory", 0, "type"],
		"/objectives/allies/defeat/1/type": ["objectives", "allies", "defeat", 1, "type"],
	}
	for at: String in cases:
		var path: Array = cases[at]
		check(problems_after(func(p: Dictionary) -> void: _at(p, path.slice(0, -1))[path[-1]] = "nobody"),
				[false, "unknown_reference " + at], at)
	check(problems_after(func(p: Dictionary) -> void: p.objectives.nobody = {"victory": [], "defeat": []}),
			[false, "unknown_reference /objectives/nobody"], "alliance")
	check(problems_after(func(p: Dictionary) -> void: p.objectives.allies.victory[0] = {"type": "turn_limit", "turns": 8}),
			[false, "unknown_reference /objectives/allies/victory/0/type"], "a defeat rule cannot win")


func test_duplicate_faction() -> void:
	check(problems_after(func(p: Dictionary) -> void: p.factions.append(p.factions[0].duplicate())),
			[false, "duplicate_id /factions/2/id"], "faction")


func test_every_play_problem_is_reported() -> void:
	check(problems_after(func(p: Dictionary) -> void:
		p.units[0].can_seize = false
		p.units[1].tile = [-1, 0]
		p.units[2].tile = [2, 3]
		p.units[4].tile = [4, 4]
		p.units[5].tile = [4, 4]
		p.objectives.allies.victory.append({"type": "seize", "tile": [0, 8]})
		p.objectives.allies.defeat[0].unit = "nobody"), [true,
			"no_eligible_unit /objectives/allies/victory/0",
			"no_eligible_unit /objectives/allies/victory/1",
			"invalid_objective_tile /objectives/allies/victory/1/tile",
			"missing_protected_unit /objectives/allies/defeat/0/unit",
			"unit_outside_map /units/1/tile",
			"unit_on_wall /units/2/tile",
			"overlapping_units /units/4/tile",
			"overlapping_units /units/5/tile"], "all problems")


func test_only_the_persons_alliance_needs_an_objective() -> void:
	check(problems_after(func(p: Dictionary) -> void: p.objectives = {}),
			[true, "missing_objective /objectives/allies/victory"], "no objectives at all")
	check(problems_after(func(p: Dictionary) -> void: p.objectives.foes = {"victory": [], "defeat": []}),
			[true], "computer alliance")


func test_an_enemy_who_can_seize_does_not_count() -> void:
	check(problems_after(func(p: Dictionary) -> void:
		p.units[0].can_seize = false
		p.units[5].can_seize = true), [true, "no_eligible_unit /objectives/allies/victory/0"], "other alliance")


func test_checking_changes_nothing() -> void:
	var pack := reference_pack()
	Validator.check(pack)
	check(pack, reference_pack(), "pack")


func test_locations() -> void:
	check(Format.location(["terrain", "/", "a~b", 3]), "/terrain/~1/a~0b/3", "escaped")
