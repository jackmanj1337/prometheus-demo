## The pack being edited: its edits, undo history, problems and file. No interface.
##
## It always holds a pack that could be saved and opened again. An edit or a file
## that would break that is refused and changes nothing. Problems that only block
## play are allowed, and listed in `problems`.
extends RefCounted

const Battle := preload("res://sim/battle.gd")
const Format := preload("res://pack/format.gd")
const JsonText := preload("res://io/json_text.gd")
const Validator := preload("res://pack/validator.gd")

## The pack, its history or its file changed.
signal changed

## Never change this directly. Use the edits below.
var pack: Dictionary
## The file it was opened from or last saved to.
var path := ""
var problems: Array = []

# Whole packs, newest last: {"label", "pack"}. They are small enough to copy.
var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _saved: Dictionary
var _gesture := ""


# --- Files. Each returns "" or a message for the author. ---

## Replace the pack with one from a file. A refused file leaves everything as it was.
func open(file: String) -> String:
	var reader := JsonText.read_file(file)
	if reader.error:
		return reader.error
	var report := Validator.check(reader.value)
	if not report.opens:
		return describe(report.problems[0])
	pack = reader.value
	path = file
	problems = report.problems
	_saved = pack
	_undo.clear()
	_redo.clear()
	_gesture = ""
	changed.emit()
	return ""


## Write to a second file and check it before replacing the old one.
func save(file: String) -> String:
	var draft := file + ".saving"
	var writer := FileAccess.open(draft, FileAccess.WRITE)
	if writer == null:
		return "Cannot write to %s." % file
	writer.store_string(JsonText.write(pack))
	writer.close()
	var reader := JsonText.read_file(draft)
	if reader.error or reader.value != pack or DirAccess.rename_absolute(draft, file) != OK:
		DirAccess.remove_absolute(draft)
		return "Could not save %s. The old file is unchanged." % file
	path = file
	_saved = pack
	# Later edits are a new step, so Undo can return to what was saved.
	_gesture = ""
	changed.emit()
	return ""


func has_unsaved_changes() -> bool:
	return pack != _saved


# --- Undo and redo ---

## What Undo would reverse, or "".
func undo_label() -> String:
	return _undo[-1].label if _undo else ""


func redo_label() -> String:
	return _redo[-1].label if _redo else ""


func undo() -> void:
	_step(_undo, _redo)


func redo() -> void:
	_step(_redo, _undo)


func _step(from: Array[Dictionary], to: Array[Dictionary]) -> void:
	if from.is_empty():
		return
	var entry: Dictionary = from.pop_back()
	to.append({"label": entry.label, "pack": pack})
	pack = entry.pack
	problems = Validator.check(pack).problems
	_gesture = ""
	changed.emit()


# --- Edits. Each is one undo step and returns "" or why it was refused. ---

## `change` alters the copy of the pack it receives. Edits that share a `gesture`,
## such as one stroke of the brush, undo together.
func edit(label: String, change: Callable, gesture := "") -> String:
	var draft := pack.duplicate(true)
	change.call(draft)
	if draft == pack:
		return ""
	var report := Validator.check(draft)
	if not report.opens:
		return describe(report.problems[0])
	if gesture.is_empty() or gesture != _gesture:
		_undo.append({"label": label, "pack": pack})
	_gesture = gesture
	_redo.clear()
	pack = draft
	problems = report.problems
	changed.emit()
	return ""


func set_value(at: Array, value: Variant) -> String:
	return edit("Change %s" % str(at[-1]).replace("_", " "), func(draft: Dictionary) -> void:
		_find(draft, at.slice(0, -1))[at[-1]] = value)


## Rules that protect the unit follow its new ID.
func rename_unit(index: int, id: String) -> String:
	var old: String = pack.units[index].id
	return edit("Change unit ID", func(draft: Dictionary) -> void:
		draft.units[index].id = id
		for objectives: Dictionary in draft.objectives.values():
			for rule: Dictionary in objectives.defeat:
				if rule.type == "protect" and rule.unit == old:
					rule.unit = id)


