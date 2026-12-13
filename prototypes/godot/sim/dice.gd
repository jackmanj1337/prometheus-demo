## Repeatable dice: the same decision from the same point gives the same values.
extends RefCounted

var history: String
var _record := ""
var _drawn := 0


func _init(battle_seed: int) -> void:
	history = ("prometheus-m0|%d" % battle_seed).sha256_text()


## Start drawing for one action. Nothing carries forward until commit().
func begin(record: String) -> void:
	_record = record
	_drawn = 0


## The next value from 0 to 99.
func draw() -> int:
	var digest := ("draw|%s|%s|%d" % [history, _record, _drawn]).sha256_text()
	_drawn += 1
	return (digest.substr(0, 8).hex_to_int() * 100) >> 32


func commit() -> void:
	history = ("next|%s|%s" % [history, _record]).sha256_text()
