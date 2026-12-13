extends "res://tests/test_case.gd"

const Format := preload("res://pack/format.gd")
const WorkingCopy := preload("res://editor/working_copy.gd")

# Deletes itself and its contents when the test ends.
var _temporary := DirAccess.create_temp("prometheus")
var folder := _temporary.get_current_dir()


func opened(name := "reference-battle.json") -> WorkingCopy:
	var copy := WorkingCopy.new()
	check(copy.open(kit.path_join(name)), "", "opens " + name)
	return copy


## Make one edit, then check that it alters exactly `at`, and undo and redo it.
func check_edit(label: String, at: Array, expected: Variant, change: Callable) -> void:
	var copy := opened()
	var before := copy.pack
	check(change.call(copy), "", label)
	var after := copy.pack
	var wanted := reference_pack()
	var place: Variant = wanted
	for part: Variant in at.slice(0, -1):
		place = place[part]
	place[at[-1]] = expected
	check(after, wanted, label + " changes only its target")
	copy.undo()
	check(copy.pack, before, label + " undone")
	check(copy.has_unsaved_changes(), false, label + " undone leaves nothing to save")
	copy.redo()
	check(copy.pack, after, label + " redone")


func test_each_edit_undoes_and_redoes() -> void:
	check_edit("paint", ["grid", 1], ".F#.....", func(c: WorkingCopy) -> String: return c.paint(Vector2i(2, 1), "#"))
	check_edit("paint first column", ["grid", 0], "F.......", func(c: WorkingCopy) -> String: return c.paint(Vector2i(0, 0), "F"))
	check_edit("paint last column", ["grid", 7], ".......F", func(c: WorkingCopy) -> String: return c.paint(Vector2i(7, 7), "F"))
	check_edit("move", ["units", 3, "tile"], [5, 5], func(c: WorkingCopy) -> String: return c.move_unit(3, Vector2i(5, 5)))
	check_edit("property", ["units", 3, "hp"], 9, func(c: WorkingCopy) -> String: return c.set_value(["units", 3, "hp"], 9))
	check_edit("impassable", ["terrain", "F", "cost"], null, func(c: WorkingCopy) -> String: return c.set_value(["terrain", "F", "cost"], null))
	check_edit("objective", ["objectives", "allies", "victory", 0, "tile"], [2, 2],
			func(c: WorkingCopy) -> String: return c.move_objective("allies", 0, Vector2i(2, 2)))
	var units: Array = reference_pack().units
	units.remove_at(1)
	check_edit("remove", ["units"], units, func(c: WorkingCopy) -> String: return c.remove_unit(1))
	units = reference_pack().units
	var placed: Dictionary = units[1].duplicate()
	placed.merge({"id": "blade_2", "name": "Blade 2", "tile": [3, 3]}, true)
	check_edit("place", ["units"], units + [placed], func(c: WorkingCopy) -> String: return c.add_unit(Vector2i(3, 3), 1))


func test_undo_and_redo_update_the_problems() -> void:
	var copy := opened()
	copy.move_unit(0, Vector2i(2, 3))
	check(copy.problems, [{"code": "unit_on_wall", "at": "/units/0/tile"}], "on a wall")
	copy.undo()
	check(copy.problems, [], "undone")
	copy.redo()
	check(copy.problems.size(), 1, "redone")


func test_a_stroke_is_one_step() -> void:
	var copy := opened()
	for x in 3:
		copy.paint(Vector2i(x, 0), "F", "stroke 1")
	copy.paint(Vector2i(3, 0), "F", "stroke 2")
	check(copy.pack.grid[0], "FFFF....", "painted")
	copy.undo()
	check(copy.pack.grid[0], "FFF.....", "second stroke undone")
	copy.undo()
	check(copy.pack.grid[0], "........", "first stroke undone")
	check(copy.undo_label(), "", "nothing left")


