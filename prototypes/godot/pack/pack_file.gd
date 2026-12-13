## Opens pack files for the editor and the player app, with messages for a person.
extends RefCounted

const Battle := preload("res://sim/battle.gd")
const JsonText := preload("res://io/json_text.gd")
const Validator := preload("res://pack/validator.gd")

## Null when the file was refused.
var pack: Variant = null
## Problems that block play but not opening.
var problems: Array = []
## Why the file was refused, or "".
var error := ""


static func read(path: String) -> RefCounted:
	var file: RefCounted = new()
	var reader := JsonText.read_file(path)
	if reader.error:
		file.error = reader.error
		return file
	var report := Validator.check(reader.value)
	if report.opens:
		file.pack = reader.value
		file.problems = report.problems
	else:
		file.error = describe(report.problems[0])
	return file


## Why this pack cannot be played, one message each. Empty when it can.
static func play_blockers(content: Dictionary, found: Array, setup := {}) -> Array:
	if found:
		return found.map(describe)
	var other := Battle.start_problem(content, setup)
	return ["This battle cannot be played: %s." % other] if other else []


static func describe(problem: Dictionary) -> String:
	return "%s (%s at %s)" % [Validator.MEANINGS[problem.code], problem.code, problem.at if problem.at else "/"]
