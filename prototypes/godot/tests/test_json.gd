extends "res://tests/test_case.gd"


func test_numbers_keep_their_type() -> void:
	var values: Array = JsonText.read("[6, 6.0, -1, 1e2, 9007199254740993]").value
	check(values.map(func(v: Variant) -> int: return typeof(v)),
			[TYPE_INT, TYPE_FLOAT, TYPE_INT, TYPE_FLOAT, TYPE_INT], "number types")
	check(values[4], 9007199254740993, "large whole number")


func test_text_and_structure() -> void:
	var reader := JsonText.read(' {"a": [true, false, null], "b\\n\\u00e9": {"c": "x\\"y"}, "d": []} ')
	check(reader.error, "", "no error")
	check(reader.value, {"a": [true, false, null], "b\né": {"c": "x\"y"}, "d": []}, "value")


func test_invalid_text_is_refused() -> void:
	for text: String in ["", "[1,]", "{\"a\" 1}", "{a: 1}", "[1", "[01]", "1 2", "nul", "[1} ", "\"open", "99999999999999999999", "{\"a\": 1, \"a\": 2}"]:
		var reader := JsonText.read(text)
		check(reader.error.is_empty(), false, "refuses %s" % text)
		check(reader.value, null, "no value from %s" % text)


func test_pack_survives_writing() -> void:
	var pack := reference_pack()
	var text := JsonText.write(pack)
	check(JsonText.read(text).value, pack, "same pack after a round trip")
	check(text.contains(".0,"), false, "whole numbers stay whole")


func test_any_text_survives_writing() -> void:
	var awkward := "quote \" slash \\ \\v é 漢 😀"
	for code: int in range(1, 32):
		awkward += char(code)
	var text := JsonText.write({"name": awkward})
	check(JsonText.read(text).value, {"name": awkward}, "our reader")
	check(JSON.parse_string(text), {"name": awkward}, "Godot's reader")
	check(RegEx.create_from_string("[\\x01-\\x09\\x0b-\\x1f]").search(text) == null, true, "no raw control characters")