func test_a_new_edit_drops_redo() -> void:
	var copy := opened()
	copy.set_value(["name"], "One")
	copy.undo()
	copy.set_value(["name"], "One")
	check(copy.redo_label(), "", "nothing to redo")
	copy.set_value(["name"], "One")
	copy.undo()
	check(copy.undo_label(), "", "an edit that changes nothing is not a step")


func test_edits_that_could_not_be_reopened_are_refused() -> void:
	var copy := opened()
	check(copy.rename_unit(1, "captain").contains("duplicate_id"), true, "duplicate ID")
	check(copy.set_value(["units", 0, "weapon"], "spoon").contains("unknown_reference"), true, "unknown weapon")
	check(copy.pack, reference_pack(), "pack")
	check(copy.undo_label(), "", "no step")


func test_renaming_keeps_protection() -> void:
	var copy := opened()
	check(copy.rename_unit(0, "leader"), "", "rename")
	check(copy.problems, [], "still protected")
	check(copy.pack.objectives.allies.defeat[0].unit, "leader", "rule")


func test_copies_get_unused_names() -> void:
	var copy := opened()
	copy.add_unit(Vector2i(3, 0), 0)
	copy.add_unit(Vector2i(4, 0), 6)
	check(Format.names(copy.pack, "unit").slice(6), ["captain_2", "captain_3"], "IDs")
	check(copy.pack.units[7].name, "Captain 3", "name")


func test_place_into_an_empty_pack() -> void:
	var copy := opened()
	for i in 6:
		copy.remove_unit(0)
	check(copy.add_unit(Vector2i(0, 0)), "", "placed")
	check(copy.pack.units.size(), 1, "units")


func test_a_refused_file_changes_nothing() -> void:
	var copy := opened()
	copy.set_value(["name"], "Mine")
	var before := copy.pack
	var expected: Dictionary = read_kit("broken-packs/expected.json")
	for name: String in expected:
		if not expected[name].opens_for_editing:
			var problem: Dictionary = expected[name].problems[0]
			check(copy.open(kit.path_join("broken-packs/" + name)).contains("%s at %s" % [problem.code, problem.at]), true, name)
	check(copy.open(kit.path_join("specification.md")).is_empty(), false, "not JSON")
	check(copy.open(kit.path_join("nowhere.json")).is_empty(), false, "no such file")
	check(copy.pack, before, "pack")
	check(copy.undo_label(), "Change name", "history")


func test_save_and_reopen() -> void:
	var expected: Dictionary = read_kit("broken-packs/expected.json")
	var names := expected.keys().filter(func(name: String) -> bool: return expected[name].opens_for_editing)
	for name: String in names.map(func(name: String) -> String: return "broken-packs/" + name) + ["reference-battle.json"]:
		var copy := opened(name)
		copy.set_value(["name"], "Changed \"é\"\t")
		var file := folder.path_join("saved.json")
		check(copy.save(file), "", "saves " + name)
		check(copy.has_unsaved_changes(), false, "saved")
		var again := WorkingCopy.new()
		check(again.open(file), "", "reopens " + name)
		check(again.pack, copy.pack, "same meaning")
		check(again.problems, copy.problems, "same problems")
	check(DirAccess.get_files_at(folder), PackedStringArray(["saved.json"]), "no leftovers")


func test_a_failed_save_keeps_the_changes() -> void:
	var copy := opened()
	copy.set_value(["name"], "Mine")
	check(copy.save(folder.path_join("no/such/folder.json")).is_empty(), false, "refused")
	check(copy.has_unsaved_changes(), true, "still unsaved")
	check(copy.path, kit.path_join("reference-battle.json"), "path")


func test_a_pack_nobody_can_play_is_blocked() -> void:
	var copy := opened()
	copy.set_value(["factions", 0, "controller"], "ai")
	check(copy.problems, [], "the format allows it")
	check(copy.play_blockers().size(), 1, "but play does not")
