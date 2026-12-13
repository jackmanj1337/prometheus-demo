## Reads and writes JSON without losing whole numbers.
##
## Godot's own reader turns every number into a float, so 6 and 6.0 look the
## same and large seeds are rounded. This one keeps 6 an int and 6.0 a float.
extends RefCounted

const TOKEN := "\\G[ \\t\\r\\n]*(?:(\"(?:[^\"\\\\\\x00-\\x1f]|\\\\.)*\")|(-?(?:0|[1-9][0-9]*)(\\.[0-9]+)?([eE][+-]?[0-9]+)?)|(true|false|null)|([\\[\\]{},:]))"

var value: Variant = null
## Empty when the text was read successfully.
var error := ""

var _text := ""
var _tokens := RegEx.create_from_string(TOKEN)
var _position := 0
# The current token: its kind ("string", "number", "word", "mark" or "end").
var _kind := ""
var _token := ""
var _is_whole := false


static func read(text: String) -> RefCounted:
	var reader: RefCounted = new()
	reader._read(text)
	return reader


static func read_file(path: String) -> RefCounted:
	var bytes := FileAccess.get_file_as_bytes(path)
	if FileAccess.get_open_error() != OK:
		var reader: RefCounted = new()
		reader.error = "cannot open %s" % path
		return reader
	return read(bytes.get_string_from_utf8())


static func write(data: Variant) -> String:
	return _escape_controls(JSON.stringify(data, " ", false)) + "\n"


# Godot writes a vertical tab as \v and other control characters as they are.
# JSON allows neither.
static func _escape_controls(text: String) -> String:
	var found := RegEx.create_from_string("\\\\.|[\\x01-\\x09\\x0b-\\x1f]").search_all(text)
	found.reverse()
	for item in found:
		var token := item.get_string()
		if token == "\\v" or token.length() == 1:
			var code := 11 if token == "\\v" else token.unicode_at(0)
			text = text.erase(item.get_start(), token.length()).insert(item.get_start(), "\\u%04x" % code)
	return text


func _read(text: String) -> void:
	_text = text
	_next()
	var result: Variant = _value()
	if error.is_empty() and _kind != "end":
		_fail("unexpected text after the end")
	if error.is_empty():
		value = result


func _fail(message: String) -> void:
	if error.is_empty():
		error = "%s near character %d" % [message, _position]
	_kind = "end"
	_token = ""


func _next() -> void:
	var found := _tokens.search(_text, _position)
	if found == null:
		if not _text.substr(_position).strip_edges().is_empty():
			_fail("not valid JSON")
		_kind = "end"
		_token = ""
		return
	_position = found.get_end()
	if found.get_start(1) >= 0:
		_kind = "string"
		_token = found.get_string(1)
	elif found.get_start(2) >= 0:
		_kind = "number"
		_token = found.get_string(2)
		_is_whole = found.get_start(3) < 0 and found.get_start(4) < 0
	elif found.get_start(5) >= 0:
		_kind = "word"
		_token = found.get_string(5)
	else:
		_kind = "mark"
		_token = found.get_string(6)


func _take(mark: String) -> bool:
	if _kind == "mark" and _token == mark:
		_next()
		return true
	return false


func _value() -> Variant:
	var token := _token
	match _kind:
		"string":
			return _string()
		"number":
			if not _is_whole:
				_next()
				return token.to_float()
			var digits := token.trim_prefix("-")
			if digits.length() > 19 or (digits.length() == 19 and digits > "9223372036854775807"):
				_fail("number too large")
				return null
			_next()
			return token.to_int()
		"word":
			_next()
			return null if token == "null" else token == "true"
		"mark":
			if _take("["):
				return _list()
			if _take("{"):
				return _object()
	_fail("expected a value")
	return null


func _string() -> String:
	var parser := JSON.new()
	if parser.parse(_token) != OK:
		_fail("bad text escape")
		return ""
	_next()
	return parser.data


func _list() -> Array:
	var items := []
	if _take("]"):
		return items
	while error.is_empty():
		items.append(_value())
		if _take("]"):
			break
		if not _take(","):
			_fail("expected , or ]")
	return items


func _object() -> Dictionary:
	var fields := {}
	if _take("}"):
		return fields
	while error.is_empty():
		if _kind != "string":
			_fail("expected a field name")
			break
		var key := _string()
		if not _take(":"):
			_fail("expected :")
			break
		if fields.has(key):
			# Keeping only one of them would lose data without saying so.
			_fail("the field %s appears twice" % key)
			break
		fields[key] = _value()
		if _take("}"):
			break
		if not _take(","):
			_fail("expected , or }")
	return fields
