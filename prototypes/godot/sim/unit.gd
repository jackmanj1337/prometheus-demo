## One unit's changing state in a battle, beside its unchanging pack data.
extends RefCounted

var id: String
var faction: String
var alliance: String
var weapon_id: String
var weapon: Dictionary
## The unit as written in the pack. Never changed by a battle.
var data: Dictionary

var tile: Vector2i
var hp: int
var mov: int
var acted := false


func _init(unit_data: Dictionary, unit_alliance: String, unit_weapon: Dictionary) -> void:
	data = unit_data
	id = data.id
	faction = data.faction
	alliance = unit_alliance
	weapon_id = data.weapon
	weapon = unit_weapon
	tile = Vector2i(data.tile[0], data.tile[1])
	hp = data.hp
	mov = data.mov


func is_alive() -> bool:
	return hp > 0


func is_hostile_to(other: RefCounted) -> bool:
	return alliance != other.alliance


func reaches(distance: int) -> bool:
	return weapon.range[0] <= distance and distance <= weapon.range[1]


func battle_speed() -> int:
	return data.spd - maxi(0, weapon.weight - data.str)
