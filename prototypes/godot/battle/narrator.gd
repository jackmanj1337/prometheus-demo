## Battle events as sentences.
extends RefCounted

var _names := {}


func _init(pack: Dictionary) -> void:
	for unit: Dictionary in pack.units:
		_names[unit.id] = unit.name


## "" for events that need no telling.
func sentence(event: Dictionary) -> String:
	match event.event:
		"phase_start":
			return "Turn %d, %s phase" % [event.turn, event.faction]
		"action":
			var move := "stays" if event.from == event.to else "moves"
			match event.do:
				"attack":
					return "%s %s and attacks %s." % [_names[event.unit], move, _names[event.target]]
				"seize":
					return "%s %s and seizes the objective." % [_names[event.unit], move]
			return "%s %s and waits." % [_names[event.unit], move]
		"strike":
			var pair := [_names[event.attacker], _names[event.defender]]
			if not event.hit:
				return "%s misses %s." % pair
			var verb := "lands a CRITICAL hit on" if event.crit else "hits"
			return "%s %s %s: %d damage, %d HP left." % [pair[0], verb, pair[1], event.damage, event.hp_left]
		"defeated":
			return "%s is defeated." % _names[event.unit]
		"battle_end":
			return ending(event)
	return ""


func ending(result: Dictionary) -> String:
	var why: String = {
		"seize": "The objective was seized.",
		"protect": "A protected unit fell.",
		"turn_limit": "The turn limit passed.",
	}[result.reason]
	return "%s for %s. %s" % [str(result.outcome).capitalize(), result.alliance, why]


## The rules one alliance must follow, in a line or two.
func goals(objectives: Dictionary) -> String:
	var victory: Array = objectives.get("victory", [])
	var parts: Array[String] = ["Seize the gold tile." if victory.size() == 1 else "Seize all %d gold tiles." % victory.size()]
	for rule: Dictionary in objectives.get("defeat", []):
		if rule.type == "protect":
			parts.append("Keep %s alive." % _names[rule.unit])
		else:
			parts.append("Win by turn %d." % rule.turns)
	return " ".join(parts)