func paint(tile: Vector2i, symbol: String, gesture := "") -> String:
	return edit("Paint %s" % pack.terrain[symbol].id, func(draft: Dictionary) -> void:
		var row: String = draft.grid[tile.y]
		draft.grid[tile.y] = row.substr(0, tile.x) + symbol + row.substr(tile.x + 1),
		gesture)


func move_unit(index: int, tile: Vector2i) -> String:
	return edit("Move %s" % pack.units[index].name, func(draft: Dictionary) -> void:
		draft.units[index].tile = [tile.x, tile.y])


## Add a copy of the unit at `model` in the list, or a plain one if that is -1.
func add_unit(tile: Vector2i, model := -1) -> String:
	if pack.factions.is_empty() or pack.weapons.is_empty():
		return "A unit needs a faction and a weapon, and this pack lacks one."
	var unit: Dictionary = _plain_unit() if model < 0 else pack.units[model].duplicate(true)
	var ids := Format.names(pack, "unit")
	if unit.id in ids:
		var id := _without_number(unit.id, "_")
		var number := 2
		while "%s_%d" % [id, number] in ids:
			number += 1
		unit.id = "%s_%d" % [id, number]
		unit.name = "%s %d" % [_without_number(unit.name, " "), number]
	unit.tile = [tile.x, tile.y]
	return edit("Place %s" % unit.name, func(draft: Dictionary) -> void: draft.units.append(unit))


func remove_unit(index: int) -> String:
	return edit("Remove %s" % pack.units[index].name, func(draft: Dictionary) -> void:
		draft.units.remove_at(index))


## `list` is "victory" or "defeat". Creates the alliance's objectives if needed.
func add_rule(alliance: String, list: String, rule: Dictionary) -> String:
	return edit("Add %s rule" % rule.type.replace("_", " "), func(draft: Dictionary) -> void:
		draft.objectives.get_or_add(alliance, {"victory": [], "defeat": []})[list].append(rule.duplicate(true)))


func remove_rule(alliance: String, list: String, index: int) -> String:
	return edit("Remove objective rule", func(draft: Dictionary) -> void:
		draft.objectives[alliance][list].remove_at(index))


func move_objective(alliance: String, index: int, tile: Vector2i) -> String:
	return edit("Move objective", func(draft: Dictionary) -> void:
		draft.objectives[alliance].victory[index].tile = [tile.x, tile.y])


# --- Questions ---

## The value at a path such as ["units", 0, "hp"], or null.
func value_at(at: Array) -> Variant:
	return _find(pack, at)


## Why the battle cannot be played, one message each. Empty when it can.
func play_blockers() -> Array:
	if problems:
		return problems.map(describe)
	var other := Battle.start_problem(pack)
	return ["This battle cannot be played: %s." % other] if other else []


## The problems whose location is exactly `at`.
func problems_at(at: String) -> Array:
	return problems.filter(func(problem: Dictionary) -> bool: return problem.at == at)


static func describe(problem: Dictionary) -> String:
	return "%s (%s at %s)" % [Validator.MEANINGS[problem.code], problem.code, problem.at if problem.at else "/"]


static func _find(from: Dictionary, at: Array) -> Variant:
	var here: Variant = from
	for part: Variant in at:
		if here is Array and part >= here.size() or here is Dictionary and not here.has(part):
			return null
		here = here[part]
	return here


func _plain_unit() -> Dictionary:
	return {"id": "unit", "sprite": "unit", "name": "Unit", "faction": pack.factions[0].id, "tile": [0, 0], "hp": 20,
		"str": 5, "mag": 0, "def": 4, "res": 2, "skl": 5, "spd": 5, "luk": 2, "mov": 4,
		"weapon": pack.weapons.keys()[0], "can_seize": false}


# "blade_2" becomes "blade", so a copy of a copy is blade_3 and not blade_2_2.
static func _without_number(text: String, mark: String) -> String:
	var parts := text.rsplit(mark, true, 1)
	return parts[0] if parts.size() == 2 and parts[1].is_valid_int() else text
