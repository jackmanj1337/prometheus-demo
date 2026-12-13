## Combat arithmetic. No dice and no changes, so forecasts can use it freely.
extends RefCounted

const Board := preload("res://sim/board.gd")
const Unit := preload("res://sim/unit.gd")

const FOLLOW_UP_LEAD := 5
const CRITICAL_MULTIPLIER := 3


## Every strike of one exchange, in order, if nobody falls first. Each entry has
## `attacker`, `defender`, `hit_chance`, `crit_chance` and `damage` (before any
## critical). The attacker fights from `attacker_tile`, not its current tile.
static func exchange(attacker: Unit, attacker_tile: Vector2i, defender: Unit, board: Board, interactions: Array) -> Array[Dictionary]:
	var attack := odds(attacker, defender, board.terrain_at(defender.tile), interactions)
	var counter := odds(defender, attacker, board.terrain_at(attacker_tile), interactions)
	var can_counter := defender.reaches(Board.distance(attacker_tile, defender.tile))
	var lead := attacker.battle_speed() - defender.battle_speed()

	var strikes: Array[Dictionary] = [attack]
	if can_counter:
		strikes.append(counter)
	if lead >= FOLLOW_UP_LEAD:
		strikes.append(attack)
	elif -lead >= FOLLOW_UP_LEAD and can_counter:
		strikes.append(counter)
	return strikes


## Chances and damage for one strike. Only the struck unit's terrain counts.
static func odds(striker: Unit, struck: Unit, struck_terrain: Dictionary, interactions: Array) -> Dictionary:
	var weapon := striker.weapon
	var hit_bonus := 0
	var damage_bonus := 0
	for rule: Dictionary in interactions:
		if rule.weapon == striker.weapon_id and rule.against == struck.weapon_id:
			hit_bonus += rule.hit
			damage_bonus += rule.damage

	var accuracy: int = 2 * striker.data.skl + striker.data.luk + weapon.hit + hit_bonus
	var dodge: int = 2 * struck.battle_speed() + struck.data.luk + struck_terrain.dodge
	var crit: int = floori(striker.data.skl / 2.0) + weapon.crit - struck.data.luk
	var power: int = striker.data[weapon.attack] + weapon.might + damage_bonus
	var guard: int = struck.data[weapon.defense] + struck_terrain.defense
	return {
		"attacker": striker,
		"defender": struck,
		"hit_chance": clampi(accuracy - dodge, 0, 100),
		"crit_chance": clampi(crit, 0, 100),
		"damage": maxi(0, power - guard),
	}


static func hits(first: int, second: int, hit_chance: int) -> bool:
	return (first + second) >> 1 < hit_chance
