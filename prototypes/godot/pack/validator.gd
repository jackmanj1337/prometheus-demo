## Checks a pack against the format and the play rules. No interface, no files.
##
## check() returns `opens` and `problems`, a list of {"code", "at"}. A pack that
## does not open lists only the first problem. One that opens lists everything
## that blocks play.
extends RefCounted

const Format := preload("res://pack/format.gd")

const MEANINGS := {
	"unknown_version": "This pack uses a format version that is not supported.",
	"unknown_field": "This field is not part of the pack format.",
	"missing_field": "This field is required.",
	"wrong_type": "This field holds the wrong kind of value.",
	"uneven_grid": "Every map row must have the same length, and none may be empty.",
	"unknown_reference": "Nothing in the pack has this name.",
	"duplicate_id": "Another entry already uses this ID.",
	"missing_objective": "The player's alliance needs a way to win. Add a seize rule.",
	"no_eligible_unit": "No unit in this alliance can seize. Tick \"Can seize\" for one.",
	"invalid_objective_tile": "The objective is on a wall or off the map. Move it.",
	"missing_protected_unit": "This protected unit is not in the pack. Choose another or remove the rule.",
	"unit_outside_map": "This unit is off the map. Move it onto the map.",
	"unit_on_wall": "This unit is on a wall. Move it or paint the tile.",
	"overlapping_units": "Another unit is already on this tile. Move one of them.",
}

var _problems: Array[Dictionary] = []
# Names to look up once the structure is known to be sound: [text, options kind or list, path].
var _names: Array[Array] = []


static func check(pack: Variant) -> Dictionary:
	var validator: RefCounted = new()
	for step: Callable in [validator._check_version, validator._check_structure, validator._check_grid, validator._check_names, validator._check_ids]:
		step.call(pack)
		if validator._problems:
			return {"opens": false, "problems": validator._problems.slice(0, 1)}
	validator._check_play(pack)
	return {"opens": true, "problems": validator._problems}


func _report(code: String, path: Array) -> void:
	_problems.append({"code": code, "at": Format.location(path)})


# --- Problems that stop a pack opening ---

func _check_version(pack: Variant) -> void:
	if pack is not Dictionary:
		_report("wrong_type", [])
		return
	var version: Variant = pack.get("format_version")
	if version is not int or version != Format.VERSION:
		_report("unknown_version", ["format_version"])


func _check_structure(pack: Dictionary) -> void:
	_check_value(pack, Format.PACK, [])


func _check_value(value: Variant, spec: Dictionary, path: Array) -> void:
	var right_type := false
	match spec.is:
		"text", "reference", "choice":
			right_type = value is String
		"number":
			right_type = value is int or (value == null and spec.has("or_null"))
		"flag":
			right_type = value is bool
		"pair":
			right_type = value is Array and value.size() == 2 and value.all(func(n: Variant) -> bool: return n is int)
		"list":
			right_type = value is Array
		"map", "object", "rule":
			right_type = value is Dictionary
	if not right_type:
		_report("wrong_type", path)
		return

	match spec.is:
		"reference":
			if not spec.get("may_be_missing", false):
				_names.append([value, spec.to, path])
		"choice":
			_names.append([value, spec.of, path])
		"list":
			for i: int in value.size():
				_check_value(value[i], spec.of, path + [i])
		"map":
			for key: String in value:
				if spec.has("keys"):
					_names.append([key, spec.keys, path + [key]])
				_check_value(value[key], spec.of, path + [key])
		"object":
			_check_fields(value, spec.fields, path)
		"rule":
			_check_rule(value, spec, path)


func _check_fields(value: Dictionary, fields: Dictionary, path: Array) -> void:
	for key: String in value:
		if not fields.has(key):
			_report("unknown_field", path + [key])
	for key: String in fields:
		if value.has(key):
			_check_value(value[key], fields[key], path + [key])
		else:
			_report("missing_field", path + [key])


func _check_rule(rule: Dictionary, spec: Dictionary, path: Array) -> void:
	var fields := {"type": {"is": "choice", "of": spec.of.keys()}}
	if rule.get("type") is String:
		if not spec.of.has(rule.type):
			# Its other fields cannot be judged without knowing the type.
			_names.append([rule.type, spec.of.keys(), path + ["type"]])
			return
		fields.merge(spec.of[rule.type])
	elif rule.has("type"):
		_report("wrong_type", path + ["type"])
		return
	else:
		_report("missing_field", path + ["type"])
		return
	_check_fields(rule, fields, path)


func _check_grid(pack: Dictionary) -> void:
	if pack.grid.is_empty():
		_report("uneven_grid", ["grid"])
	for y: int in pack.grid.size():
		if pack.grid[y].is_empty() or pack.grid[y].length() != pack.grid[0].length():
			_report("uneven_grid", ["grid", y])


func _check_names(pack: Dictionary) -> void:
	for y: int in pack.grid.size():
		for symbol: String in pack.grid[y]:
			if not pack.terrain.has(symbol):
				_report("unknown_reference", ["grid", y])
				break
	for entry in _names:
		var options: Array = entry[1] if entry[1] is Array else Format.names(pack, entry[1])
		if entry[0] not in options:
			_report("unknown_reference", entry[2])


func _check_ids(pack: Dictionary) -> void:
	for list: String in ["factions", "units"]:
		var seen := {}
		for i: int in pack[list].size():
			if seen.has(pack[list][i].id):
				_report("duplicate_id", [list, i, "id"])
			seen[pack[list][i].id] = true


# --- Problems that only block play ---

func _check_play(pack: Dictionary) -> void:
	for alliance: String in Format.person_alliances(pack):
		var rules: Array = pack.objectives.get(alliance, {}).get("victory", [])
		if rules.is_empty():
			_report("missing_objective", ["objectives", alliance, "victory"])
		if not _has_eligible_unit(pack, alliance):
			for i: int in rules.size():
				_report("no_eligible_unit", ["objectives", alliance, "victory", i])

	for alliance: String in pack.objectives:
		for i: int in pack.objectives[alliance].victory.size():
			if _ground(pack, pack.objectives[alliance].victory[i].tile) != "open":
				_report("invalid_objective_tile", ["objectives", alliance, "victory", i, "tile"])
		for i: int in pack.objectives[alliance].defeat.size():
			var rule: Dictionary = pack.objectives[alliance].defeat[i]
			if rule.type == "protect" and rule.unit not in Format.names(pack, "unit"):
				_report("missing_protected_unit", ["objectives", alliance, "defeat", i, "unit"])

	var taken := {}
	for i: int in pack.units.size():
		var tile: Array = pack.units[i].tile
		match _ground(pack, tile):
			"outside":
				_report("unit_outside_map", ["units", i, "tile"])
			"wall":
				_report("unit_on_wall", ["units", i, "tile"])
		if taken.has(tile):
			_report("overlapping_units", ["units", i, "tile"])
		taken[tile] = true


static func _has_eligible_unit(pack: Dictionary, alliance: String) -> bool:
	var members := {}
	for faction: Dictionary in pack.factions:
		members[faction.id] = faction.alliance == alliance
	return pack.units.any(func(unit: Dictionary) -> bool: return unit.can_seize and members[unit.faction])


## "open", "wall" or "outside".
static func _ground(pack: Dictionary, tile: Array) -> String:
	if not Rect2i(0, 0, pack.grid[0].length(), pack.grid.size()).has_point(Vector2i(tile[0], tile[1])):
		return "outside"
	return "wall" if pack.terrain[pack.grid[tile[1]][tile[0]]].cost == null else "open"
