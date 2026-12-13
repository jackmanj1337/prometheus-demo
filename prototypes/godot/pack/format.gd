## The pack format, written once as data. Validation checks packs against it and
## the editor builds its property forms from it.
##
## A field's `is` says what it holds:
##   text, number, flag    a plain value. A number may allow null: `or_null` is what null means
##   pair                  two whole numbers, called `names`
##   choice                one of the names in `of`
##   reference             the name of something in the pack. See names()
##   list, map, object     `of` describes each entry, `fields` describes each field
##   rule                  an object whose `type` decides its other fields
## `least` is the lowest number the editor offers. The specification sets no
## limits, so validation ignores it.
extends RefCounted

const VERSION := 1

const TEXT := {"is": "text"}
const NUMBER := {"is": "number"}
const FLAG := {"is": "flag"}
const NOT_NEGATIVE := {"is": "number", "least": 0}
const AT_LEAST_ONE := {"is": "number", "least": 1}
const TILE := {"is": "pair", "names": ["Column", "Row"]}
const WEAPON_NAME := {"is": "reference", "to": "weapon"}

const TERRAIN := {"is": "object", "fields": {
	"id": TEXT,
	"cost": {"is": "number", "least": 0, "or_null": "Impassable"},
	"defense": NUMBER,
	"dodge": NUMBER,
}}

const WEAPON := {"is": "object", "fields": {
	"name": TEXT,
	"might": NUMBER,
	"hit": NUMBER,
	"crit": NUMBER,
	"weight": NUMBER,
	"range": {"is": "pair", "names": ["From", "To"], "least": 0},
	"attack": {"is": "choice", "of": ["str", "mag"]},
	"defense": {"is": "choice", "of": ["def", "res"]},
}}

const INTERACTION := {"is": "object", "fields": {
	"weapon": WEAPON_NAME,
	"against": WEAPON_NAME,
	"hit": NUMBER,
	"damage": NUMBER,
}}

const FACTION := {"is": "object", "fields": {
	"id": TEXT,
	"alliance": TEXT,
	"controller": {"is": "choice", "of": ["person", "ai"]},
}}

const UNIT := {"is": "object", "fields": {
	"id": TEXT,
	"sprite": TEXT,
	"name": TEXT,
	"faction": {"is": "reference", "to": "faction"},
	"tile": TILE,
	"hp": AT_LEAST_ONE,
	"str": NOT_NEGATIVE,
	"mag": NOT_NEGATIVE,
	"def": NOT_NEGATIVE,
	"res": NOT_NEGATIVE,
	"skl": NOT_NEGATIVE,
	"spd": NOT_NEGATIVE,
	"luk": NOT_NEGATIVE,
	"mov": NOT_NEGATIVE,
	"weapon": WEAPON_NAME,
	"can_seize": FLAG,
}}

const VICTORY_RULE := {"is": "rule", "of": {
	"seize": {"tile": TILE},
}}

const DEFEAT_RULE := {"is": "rule", "of": {
	# A missing unit still opens for editing, so this is not a plain reference.
	"protect": {"unit": {"is": "reference", "to": "unit", "may_be_missing": true}},
	"turn_limit": {"turns": AT_LEAST_ONE},
}}

const OBJECTIVES := {"is": "object", "fields": {
	"victory": {"is": "list", "of": VICTORY_RULE},
	"defeat": {"is": "list", "of": DEFEAT_RULE},
}}

const PACK := {"is": "object", "fields": {
	"format_version": NUMBER,
	"id": TEXT,
	"name": TEXT,
	"pack_version": TEXT,
	"status": TEXT,
	"terrain": {"is": "map", "of": TERRAIN},
	"grid": {"is": "list", "of": TEXT},
	"weapons": {"is": "map", "of": WEAPON},
	"interactions": {"is": "list", "of": INTERACTION},
	"factions": {"is": "list", "of": FACTION},
	"units": {"is": "list", "of": UNIT},
	"objectives": {"is": "map", "of": OBJECTIVES, "keys": "alliance"},
}}


## The names a reference may use, in pack order.
static func names(pack: Dictionary, kind: String) -> Array:
	match kind:
		"weapon":
			return pack.weapons.keys()
		"faction":
			return pack.factions.map(func(faction: Dictionary) -> String: return faction.id)
		"unit":
			return pack.units.map(func(unit: Dictionary) -> String: return unit.id)
		"alliance":
			var found := []
			for faction: Dictionary in pack.factions:
				if faction.alliance not in found:
					found.append(faction.alliance)
			return found
	return []


## Alliances with a faction controlled by a person, in pack order.
static func person_alliances(pack: Dictionary) -> Array:
	return names(pack, "alliance").filter(func(alliance: String) -> bool:
		return pack.factions.any(func(faction: Dictionary) -> bool:
			return faction.alliance == alliance and faction.controller == "person"))


## A location such as /units/3/tile. Uses JSON Pointer escapes, because a
## terrain symbol may itself be a slash.
static func location(path: Array) -> String:
	return "".join(path.map(func(part: Variant) -> String:
		return "/" + str(part).replace("~", "~0").replace("/", "~1")))


## Every tile that some alliance must seize.
static func objective_tiles(pack: Dictionary) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for objectives: Dictionary in pack.objectives.values():
		for rule: Dictionary in objectives.victory:
			tiles.append(Vector2i(rule.tile[0], rule.tile[1]))
	return tiles
